// Purpose: ViewModel for the TXT reader view. Manages reading state,
// position persistence (via ReaderPositionService), session tracking,
// and word count estimation.
//
// Key decisions:
// - @Observable + @MainActor for SwiftUI integration.
// - Position persistence delegated to ReaderPositionService (WI-008d).
// - File loading delegated to TXTFileLoader (WI-008d).
// - Lifecycle operations (session, flush, time display) delegated to ReaderLifecycleHelper (R6).
// - Uses protocol abstractions for testability (service, persistence, tracker).
// - Staged error handling: service failure aborts, position/timestamp failures non-fatal.
// - Position uses canonical UTF-16 offsets matching TXTOffsetMapper conventions.
// - wordsRead estimated via Section 9.6 normative formula.
// - Chapter-based lazy loading (WI-5): stores chapter index and loads one chapter at a time.
//   Falls back to full-text open if chapter-based fails.
//
// @coordinates-with: TXTFileLoader.swift, ReaderLifecycleHelper.swift,
//   ReaderPositionService.swift, TXTServiceProtocol.swift,
//   ReadingPositionPersisting.swift, ReadingSessionTracker.swift,
//   LocatorFactory.swift, TXTTextViewBridge.swift,
//   TXTChapterIndex.swift, TXTChapterContentLoader.swift, TXTOffsetTranslator.swift

import Foundation

/// ViewModel for the TXT reader screen.
@Observable
@MainActor
final class TXTReaderViewModel {

    // MARK: - Published State

    /// Decoded text content (nil until open completes).
    private(set) var textContent: String?

    /// Total text length in UTF-16 code units.
    private(set) var totalTextLengthUTF16: Int = 0

    /// Total word count from metadata.
    private(set) var totalWordCount: Int = 0

    /// Current scroll position as UTF-16 char offset (global/book-level, for persistence).
    private(set) var currentOffsetUTF16: Int = 0

    /// Current scroll position within the displayed chapter (local, for progress bar).
    /// In non-chapter mode, equals currentOffsetUTF16.
    private(set) var currentChapterLocalUTF16: Int = 0

    /// Start of current selection in UTF-16 offsets (nil if no selection).
    private(set) var currentSelectionStart: Int?

    /// End of current selection in UTF-16 offsets (nil if no selection).
    private(set) var currentSelectionEnd: Int?

    /// Whether the file is currently loading.
    private(set) var isLoading = false

    /// Error message from the last failed operation.
    private(set) var errorMessage: String?

    /// Formatted session reading time (e.g., "5m"). Delegated to lifecycle helper.
    var sessionTimeDisplay: String? { lifecycle.sessionTimeDisplay }

    /// Feature #101: combined time readout passthrough ("12m read · 6h 40m
    /// total"). nil until the book totals attach — the chrome pins pages.
    var timeReadoutDisplay: String? { lifecycle.timeReadoutDisplay }

    // MARK: - Computed State

    /// Total progression through the document (0.0 to 1.0). Nil for empty files.
    var totalProgression: Double? {
        guard totalTextLengthUTF16 > 0 else { return nil }
        return Double(currentOffsetUTF16) / Double(totalTextLengthUTF16)
    }

    /// Estimated words read based on Section 9.6 normative formula.
    /// `wordsRead = round((abs(endOffsetUTF16 - startOffsetUTF16) / totalLen) * totalWords)`
    /// Clamped to [0, totalWordCount]. Nil if no content loaded or empty.
    var estimatedWordsRead: Int? {
        guard textContent != nil, totalTextLengthUTF16 > 0, totalWordCount > 0 else {
            return nil
        }
        let startOffset = 0 // Reading always starts from beginning
        let fraction = Double(abs(currentOffsetUTF16 - startOffset)) / Double(totalTextLengthUTF16)
        let raw = (fraction * Double(totalWordCount)).rounded()
        return min(max(Int(raw), 0), totalWordCount)
    }

    // MARK: - Dependencies

    let bookFingerprint: DocumentFingerprint
    let bookFingerprintKey: String
    let lifecycle: ReaderLifecycleHelper
    private let txtService: any TXTServiceProtocol
    private let positionStore: any ReadingPositionPersisting
    private let sessionTracker: ReadingSessionTracker
    private let positionService: ReaderPositionService

    // MARK: - Private State

    /// Generation counter to guard against open/close races.
    private var openGeneration: Int = 0
    /// Number of fallback re-entries made by the current open attempt. The
    /// open paths fall back to each other (`open` ↔ `openChapterBased` ↔
    /// `openContinuous`); without this counter a file that fails both ways
    /// re-enters forever and the reader stays on "loading".
    private var openFallbackDepth: Int = 0

    /// True while an open is running. Two readers can briefly share a cached
    /// model when a book is reopened before its first load returns; the second
    /// must wait for the first rather than drive the same model again.
    private(set) var isOpening = false

    /// Claims the single open slot. Only an outermost entry gets it; a
    /// fallback that runs inside the same open keeps going without asking,
    /// so `openContinuous` can still hand off to `openChapterBased`.
    private var openDepth = 0

    private func beginOpen() -> Bool {
        if openDepth > 0 {
            openDepth += 1
            return true
        }
        guard !isOpening else { return false }
        isOpening = true
        openDepth = 1
        return true
    }

    private func endOpen() {
        openDepth -= 1
        if openDepth <= 0 {
            openDepth = 0
            isOpening = false
        }
    }

    /// Waits for an in-flight open to finish. Used by callers that must
    /// reopen (a layout change) rather than skip.
    func awaitCurrentOpen() async {
        while isOpening {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }
    /// Maximum fallback re-entries per open attempt.
    private static let maxOpenFallbackDepth = 1

    /// Claims one fallback hop. Returns false once the budget is spent, so the
    /// two open paths cannot ping-pong forever on a file that fails in both.
    private func consumeOpenFallback() -> Bool {
        guard openFallbackDepth < Self.maxOpenFallbackDepth else { return false }
        openFallbackDepth += 1
        return true
    }

    /// Starts a fresh fallback budget. The reader view calls this once when
    /// the user opens a book, before any open path runs.
    func resetOpenFallbackBudget() {
        openFallbackDepth = 0
    }
    /// True after open() completes position restore. Guards close() from saving
    /// stale position 0 when close() races with an in-progress open().
    /// Read by the container after a layout switch to know whether the new
    /// model actually built, so it can roll back instead of showing an error.
    private(set) var isOpenComplete = false
    /// Time until which scroll position saves are suppressed after a position restore.
    /// Handles any residual TextKit relayout callbacks that escape the bridge-level guard.
    private var restoreSuppressUntil: Date?
    /// Duration to suppress scroll saves after position restore (seconds).
    /// Must be longer than the bridge's Phase 2 restore delay (0.8s) + margin.
    private static let restoreSuppressDuration: TimeInterval = 1.5

    // MARK: - Chapter-Based State (WI-5)

    /// Chapter index for the current book (nil if using legacy full-text mode).
    private(set) var chapterIndex: TXTChapterIndex?
    /// Current chapter index being displayed.
    private(set) var currentChapterIdx: Int = 0
    /// Text content of the current chapter (replaces full textContent for display).
    private(set) var currentChapterText: String?
    /// Content loader for on-demand chapter access.
    /// Exposed (read-only) so the chapter-paged-mode bilingual host can
    /// build a `TXTLoaderBackedChapterTextProvider` without holding the
    /// full book text in memory (feature #56 WI-12b).
    private(set) var chapterContentLoader: TXTChapterContentLoader?

    /// Whether the VM is in chapter-based mode (vs legacy full-text mode).
    var isChapterMode: Bool { chapterIndex != nil }

    // MARK: - Continuous-Scroll State (Bug #180 re-scoped fix)

    /// Chapter-awareness layer for continuous scroll. Non-nil only after
    /// `openContinuous` succeeds — the chaptered TXT in Scroll layout path.
    private(set) var chapterOffsetIndex: TXTChapterOffsetIndex?
    /// Whole-book text chunks fed to the continuous `UITableView` surface.
    private(set) var continuousChunks: [String]?
    /// Cumulative document-global UTF-16 start offset of each continuous chunk.
    private(set) var continuousChunkStartOffsets: [Int]?
    /// Document-global UTF-16 offset to restore the continuous surface to on
    /// first layout. Nil when no saved position.
    private(set) var continuousRestoreGlobalOffset: Int?

    /// Whether the VM is rendering chaptered TXT as one continuous surface.
    /// In continuous mode the bridge reports document-global offsets and
    /// `currentChapterIdx` is DERIVED from scroll position, not a render state.
    var isContinuousMode: Bool { openedContinuously }

    /// Which open path produced the current state. `chapterOffsetIndex` cannot
    /// answer this: it is populated for chapter mode too, so deriving the mode
    /// from it made chapter→continuous look like "already there" and the
    /// layout switch silently did nothing.
    private(set) var openedContinuously = false

    /// User-facing chapter title for the TXT chrome. The chapter ordinal is
    /// always retained; a suspicious match is discarded rather than exposing
    /// a body sentence as a chapter name.
    var currentChapterTitle: String? {
        guard let idx = chapterIndex, currentChapterIdx >= 0, currentChapterIdx < idx.count else {
            return nil
        }
        let ordinal = currentChapterIdx + 1
        let rawTitle = idx.chapters[currentChapterIdx].title
        guard Self.isTrustworthyChapterTitle(rawTitle) else {
            return String(format: L10n.text("reader.txt.chapter.fallback %lld", comment: ""), ordinal)
        }
        return String(format: L10n.text("reader.txt.chapter.titled %lld %@", comment: ""), ordinal, rawTitle)
    }

    /// Reject broad-regex matches that look like body dialogue or prose. A
    /// valid TXT heading is deliberately short and must carry a heading cue;
    /// this leaves the ordinal-only fallback for uncertain input.
    private static func isTrustworthyChapterTitle(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 40 else { return false }
        let cue = #"^(?:第\s*[\d〇零一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]+\s*(?:章|节|卷|集|部|篇|回|话)|(?:[Cc]hapter|[Ss]ection|[Pp]art|[Ee]pisode|[Vv]ol(?:ume)?|[Bb]ook)\s*\d+|(?:序章|楔子|正文|终章|后记|尾声|番外|前言|Prologue|Epilogue|Interlude|Preface|Foreword|Afterword|Introduction|Conclusion))"#
        return trimmed.range(of: cue, options: .regularExpression) != nil
    }

    /// Total chapter count (WI-6 overlay).
    var totalChapterCount: Int { chapterIndex?.count ?? 0 }

    /// Feature #68: for the current chapter, the UTF-16 length of the
    /// heading line that is part of `currentChapterText` (regex-detected
    /// chapters), or 0 when the chapter is synthetic / "前言" / has no
    /// leading heading line in its body. Drives `buildChapterStart`'s
    /// `headingLineLength` argument.
    ///
    /// Pure render-time derivation — zero migration. `TXTChapter` carries
    /// no `isSynthetic` flag (it is `Codable`-persisted), so this compares
    /// the chapter text's first line, trimmed, to the chapter title,
    /// trimmed. A regex-detected chapter's first body line IS the matched
    /// heading line (the regex builder sets the chapter's UTF-16 start to
    /// that line); the length returned excludes the trailing newline so
    /// the restyle runs over the visible line only. Synthetic ("Chapter
    /// N") and "前言" chapters return 0 because neither title appears
    /// verbatim as the body's first line.
    var currentChapterHeadingLineLength: Int {
        Self.headingLineLength(
            chapterText: currentChapterText, chapterTitle: currentChapterTitle
        )
    }

    /// Pure derivation behind `currentChapterHeadingLineLength` —
    /// extracted as a `static` so it is directly unit-testable without
    /// constructing a fully-loaded chapter index (feature #68 WI-2).
    ///
    /// Returns the UTF-16 length of `chapterText`'s first line (excluding
    /// the trailing newline) when that line, trimmed, equals
    /// `chapterTitle` trimmed — i.e. the chapter is regex-detected and
    /// its heading line is part of the body. Returns 0 otherwise:
    /// synthetic ("Chapter N") and "前言" chapters never have their title
    /// verbatim as the body's first line.
    nonisolated static func headingLineLength(
        chapterText: String?, chapterTitle: String?
    ) -> Int {
        guard let text = chapterText, !text.isEmpty,
              let title = chapterTitle else { return 0 }
        let nsText = text as NSString
        let firstNewline = nsText.rangeOfCharacter(from: CharacterSet.newlines)
        let firstLineLength = firstNewline.location == NSNotFound
            ? nsText.length
            : firstNewline.location
        guard firstLineLength > 0 else { return 0 }
        let firstLine = nsText.substring(to: firstLineLength)
        let trimmedFirstLine = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, trimmedFirstLine == trimmedTitle else { return 0 }
        return firstLineLength
    }

    /// Whether there is a next chapter (WI-6 overlay).
    var hasNextChapter: Bool { chapterIndex.map { currentChapterIdx < $0.count - 1 } ?? false }

    /// Whether there is a previous chapter (WI-6 overlay).
    var hasPreviousChapter: Bool { currentChapterIdx > 0 }

    /// Scroll fraction within the current chapter (0.0-1.0). For progress bar binding.
    /// In continuous mode (Bug #180), the per-chapter fraction is derived from
    /// the document-global offset via `chapterOffsetIndex`. In chapter (Paged)
    /// mode, uses the loaded chapter text length. In non-chapter mode, uses
    /// `totalTextLengthUTF16` as denominator.
    var chapterScrollFraction: Double {
        if let offsetIndex = chapterOffsetIndex {
            return offsetIndex.chapterLocalFraction(globalUTF16: currentOffsetUTF16).fraction
        }
        let len = isChapterMode
            ? (currentChapterText?.utf16.count ?? 0)
            : totalTextLengthUTF16
        guard len > 0 else { return 0 }
        return Double(min(currentChapterLocalUTF16, len)) / Double(len)
    }

    /// Book-level progress from chapter position + scroll fraction (WI-6 overlay).
    func chapterBasedProgression(scrollFraction: Double) -> Double {
        guard let idx = chapterIndex, idx.count > 0 else { return 0 }
        return (Double(currentChapterIdx) + scrollFraction) / Double(idx.count)
    }

    // MARK: - Init

    init(
        bookFingerprint: DocumentFingerprint,
        txtService: any TXTServiceProtocol,
        positionStore: any ReadingPositionPersisting,
        sessionTracker: ReadingSessionTracker,
        deviceId: String,
        positionSaveDebounceNs: UInt64 = 2_000_000_000
    ) {
        self.bookFingerprint = bookFingerprint
        self.bookFingerprintKey = bookFingerprint.canonicalKey
        self.txtService = txtService
        self.positionStore = positionStore
        self.sessionTracker = sessionTracker
        let posService = ReaderPositionService(
            bookFingerprintKey: bookFingerprint.canonicalKey,
            deviceId: deviceId,
            persistence: positionStore,
            debounceNanoseconds: positionSaveDebounceNs
        )
        self.positionService = posService
        self.lifecycle = ReaderLifecycleHelper(
            bookFingerprint: bookFingerprint,
            positionService: posService,
            sessionTracker: sessionTracker,
            positionStore: positionStore,
            statsStore: positionStore as? PersistenceActor
        )
    }

    // MARK: - Lifecycle

    /// Opens the TXT file and restores the saved reading position.
    func open(url: URL) async {
        let openStart = Date()
        defer { DiagLog.write("open \(url.lastPathComponent) took \(Int(Date().timeIntervalSince(openStart) * 1000))ms") }

        // Never wait on `isOpening` here. Both layout opens call this as their
        // fallback while still holding `beginOpen()`, so waiting would wait for
        // the very call that is running — the reader would hang on its first
        // page forever. External callers that must serialise (a layout switch)
        // wait before they call in.
        //
        // A hard `guard` on a load that is genuinely in flight is different
        // from waiting: it drops a duplicate tap instead of queueing it. The
        // fallback path arrives with the flag already cleared, so it passes.
        guard !isLoading else { return }
        if textContent != nil {
            await close()
        }
        isLoading = false

        openGeneration += 1
        let myGeneration = openGeneration
        isOpenComplete = false

        isLoading = true
        errorMessage = nil

        // Stage 1+2: Load, decode, and restore position (via TXTFileLoader)
        let loadResult: TXTLoadResult
        do {
            loadResult = try await TXTFileLoader.load(
                url: url,
                service: txtService,
                positionStore: positionStore,
                bookFingerprintKey: bookFingerprintKey
            )
        } catch is CancellationError {
            resetState()
            isLoading = false
            // Hand the service back in a clean state: a cancelled load can
            // leave it half-open, and the next attempt then fails with
            // "already open" — which the reader reports as "cannot open file"
            // no matter which book you pick.
            await txtService.close()
            return
        } catch {
            resetState()
            isLoading = false
            // Same reason as above, and this is the path that surfaced as
            // "打开文件失败": without closing, `_isOpening` stayed true and
            // every later open was refused before it read a byte.
            await txtService.close()
            let exists = FileManager.default.fileExists(atPath: url.path)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
            DiagLog.write(
                "txt open FAILED url=\(url.lastPathComponent) exists=\(exists) size=\(size ?? -1) err=\(String(describing: error))"
            )
            errorMessage = (error as? TXTServiceError).map(describeServiceError)
                ?? L10n.text("error.file.open")
            return
        }

        guard myGeneration == openGeneration else {
            await txtService.close()
            isLoading = false
            return
        }

        // Set content ASAP so the view can start rendering
        textContent = loadResult.metadata.text
        totalTextLengthUTF16 = loadResult.metadata.totalTextLengthUTF16
        totalWordCount = loadResult.metadata.totalWordCount
        currentOffsetUTF16 = loadResult.restoredOffsetUTF16

        restoreSuppressUntil = loadResult.hadSavedPosition
            ? Date().addingTimeInterval(Self.restoreSuppressDuration)
            : nil

        // PERF: Show content immediately — session/lastOpened are non-blocking
        isOpenComplete = true
        isLoading = false

        // Stage 3: Start reading session (fire-and-forget, non-fatal)
        do {
            try lifecycle.beginSession()
        } catch {
            // Session failure is non-fatal — user can still read
        }

        // Stage 4: Update last opened (fire-and-forget)
        Task { await lifecycle.updateLastOpened() }

        // Bug #164: seed AI/TTS with the restored locator. The suppress
        // window in `updateScrollPosition` exists to drop TextKit relayout
        // storms (storm-zero updates that would overwrite the restored
        // offset downstream). It also drops the legitimate restored offset
        // — so without an explicit post here, `startTTS()` would still see
        // `aiCoordinator.currentLocator == nil` until the user scrolls.
        broadcastPosition(makeLocator())
    }

    /// Opens the TXT file using chapter-based lazy loading (WI-5).
    /// Falls back to full-text open if chapter-based loading fails.
    func openChapterBased(url: URL) async {
        guard beginOpen() else {
            DiagLog.write("openChapterBased REFUSED: open already in flight")
            return
        }
        defer { endOpen() }
        AppLogger.txt.debug("openChapterBased called")

        // Close first, claim the mode after: claiming before the close let a
        // bail-out leave the model describing a book it had just discarded.
        //
        // NO `guard !isLoading` here. `beginOpen()` above is the real lock and
        // already rejects a competing open. The extra loading check silently
        // returned whenever the flag happened to still be set — and the layout
        // switch closes the book BEFORE calling this, so a stale flag left the
        // reader with an empty view and "cannot open this file" (13:12:49 in
        // the field log: `layout switch` immediately followed by the error).
        // Unconditional. The old `if textContent != nil || chapterIndex != nil`
        // test skipped the close exactly when a PREVIOUS open had failed and
        // emptied the model — leaving the file service still marked open, so
        // every later attempt threw `alreadyOpen` within a few milliseconds and
        // the reader could never switch to the paged layout again. That is the
        // "switch mode and the book breaks" the reader kept reporting.
        await close()
        isLoading = false
        openedContinuously = false

        openGeneration += 1
        let myGeneration = openGeneration
        isOpenComplete = false
        isLoading = true
        errorMessage = nil

        let chapterLoadResult: TXTChapterLoadResult
        do {
            chapterLoadResult = try await TXTFileLoader.loadChapterBased(
                url: url, service: txtService,
                positionStore: positionStore, bookFingerprintKey: bookFingerprintKey
            )
        } catch is CancellationError {
            DiagLog.write("openChapterBased CANCELLED")
            AppLogger.txt.debug("openChapterBased cancelled")
            // Leaving the reader mid-load must not leave the file handle open:
            // the next open is then refused as "already open" for every book.
            await txtService.close()
            resetState(); isLoading = false; return
        } catch {
            DiagLog.write("openChapterBased FAILED err=\(String(describing: error)) exists=\(FileManager.default.fileExists(atPath: url.path))")
            AppLogger.txt.error("openChapterBased failed, falling back: \(error)")
            await txtService.close()
            guard consumeOpenFallback() else {
                isLoading = false
                errorMessage = L10n.text("error.file.open")
                return
            }
            isLoading = false; await open(url: url); return
        }

        guard myGeneration == openGeneration else {
            await txtService.close(); isLoading = false; return
        }

        let openResult = chapterLoadResult.chapterOpenResult
        chapterIndex = openResult.chapterIndex
        chapterContentLoader = openResult.contentLoader
        currentChapterIdx = chapterLoadResult.initialChapterIndex

        let chapters = openResult.chapterIndex.chapters
        if !chapters.isEmpty {
            let target = chapters[chapterLoadResult.initialChapterIndex]
            do {
                let text = try await openResult.contentLoader.loadChapter(target)
                currentChapterText = text; textContent = text
            } catch {
                AppLogger.txt.error("loadChapter failed: \(error)")
                resetChapterState(); await txtService.close()
                guard consumeOpenFallback() else {
                    isLoading = false
                    errorMessage = L10n.text("error.file.open")
                    return
                }
                isLoading = false; await open(url: url); return
            }
        } else {
            currentChapterText = ""; textContent = ""
        }

        totalTextLengthUTF16 = openResult.chapterIndex.totalTextLengthUTF16
        totalWordCount = 0

        if chapterLoadResult.hadSavedPosition, !chapters.isEmpty {
            let ch = chapters[chapterLoadResult.initialChapterIndex]
            currentChapterLocalUTF16 = chapterLoadResult.restoredLocalOffsetUTF16
            currentOffsetUTF16 = ch.globalStartUTF16 + chapterLoadResult.restoredLocalOffsetUTF16
        } else {
            currentChapterLocalUTF16 = 0
            currentOffsetUTF16 = 0
        }

        restoreSuppressUntil = chapterLoadResult.hadSavedPosition
            ? Date().addingTimeInterval(Self.restoreSuppressDuration) : nil

        isOpenComplete = true; isLoading = false
        AppLogger.txt.debug("openChapterBased done: chapters=\(openResult.chapterIndex.chapters.count) initialIdx=\(chapterLoadResult.initialChapterIndex) isChapterMode=\(self.isChapterMode) hadSaved=\(chapterLoadResult.hadSavedPosition) localOffset=\(self.currentChapterLocalUTF16)")
        do { try lifecycle.beginSession() } catch { /* non-fatal */ }
        Task { await lifecycle.updateLastOpened() }

        if !chapters.isEmpty {
            let loader = openResult.contentLoader
            let idx = chapterLoadResult.initialChapterIndex
            Task.detached { [chapters] in
                await loader.preloadAdjacent(currentIndex: idx, chapters: chapters)
            }
        }

        // Bug #164 (round-1 audit fix): seed AI/TTS with the restored
        // chapter-mode locator. Same rationale as `open(...)` above —
        // suppress-window logic drops the storm-zero updates AND the
        // legitimate restored offset, so we post once explicitly.
        broadcastPosition(makeLocator())
    }

    /// Opens a chaptered TXT file as one continuous scrollable surface
    /// (Bug #180 re-scoped fix). Builds the whole-book chunk array + the
    /// chapter-offset index, then resolves the saved position to a
    /// document-global offset. Falls back to legacy full-text `open` if the
    /// underlying chapter-based load fails. If the file has no chapters, the
    /// continuous surface is not built (caller routes to a non-continuous path).
    /// Switch to the paged model WITHOUT touching the file.
    ///
    /// The decoded text is already in memory, so the chapter index and the
    /// content loader are rebuilt from it — same rule detection, same synthetic
    /// chapter fallback. Re-opening the file (what a layout switch used to do)
    /// is slower and is why a failed switch could leave the reader empty: any
    /// I/O or service-state hiccup swallowed the whole book.
    @discardableResult
    func rebuildPagedFromMemory() -> Bool {
        guard let text = textContent, !text.isEmpty else {
            DiagLog.write("rebuildPagedFromMemory: content not ready (nil or empty)")
            return false
        }
        let ns = text as NSString
        let data = text.data(using: .utf8) ?? Data()
        let rule = TXTTocRuleEngine.detectBestRule(
            text: text, rules: TXTTocRuleEngine.defaultRules
        )
        let index = TXTService.buildChapterIndexFromFullText(
            fullText: ns,
            totalBytes: Int64(data.count),
            encodingName: "UTF-8",
            rule: rule
        )
        guard !index.chapters.isEmpty else {
            DiagLog.write("rebuildPagedFromMemory: no chapters")
            return false
        }

        chapterIndex = index
        chapterContentLoader = TXTChapterContentLoader(fileData: data, encoding: .utf8)

        // Stay where the reader was, by character offset.
        let global = min(max(currentOffsetUTF16, 0), ns.length)
        let idx = index.chapters.lastIndex(where: { $0.globalStartUTF16 <= global }) ?? 0
        currentChapterIdx = idx
        let chapter = index.chapters[idx]
        let start = min(max(chapter.globalStartUTF16, 0), ns.length)
        let length = min(chapter.textLengthUTF16, ns.length - start)
        currentChapterText = ns.substring(
            with: NSRange(location: start, length: max(length, 0))
        )
        currentChapterLocalUTF16 = max(global - start, 0)

        openedContinuously = false
        isOpenComplete = true
        isLoading = false
        errorMessage = nil
        DiagLog.write("rebuildPagedFromMemory ok chapters=\(index.chapters.count) at=\(idx)")
        return true
    }

    /// Switch to the scrolling model WITHOUT touching the file — the mirror of
    /// `rebuildPagedFromMemory`, and the way the reference reader switches: the
    /// text is already in memory, so a mode change only rebuilds the display
    /// model. Re-opening the file here is what made a switch slow and, when the
    /// service refused, dropped the reader back to scrolling.
    @discardableResult
    func rebuildContinuousFromMemory() -> Bool {
        guard let text = textContent, !text.isEmpty else {
            DiagLog.write("rebuildContinuousFromMemory: content not ready")
            return false
        }
        let built = TXTContinuousChunkBuilder.build(fullText: text)
        guard !built.chunks.isEmpty else {
            DiagLog.write("rebuildContinuousFromMemory: no chunks")
            return false
        }
        continuousChunks = built.chunks
        continuousChunkStartOffsets = built.chunkStartOffsets
        openedContinuously = true
        isOpenComplete = true
        isLoading = false
        errorMessage = nil
        DiagLog.write("rebuildContinuousFromMemory ok chunks=\(built.chunks.count)")
        return true
    }

    func openContinuous(url: URL) async {
        guard beginOpen() else {
            DiagLog.write("openContinuous REFUSED: open already in flight")
            return
        }
        defer { endOpen() }
        AppLogger.txt.debug("openContinuous called")

        // The close below wipes the book, so a bail-out after it would leave
        // the reader with nothing. Nothing here waits on `isOpening` (that
        // would wait on itself), and no `guard !isLoading` either — see the
        // note in `openChapterBased`: it rejected legitimate layout switches.
        await close()   // unconditional, see openChapterBased
        // `close()` leaves the loading flag as it found it — a prior failed
        // open could have parked it at true, which made this open bail out
        // right after wiping the book.
        isLoading = false

        // The mode is claimed by `resetState()`/the success path, not here: a
        // failed attempt that abandoned the previous layout would otherwise
        // leave the model announcing a layout whose content does not exist.
        openedContinuously = false

        openGeneration += 1
        let myGeneration = openGeneration
        isOpenComplete = false
        isLoading = true
        errorMessage = nil

        let chapterLoadResult: TXTChapterLoadResult
        do {
            chapterLoadResult = try await TXTFileLoader.loadChapterBased(
                url: url, service: txtService,
                positionStore: positionStore, bookFingerprintKey: bookFingerprintKey
            )
        } catch is CancellationError {
            DiagLog.write("openContinuous CANCELLED")
            AppLogger.txt.debug("openContinuous cancelled")
            await txtService.close()
            resetState(); isLoading = false; return
        } catch {
            AppLogger.txt.error("openContinuous failed, falling back: \(error)")
            await txtService.close()
            guard consumeOpenFallback() else {
                openedContinuously = false
                isLoading = false
                errorMessage = L10n.text("error.file.open")
                return
            }
            isLoading = false; await open(url: url); return
        }

        guard myGeneration == openGeneration else {
            // A newer open owns the state; this one never built continuous data.
            openedContinuously = false
            await txtService.close(); isLoading = false; return
        }

        let openResult = chapterLoadResult.chapterOpenResult
        let index = openResult.chapterIndex

        // Continuous scroll only solves the multi-chapter SWAP jump. A book
        // with fewer than 2 chapters (a non-chaptered file — `openChapterBased`
        // synthesizes exactly one synthetic chapter for short non-chaptered
        // text) never swaps, so it keeps the legacy small-file / large-file
        // rendering split. This preserves the plan's "non-chaptered TXT
        // unchanged" invariant.
        guard index.chapters.count >= 2 else {
            AppLogger.txt.debug("openContinuous: <2 chapters, falling back to chapter-based")
            await txtService.close()
            guard consumeOpenFallback() else {
                openedContinuously = false
                isLoading = false
                errorMessage = L10n.text("error.file.open")
                return
            }
            isLoading = false
            await openChapterBased(url: url); return
        }

        // Decode the whole book once and split it into the continuous-surface
        // chunk array. A decode failure (or empty book) falls back to the
        // legacy chapter-based open so the user can still read.
        let fullText: String
        do {
            fullText = try await openResult.contentLoader.fullDecodedText()
        } catch {
            AppLogger.txt.error("openContinuous full decode failed, falling back: \(error)")
            await txtService.close()
            guard consumeOpenFallback() else {
                openedContinuously = false
                isLoading = false
                errorMessage = L10n.text("error.file.open")
                return
            }
            isLoading = false
            await openChapterBased(url: url); return
        }

        guard myGeneration == openGeneration else {
            // A newer open owns the state; this one never built continuous data.
            openedContinuously = false
            await txtService.close(); isLoading = false; return
        }

        let chunkResult = TXTContinuousChunkBuilder.build(fullText: fullText)
        guard !chunkResult.chunks.isEmpty else {
            // Empty book — fall back to the chapter-based path which handles
            // the empty-file case explicitly.
            AppLogger.txt.debug("openContinuous: empty book, falling back to chapter-based")
            await txtService.close()
            guard consumeOpenFallback() else {
                openedContinuously = false
                isLoading = false
                errorMessage = L10n.text("error.file.open")
                return
            }
            isLoading = false
            await openChapterBased(url: url); return
        }

        // Content exists from here on, so the mode is true at the same moment
        // it becomes renderable.
        openedContinuously = true
        chapterIndex = index
        chapterContentLoader = openResult.contentLoader
        chapterOffsetIndex = TXTChapterOffsetIndex.build(from: index)
        continuousChunks = chunkResult.chunks
        continuousChunkStartOffsets = chunkResult.chunkStartOffsets
        textContent = fullText
        currentChapterText = fullText
        totalTextLengthUTF16 = index.totalTextLengthUTF16
        totalWordCount = 0

        // Resolve the saved position to a document-global offset. The loader
        // already parsed `txtchapter:idx:local` / legacy global locators into
        // (chapterIndex, localOffset); convert to global via the offset index.
        //
        // Codex round-1 audit fix [Medium]: derive `currentChapterIdx` /
        // `currentChapterLocalUTF16` FROM the computed global offset rather
        // than trusting the saved (idx, local) pair. `resolveChapterPosition`
        // can clamp `localOffset` to `textLengthUTF16` at an exact chapter
        // end, which makes the global offset land on the NEXT chapter's
        // start. Deriving keeps the continuous-mode "chapter is a function
        // of global offset" invariant — so `makeLocator` does not emit a
        // stale `txtchapter:` href before the first scroll callback arrives.
        if chapterLoadResult.hadSavedPosition, !index.chapters.isEmpty,
           let offsetIndex = chapterOffsetIndex {
            let savedIdx = chapterLoadResult.initialChapterIndex
            let savedLocal = chapterLoadResult.restoredLocalOffsetUTF16
            let rawGlobal = offsetIndex.globalStart(ofChapter: savedIdx) + savedLocal
            let globalOffset = min(max(rawGlobal, 0), totalTextLengthUTF16)
            continuousRestoreGlobalOffset = globalOffset > 0 ? globalOffset : nil
            currentOffsetUTF16 = globalOffset
            let derivedIdx = offsetIndex.chapterContaining(globalOffset)
            currentChapterIdx = derivedIdx
            currentChapterLocalUTF16 = globalOffset - offsetIndex.globalStart(ofChapter: derivedIdx)
        } else {
            continuousRestoreGlobalOffset = nil
            currentOffsetUTF16 = 0
            currentChapterIdx = 0
            currentChapterLocalUTF16 = 0
        }

        restoreSuppressUntil = chapterLoadResult.hadSavedPosition
            ? Date().addingTimeInterval(Self.restoreSuppressDuration) : nil

        isOpenComplete = true; isLoading = false
        AppLogger.txt.debug("openContinuous done: chapters=\(index.chapters.count) chunks=\(chunkResult.chunks.count) restoreGlobal=\(self.continuousRestoreGlobalOffset ?? -1)")
        do { try lifecycle.beginSession() } catch { /* non-fatal */ }
        Task { await lifecycle.updateLastOpened() }

        // Bug #164: seed AI/TTS with the restored locator (see `open`).
        broadcastPosition(makeLocator())
    }

    // MARK: - Chapter Navigation (WI-5)

    /// Navigates to a specific chapter by index. No-op if out of bounds or not in chapter mode.
    /// Used by TOC / Contents-toolbar chapter jumps in the legacy single-chapter
    /// (Paged) path. In continuous mode the container's `onNavigate` instead
    /// publishes the target as a document-global `uiState.scrollToOffset`
    /// (no text swap); this swap path is the Paged fallback only.
    func navigateToChapter(_ index: Int) async {
        guard let chIdx = chapterIndex, let loader = chapterContentLoader,
              index >= 0, index < chIdx.chapters.count else { return }
        let chapter = chIdx.chapters[index]
        AppLogger.txt.debug("navigateToChapter: idx=\(index) title=\(chapter.title)")
        do {
            let text = try await loader.loadChapter(chapter)
            currentChapterIdx = index; currentChapterText = text; textContent = text
            currentChapterLocalUTF16 = 0 // Start at top of new chapter
            // Use globalStartUTF16 only if populated; otherwise estimate from byte ratio
            if chapter.globalStartUTF16 >= 0 {
                currentOffsetUTF16 = chapter.globalStartUTF16
            } else {
                // Estimate: byte position × average chars/byte ratio
                let totalBytes = chIdx.totalBytes
                let totalUTF16 = totalTextLengthUTF16
                if totalBytes > 0, totalUTF16 > 0 {
                    currentOffsetUTF16 = Int(Double(chapter.startByte) / Double(totalBytes) * Double(totalUTF16))
                } else {
                    currentOffsetUTF16 = 0
                }
            }
            // Bug #164 (round-1 audit fix): chapter nav writes
            // `currentOffsetUTF16` directly without going through
            // `updateScrollPosition`, so without an explicit post AI/TTS
            // would keep using the previous chapter's locator until the
            // user scrolls. Round-2 audit fix: only broadcast on the
            // successful-load path so a failed `loadChapter` doesn't emit
            // a bogus position-change event.
            broadcastPosition(makeLocator())
        } catch { errorMessage = String(format: L10n.text("error.chapter.load", comment: ""), index + 1) }
        let chapters = chIdx.chapters
        Task.detached { [index] in
            await loader.preloadAdjacent(currentIndex: index, chapters: chapters)
        }
    }

    /// Navigates to the chapter containing the given global UTF-16 offset.
    /// If globalStartUTF16 is populated, uses exact match.
    /// Otherwise estimates chapter from byte-position ratio. (GH #30)
    func navigateToGlobalOffset(_ globalUTF16: Int) async {
        guard let chIdx = chapterIndex, !chIdx.chapters.isEmpty else { return }

        // Check if offsets are populated
        let hasOffsets = chIdx.chapters.first(where: { $0.globalStartUTF16 >= 0 }) != nil

        if hasOffsets {
            var targetIndex = 0
            for (i, ch) in chIdx.chapters.enumerated() {
                guard ch.globalStartUTF16 >= 0 else { continue }
                if ch.globalStartUTF16 <= globalUTF16 {
                    targetIndex = i
                } else {
                    break
                }
            }
            await navigateToChapter(targetIndex)
        } else {
            // Estimate: map UTF-16 offset to byte position, find containing chapter
            let totalUTF16 = max(totalTextLengthUTF16, 1)
            let fraction = Double(globalUTF16) / Double(totalUTF16)
            let estimatedByte = Int64(fraction * Double(chIdx.totalBytes))
            var targetIndex = 0
            for (i, ch) in chIdx.chapters.enumerated() {
                if ch.startByte <= estimatedByte {
                    targetIndex = i
                } else {
                    break
                }
            }
            await navigateToChapter(targetIndex)
        }
    }

    /// Navigates the reader in response to a Contents / TOC entry tap,
    /// identified by the tapped entry's document-global UTF-16 `offset`.
    ///
    /// Bug #234: the chapter-mode (Paged) TOC tap previously resolved the
    /// target chapter by matching the tapped entry's *title* string (the
    /// removed `navigateToChapterByTitle`). Its `firstIndex(where: title ==)`
    /// returned the *first* chapter sharing that title, so duplicate or
    /// empty chapter titles — common in real TXT books — navigated to the
    /// wrong chapter, and any title drift produced a silent no-op. A TOC
    /// entry's global UTF-16 offset is unique per chapter, so resolving by
    /// offset (`navigateToGlobalOffset`) is unambiguous.
    func navigateToTOCTap(globalOffsetUTF16 offset: Int) async {
        if chapterIndex != nil {
            await navigateToGlobalOffset(offset)
        } else {
            updateScrollPosition(charOffsetUTF16: offset)
        }
    }

    /// Advances to the next chapter. No-op if already at the last chapter.
    func nextChapter() async { await navigateToChapter(currentChapterIdx + 1) }

    /// Goes back to the previous chapter. No-op if already at the first chapter.
    func previousChapter() async { await navigateToChapter(currentChapterIdx - 1) }

    /// Closes the reader, ending the session and flushing state.
    /// Order is load-bearing (bugs #34, #45): saveNow → recordProgress → end → stats → notify.
    func close() async {
        openGeneration += 1

        let locator = (textContent != nil && isOpenComplete) ? makeLocator() : nil
        await lifecycle.close(locator: locator)

        await txtService.close()
        resetState()
    }

    /// Called when the app moves to background while reader is open.
    /// Awaits the position save to guarantee it completes before iOS suspends.
    func onBackground() async {
        let locator = textContent != nil ? makeLocator() : nil
        await lifecycle.onBackground(locator: locator)
    }

    /// Called when the app returns to foreground with reader open.
    func onForeground() {
        guard textContent != nil else { return }
        if let error = lifecycle.onForeground() {
            errorMessage = error
        }
    }

    // MARK: - Position Updates

    /// Called when the scroll position changes. Offset is in UTF-16 code units.
    /// In continuous mode (Bug #180), the offset is document-global: the table
    /// reports document-global offsets via `chunkStartOffsets`, and
    /// `currentChapterIdx` is DERIVED from it. In chapter (Paged) mode, the
    /// bridge reports chapter-local offsets and the global offset is computed.
    /// In non-chapter mode, local == global.
    func updateScrollPosition(charOffsetUTF16: Int) {
        guard textContent != nil, isOpenComplete else { return }
        let clamped = clampOffset(charOffsetUTF16)

        if let offsetIndex = chapterOffsetIndex {
            // Continuous mode: incoming offset is already document-global.
            // Derive the chapter; store global + chapter-local.
            currentOffsetUTF16 = clamped
            let idx = offsetIndex.chapterContaining(clamped)
            currentChapterIdx = idx
            currentChapterLocalUTF16 = clamped - offsetIndex.globalStart(ofChapter: idx)
        } else if isChapterMode, let chapters = chapterIndex?.chapters,
                  currentChapterIdx < chapters.count {
            // Chapter (Paged) mode: the bridge offset is local to the chapter.
            let chapter = chapters[currentChapterIdx]
            currentChapterLocalUTF16 = clamped
            let globalStart = chapter.globalStartUTF16 >= 0 ? chapter.globalStartUTF16 : 0
            currentOffsetUTF16 = globalStart + clamped
        } else {
            currentChapterLocalUTF16 = clamped
            currentOffsetUTF16 = clamped
        }

        // Suppress scroll position saves during the post-restore settling window.
        if let suppressUntil = restoreSuppressUntil {
            if Date() < suppressUntil { return }
            restoreSuppressUntil = nil
        }

        let locator = makeLocator()
        lifecycle.recordProgressAndScheduleSave(locator: locator)

        // Bug #164: broadcast the live position so AI/TTS pick up the user's
        // current scroll point. Native TXT (UITextView) was the only reader
        // path that wasn't posting this notification, so `startTTS()` always
        // saw `aiCoordinator.currentLocator == nil` and started from offset 0
        // even after the user had scrolled. Posting AFTER the suppress check
        // mirrors the existing save behaviour: storm-zero updates during the
        // post-restore settling window must not overwrite the restored
        // position downstream.
        broadcastPosition(locator)
    }

    /// Bug #164: posts `.readerPositionDidChange` with the supplied locator
    /// so the cross-component bus (AI coordinator / TTS) sees this view
    /// model's live position. Single source of truth for "TXT position
    /// changed" — every state mutation that moves the user's reading point
    /// (scroll, chapter nav, restore-on-open) routes through here.
    /// Suppress-window callers MUST gate this themselves (see
    /// `updateScrollPosition`); explicit non-storm callers (open / chapter
    /// nav) post unconditionally so the restored or jumped-to offset reaches
    /// AI/TTS even before the first user-driven scroll.
    private func broadcastPosition(_ locator: Locator) {
        NotificationCenter.default.post(
            name: .readerPositionDidChange, object: locator
        )
    }

    // MARK: - Selection

    /// Called when the user's text selection changes.
    /// A zero-width range (start == end) is a cursor, not a selection — clear it.
    func updateSelection(startUTF16: Int, endUTF16: Int) {
        if startUTF16 == endUTF16 {
            currentSelectionStart = nil
            currentSelectionEnd = nil
        } else {
            currentSelectionStart = clampOffset(min(startUTF16, endUTF16))
            currentSelectionEnd = clampOffset(max(startUTF16, endUTF16))
        }
    }

    /// Clears the current selection.
    func clearSelection() {
        currentSelectionStart = nil
        currentSelectionEnd = nil
    }

    // MARK: - Private: Locator Construction

    /// Full locator for position persistence.
    /// GH #30: In chapter mode, encodes chapter index + local offset in `href`
    /// so restore uses the index directly — no global offset reverse-mapping.
    func makeLocator() -> Locator {
        let progression = totalTextLengthUTF16 > 0
            ? Double(currentOffsetUTF16) / Double(totalTextLengthUTF16)
            : 0.0

        let chapterHref: String? = isChapterMode
            ? "txtchapter:\(currentChapterIdx):\(currentChapterLocalUTF16)"
            : nil

        AppLogger.txt.debug("makeLocator: isChapterMode=\(self.isChapterMode) chIdx=\(self.currentChapterIdx) local=\(self.currentChapterLocalUTF16) href=\(chapterHref ?? "nil")")

        return Locator.validated(
            bookFingerprint: bookFingerprint,
            href: chapterHref,
            totalProgression: progression,
            charOffsetUTF16: currentOffsetUTF16
        ) ?? Locator(
            bookFingerprint: bookFingerprint,
            href: chapterHref, progression: nil, totalProgression: progression,
            cfi: nil, page: nil,
            charOffsetUTF16: currentOffsetUTF16,
            charRangeStartUTF16: nil, charRangeEndUTF16: nil,
            textQuote: nil, textContextBefore: nil, textContextAfter: nil
        ).repairedForCanonicalization()   // #109 WI-2: repair (not recreate as
        // invalid) on a non-finite progression; persistence repairs again.
    }

    // MARK: - Private: State Reset

    private func resetState() {
        // A closed book has no mode. Leaving the flag set made a reopened or
        // reused model claim "still continuous" and skip the layout switch.
        openedContinuously = false
        textContent = nil
        totalTextLengthUTF16 = 0
        totalWordCount = 0
        currentOffsetUTF16 = 0
        currentSelectionStart = nil
        currentSelectionEnd = nil
        isOpenComplete = false
        restoreSuppressUntil = nil
        resetChapterState()
    }

    private func resetChapterState() {
        chapterIndex = nil
        currentChapterIdx = 0
        currentChapterText = nil
        chapterContentLoader = nil
        currentChapterLocalUTF16 = 0
        // Bug #180: clear continuous-scroll state.
        chapterOffsetIndex = nil
        continuousChunks = nil
        continuousChunkStartOffsets = nil
        continuousRestoreGlobalOffset = nil
    }

    // MARK: - Private: Offset Clamping

    private func clampOffset(_ offset: Int) -> Int {
        min(max(offset, 0), totalTextLengthUTF16)
    }

    // MARK: - Private: Error Description

    private func describeServiceError(_ error: TXTServiceError) -> String {
        switch error {
        case .fileNotFound: return L10n.text("txtreaderviewmodel.swift.the.file.could.not.be.found")
        case .encodingDetectionFailed: return L10n.text("txtreaderviewmodel.swift.could.not.detect.file.encoding")
        case .decodingFailed: return L10n.text("txtreaderviewmodel.swift.the.file.could.not.be.decoded")
        case .notOpen: return L10n.text("txtreaderviewmodel.swift.no.file.is.currently.open")
        case .alreadyOpen: return L10n.text("txtreaderviewmodel.swift.a.file.is.already.open")
        }
    }
}

// MARK: - TXTTextViewBridgeDelegate Conformance

#if canImport(UIKit)
extension TXTReaderViewModel: TXTTextViewBridgeDelegate {
    func scrollPositionDidChange(topCharOffsetUTF16: Int) {
        updateScrollPosition(charOffsetUTF16: topCharOffsetUTF16)
    }

    func selectionDidChange(utf16Range: UTF16Range) {
        updateSelection(startUTF16: utf16Range.startUTF16, endUTF16: utf16Range.endUTF16)
    }
}
#endif
