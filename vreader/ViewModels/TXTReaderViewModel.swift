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

    /// What `rebuildPagedFromMemory` managed to do. A Bool could not express
    /// "asked for paged, index not built yet", which is exactly the state the
    /// progressive open creates — and the callers silently assumed "true" meant
    /// a paged surface existed.
    enum PagedRebuild {
        /// Paged surface is live.
        case rebuilt
        /// Index is being built off-thread; the current surface stays until it
        /// lands, then `adoptChapterIndex` switches over.
        case indexPending
        /// No text in memory; nothing to rebuild from.
        case unavailable
    }

    /// The reader asked for paged and is waiting for the index. Read by
    /// `adoptChapterIndex` so the switch happens when the data is actually
    /// there, instead of the view guessing.
    private(set) var wantsPagedLayout = false

    /// What the reader picked in settings, as last applied. The surface's own
    /// `openedContinuously` describes what is on screen, which during a switch
    /// is still the old mode — the index-completion path has to read the
    /// intent, or a switch made before the index existed finishes as scrolling.
    private(set) var layoutPreference: EPUBLayoutPreference?

    /// A background chapter-index build is already running. Without this, a
    /// layout switch during the progressive open started a SECOND whole-book
    /// scan on top of the one already in flight.
    private var indexBuildInFlight = false

    /// Serializes layout-mode handoffs. The renderer reports offsets while
    /// SwiftUI is reconciling the old and new surfaces; only one handoff may
    /// capture and consume that canonical document-global offset at a time.
    private var isSwitchingPageMode = false

    /// Identity of the book currently in memory, so a layout switch can rebuild
    /// the chapter index without touching the file again.
    private var openedURL: URL?
    private var openedEncoding: String = "UTF-8"
    private var openedByteCount: Int64 = 0

    /// Total text length in UTF-16 code units.
    private(set) var totalTextLengthUTF16: Int = 0

    /// Total word count from metadata.
    private(set) var totalWordCount: Int = 0

    /// Current scroll position as UTF-16 char offset (global/book-level, for persistence).
    private(set) var currentOffsetUTF16: Int = 0

    /// Current scroll position within the displayed chapter (local, for progress bar).
    /// In non-chapter mode, equals currentOffsetUTF16.
    private(set) var currentChapterLocalUTF16: Int = 0
    /// A chapter-relative offset the paged surface must land on once the new
    /// chapter is cut (a cross-chapter turn, a TOC tap, a search hit). A page
    /// number cannot carry across paginations; an offset can.
    var pendingPagedJumpOffset: Int?
    /// Bumped for every jump request. The surface clears a request only when
    /// it lands, and only if the token still matches — an ordinary page turn
    /// reporting its offset must not swallow a jump that has not run yet.
    var pendingPagedJumpToken: Int = 0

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
    /// `openChapterBased`); without this counter a file that fails both ways
    /// re-enters forever and the reader stays on "loading".
    private var openFallbackDepth: Int = 0

    /// True while an open is running. Two readers can briefly share a cached
    /// model when a book is reopened before its first load returns; the second
    /// must wait for the first rather than drive the same model again.
    private(set) var isOpening = false

    /// Claims the single open slot. Only an outermost entry gets it; a
    /// fallback that runs inside the same open keeps going without asking,
    /// so a failed decode can still hand off to the chapterless path.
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
            runQueuedOpen()
        }
    }

    /// The newest open that arrived while another was in flight. Only the last
    /// one matters: the reader has already told us which book they want.
    private var queuedOpen: (() async -> Void)?

    private func enqueueOpen(_ work: @escaping () async -> Void) {
        queuedOpen = work
    }

    private func runQueuedOpen() {
        guard let work = queuedOpen else { return }
        queuedOpen = nil
        Task { @MainActor in await work() }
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
    /// True after open() completes position restore. Guards close() from saving
    /// stale position 0 when close() races with an in-progress open().
    /// Read by the container after a layout switch to know whether the new
    /// model actually built, so it can roll back instead of showing an error.
    private(set) var isOpenComplete = false
    /// Time until which scroll position saves are suppressed after a position restore.
    /// Handles any residual TextKit relayout callbacks that escape the bridge-level guard.
    private var restoreSuppressUntil: Date?
    /// The locator a paged open read before its index existed. Its chapter
    /// stamp is applied in `publishChapter`; cleared once consumed.
    private var pendingSavedLocator: Locator?
    /// 分页首布局专用锚点（章内 UTF-16）：由 publishChapter / openChapterBased
    /// 写入，repaginatePagedChapter 消费一次。避免活变量 currentChapterLocalUTF16
    /// 被冷窗口/切模式残留的全局偏移上报污染。
    private(set) var pagedRestoreAnchorLocalUTF16: Int?
    private(set) var pagedRestoreAnchorChapterIdx: Int?
    var hasPagedRestoreAnchorForCurrentChapter: Bool {
        pagedRestoreAnchorLocalUTF16 != nil && pagedRestoreAnchorChapterIdx == currentChapterIdx
    }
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
    /// `openProgressive` succeeds — the chaptered TXT in Scroll layout path.
    private(set) var chapterOffsetIndex: TXTChapterOffsetIndex?
    /// Whole-book text chunks fed to the continuous `UITableView` surface.
    private(set) var continuousChunks: [String]?
    /// Cumulative document-global UTF-16 start offset of each continuous chunk.
    private(set) var continuousChunkStartOffsets: [Int]?
    /// The document-global UTF-16 offset represented by the first currently
    /// loaded continuous chunk. A cold open initially renders only a window
    /// near the saved position; when the full decode arrives it returns to 0.
    private(set) var continuousLoadedStartUTF16: Int = 0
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

    /// Real chapter count: the synthetic "前言" preamble that holds the title
    /// page is the reader's own bookkeeping, not a chapter. Counting it made
    /// the header say 318 where Contents listed 317 for the same book.
    var totalChapterCount: Int { realChapterCount }

    private var realChapterCount: Int {
        guard let index = chapterIndex else { return 0 }
        return index.chapters.reduce(0) { count, chapter in
            count + (Self.isPreamble(chapter) ? 0 : 1)
        }
    }

    /// The preamble is a synthetic chapter holding the title page / blurb. It
    /// starts at offset 0 but is not a real chapter: the TOC skips it and so
    /// must every chapter counter, or the bottom bar reads one too many.
    static func isPreamble(_ chapter: TXTChapter) -> Bool {
        chapter.globalStartUTF16 == 0 && chapter.title == "前言"
    }

    /// 1-based position among the real chapters, or 0 for the preamble.
    var currentRealChapterNumber: Int {
        guard let index = chapterIndex,
              currentChapterIdx < index.chapters.count else { return 0 }
        var number = 0
        for i in 0...currentChapterIdx where !Self.isPreamble(index.chapters[i]) {
            number += 1
        }
        return number
    }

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
        // The RAW title from the index, not `currentChapterTitle`: that one is
        // the localized chrome label ("第 2 章 · …"), which never equals the
        // heading line. Comparing against it made the length 0 for every
        // regex chapter, so the heading was never restyled and the drop-cap
        // landed on the first digit in it (a big red "2" inside 第2章).
        let raw = chapterIndex.flatMap { index -> String? in
            index.chapters.indices.contains(currentChapterIdx)
                ? index.chapters[currentChapterIdx].title : nil
        }
        return Self.headingLineLength(
            chapterText: currentChapterText, chapterTitle: raw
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
            // Only this attempt's own state. `TXTService.open` clears its
            // `_isOpening` on error itself; a blind close here would shut down
            // a session a newer open established in the meantime.
            guard myGeneration == openGeneration else { return }
            resetState()
            isLoading = false
            return
        } catch {
            // Same teardown as the cancellation branch: the service handles
            // its own flags, and closing without a lease can take a newer
            // reader's session down with it.
            guard myGeneration == openGeneration else { return }
            resetState()
            isLoading = false
            let exists = FileManager.default.fileExists(atPath: url.path)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
            DiagLog.write(
                "txt open FAILED url=\(url.lastPathComponent) exists=\(exists) size=\(size ?? -1) err=\(String(describing: error))"
            )
            errorMessage = (error as? TXTServiceError).map(describeServiceError)
                ?? L10n.text("error.file.open")
            return
        }

        // Read the lease AFTER the load: opening is what bumps it, so the
        // number this attempt started with belongs to the previous session
        // and would never match its own.
        let serviceLease = await txtService.lease
        guard myGeneration == openGeneration else {
            // This attempt opened the file it loaded; a newer open has its own
            // session and closes the old one itself. Closing by that session's
            // lease is a no-op once somebody opened after it, so a late task
            // cannot shut down the reader now on screen.
            await txtService.close(lease: serviceLease)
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
            // The reader asked for a book while another one is still opening.
            // Dropping the tap leaves them staring at the wrong book; keep the
            // newest request and run it once the slot frees up.
            DiagLog.write("openChapterBased QUEUED: open already in flight")
            enqueueOpen { await self.openChapterBased(url: url) }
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
            // The service clears its own opening flag on failure. Closing here
            // without a lease would also take down a session that a newer open
            // established while this one was unwinding.
            guard myGeneration == openGeneration else { return }
            resetState(); isLoading = false; return
        } catch {
            DiagLog.write("openChapterBased FAILED err=\(String(describing: error)) exists=\(FileManager.default.fileExists(atPath: url.path))")
            AppLogger.txt.error("openChapterBased failed, falling back: \(error)")
            guard myGeneration == openGeneration else { return }
            guard consumeOpenFallback() else {
                isLoading = false
                errorMessage = L10n.text("error.file.open")
                return
            }
            isLoading = false; await open(url: url); return
        }

        let serviceLease = await txtService.lease
        guard myGeneration == openGeneration else {
            await txtService.close(lease: serviceLease); return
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
                // A close or a newer open may have run while the chapter was
                // decoding; publishing here would graft this book's text onto
                // whichever reader is open now.
                guard myGeneration == openGeneration else {
                    await txtService.close(lease: serviceLease)
                    return
                }
                currentChapterText = text; textContent = text
            } catch {
                AppLogger.txt.error("loadChapter failed: \(error)")
                guard myGeneration == openGeneration else {
                    await txtService.close(lease: serviceLease)
                    return
                }
                resetChapterState()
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

        pagedRestoreAnchorLocalUTF16 = currentChapterLocalUTF16
        pagedRestoreAnchorChapterIdx = currentChapterIdx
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

    /// Switches the model to paged. Either the index is already in memory and
    /// the switch is immediate, or it is still being built and the CURRENT
    /// surface stays put until it lands — returning `.indexPending` instead of
    /// pretending the paged model exists. That "pretending" was the state bug:
    /// the flag said ready while no paginator existed, and the view fell through
    /// to a fallback surface whose behaviour depended on evaluation order.
    @discardableResult
    func rebuildPagedFromMemory() -> PagedRebuild {
        guard let text = textContent, !text.isEmpty else {
            DiagLog.write("rebuildPagedFromMemory: content not ready (nil or empty)")
            return .unavailable
        }
        isLoading = false
        errorMessage = nil

        // Index already here (built during a scroll-layout open, where it is
        // shared data only): publish the chapter surface from it. Falling
        // through to "pending" here would re-scan the whole book for nothing.
        if let index = chapterIndex {
            // The intent is recorded BEFORE publishing: `publishChapter`
            // clears `wantsPagedLayout`, and a later index adoption must still
            // see that paged is what the reader asked for.
            layoutPreference = .paged
            publishChapter(from: index, text: text)
            isOpenComplete = true
            DiagLog.write("rebuildPagedFromMemory: rebuilt from index in memory")
            return .rebuilt
        }

        guard let url = openedURL else {
            DiagLog.write("rebuildPagedFromMemory: no book context to rebuild from")
            return .unavailable
        }
        wantsPagedLayout = true
        layoutPreference = .paged
        if indexBuildInFlight {
            DiagLog.write("rebuildPagedFromMemory: index build already running")
            return .indexPending
        }
        // Claim the slot BEFORE spawning: setting it inside the task left a
        // window where a second caller saw it free and started a duplicate
        // whole-book scan.
        indexBuildInFlight = true
        let generation = openGeneration
        let encoding = openedEncoding
        let bytes = openedByteCount
        Task { [weak self] in
            await self?.buildChapterIndexInBackground(
                text: text, encoding: encoding, bytes: bytes,
                url: url, generation: generation
            )
        }
        DiagLog.write("rebuildPagedFromMemory: index pending, surface unchanged")
        return .indexPending
    }

    /// Rebuilds the display mode from a document-global UTF-16 anchor. This is
    /// intentionally the one switch gateway: page indices are renderer-local
    /// and cannot survive a font, viewport, or layout-mode change.
    @discardableResult
    func switchPageMode(to layout: EPUBLayoutPreference?, atCanonicalOffset offset: Int) -> PagedRebuild? {
        guard !isSwitchingPageMode else { return nil }
        isSwitchingPageMode = true
        defer { isSwitchingPageMode = false }

        let canonical = min(max(offset, 0), totalTextLengthUTF16)
        currentOffsetUTF16 = canonical
        continuousRestoreGlobalOffset = canonical

        if layout != .paged {
            return rebuildContinuousFromMemory() ? .rebuilt : .unavailable
        }
        return rebuildPagedFromMemory()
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
        wantsPagedLayout = false
        layoutPreference = .scroll
        openedContinuously = true
        // Scrolling never consumes a chapter stamp: leaving it set let a later
        // paged entry apply a locator from a position the reader had already
        // moved away from.
        pendingSavedLocator = nil
        // Scrolling consumes global offsets: restore the map if a paged stint
        // cleared it.
        if chapterOffsetIndex == nil, let index = chapterIndex {
            chapterOffsetIndex = TXTChapterOffsetIndex.build(from: index)
        }
        isOpenComplete = true
        isLoading = false
        errorMessage = nil
        DiagLog.write("rebuildContinuousFromMemory ok chunks=\(built.chunks.count)")
        return true
    }

    /// Apple-Books style open: show the text at once, build the chapter index
    /// afterwards. Decoding plus a whole-book TOC scan used to happen before the
    /// first line could appear; neither is needed to START reading. The scroll
    /// surface needs only the decoded text, chunked — a split, not a scan.
    ///
    /// `layout` decides what the model claims right away: scrolling claims the
    /// continuous surface, paged leaves it unclaimed so the chapterless fallback
    /// shows the text until the real index lands.
    func openProgressive(url: URL, layout: EPUBLayoutPreference?) async {
        guard beginOpen() else {
            DiagLog.write("openProgressive QUEUED: open already in flight")
            let layout = layout
            enqueueOpen { await self.openProgressive(url: url, layout: layout) }
            return
        }
        defer { endOpen() }

        await close()
        isLoading = false
        openedContinuously = false
        openGeneration += 1
        let myGeneration = openGeneration
        isOpenComplete = false
        isLoading = true
        errorMessage = nil

        // Restore the locator before selecting a cold-cache window. Its canonical
        // UTF-16 offset is preserved throughout: the temporary chunks are simply
        // stamped with their document-global start offset.
        let savedLocator = try? await positionStore.loadPosition(
            bookFingerprintKey: bookFingerprintKey
        )
        guard myGeneration == openGeneration else {
            // A newer open owns `isLoading` and every other shared field. This
            // attempt writes nothing; touching the flag here would clear the
            // loading state of the open that replaced it.
            return
        }
        let savedCharOffset = savedLocator?.charOffsetUTF16 ?? 0
        if layout == .paged { pendingSavedLocator = savedLocator }

        // Hot handoff remains byte-for-byte the old path: it can publish the
        // complete source immediately and needs no streaming bridge.
        if let cached = TXTDecodedTextMemoryCache.shared.value(for: bookFingerprintKey) {
            publishPreparedText(
                TXTService.PreparedText(
                    text: cached.text, encoding: cached.encoding,
                    byteCount: cached.byteCount, wordCount: cached.wordCount
                ), url: url, layout: layout, savedOffset: savedCharOffset,
                hadSavedPosition: savedLocator?.charOffsetUTF16 != nil
            )
            startPreparedTextBackgroundWork(
                cached.text, encoding: cached.encoding, bytes: cached.byteCount,
                url: url, generation: myGeneration
            )
            DiagLog.write("openProgressive: memory text hit")
            return
        }

        // Cold open: decode only a ~512 KB window around the recovery point.
        // This is the sole awaited decode on the first-render path; the full
        // decode/cache write/index construction starts only after publication.
        // A UTF-16 locator cannot be passed to a byte-oriented window reader.
        // The first window supplies a decoded prefix ratio; one corrected read
        // moves the first paint near the recovered document coordinate.
        let initialByteHint = Int64(max(savedCharOffset, 0))
        let window: TXTService.PreparedTextWindow?
        // A file picked in Files (iCloud Drive, a provider) arrives as a
        // security-scoped URL. The window reader opens it off the main thread,
        // where the implicit grant from the picker has already lapsed, so the
        // scope has to be taken for the read and released after it.
        let scoped = url.startAccessingSecurityScopedResource()
        // The scope must outlive the fallback below too: the full open reads
        // the same URL again, and by then the picker's implicit grant is long
        // gone — releasing here would fail the fallback with a permission
        // error and report the book as unopenable.
        let scopeHeld = scoped
        defer { if scopeHeld { url.stopAccessingSecurityScopedResource() } }
        do {
            window = try await Task.detached(priority: .userInitiated) {
                let initial = try TXTService.prepareTextWindow(
                    at: url, aroundByteOffset: initialByteHint
                )
                guard let initial, savedCharOffset > 0,
                      initial.documentStartUTF16 > 0 else { return initial }

                let estimatedByteOffset = Int64(
                    (Double(savedCharOffset) / Double(initial.documentStartUTF16))
                    * Double(initialByteHint)
                )
                guard abs(estimatedByteOffset - initialByteHint) > 1 else { return initial }
                return try TXTService.prepareTextWindow(
                    at: url, aroundByteOffset: estimatedByteOffset
                )
            }.value
        } catch is CancellationError {
            guard myGeneration == openGeneration else { return }
            // The window read is a plain utility call, but the service this VM
            // holds may still be marked open from an earlier attempt. Closing
            // is idempotent and cheap; skipping it here is what left later
            // opens answering `alreadyOpen`.
            // This path never went through the actor's `open`, so it owns no
            // service session: closing here would shut down whichever book is
            // open now, and a late failure would take the new reader down with
            // it. Only this attempt's own state is cleaned up.
            resetState()
            isLoading = false
            return
        } catch {
            // Same teardown as the other two open paths. A service left
            // "open" here makes every later open answer `alreadyOpen`, which
            // the reader sees as a file that will not open.
            DiagLog.write("txt openProgressive FAILED: \(error)")
            // A newer open owns the state now; tearing it down here would
            // wipe a book that opened after this attempt was already gone.
            guard myGeneration == openGeneration else { return }
            resetState()
            errorMessage = error.localizedDescription
            isLoading = false
            return
        }
        guard myGeneration == openGeneration, let window else {
            if myGeneration == openGeneration {
                // Nothing readable in a window around the offset is not the
                // same as an unreadable file: fall back to the full open
                // before telling the reader the book cannot be opened.
                DiagLog.write("txt window nil, falling back to full open")
                await openChapterBased(url: url)
            }
            return
        }

        let windowText = window.text
        let built = TXTContinuousChunkBuilder.build(fullText: windowText)
        textContent = windowText
        openedURL = url
        openedEncoding = window.encoding
        openedByteCount = window.byteCount
        // Until full decode lands, this is deliberately the known window length
        // plus its global base. It prevents clamping the restored coordinate to
        // the small window and keeps locator/scroll handoff in global UTF-16.
        totalTextLengthUTF16 = window.documentStartUTF16 + windowText.utf16.count
        totalWordCount = TXTService.countWords(windowText)
        continuousChunks = built.chunks
        continuousChunkStartOffsets = built.chunkStartOffsets.map {
            $0 + window.documentStartUTF16
        }
        continuousLoadedStartUTF16 = window.documentStartUTF16
        layoutPreference = layout
        // Paged still renders the temporary continuous window until the full
        // text/index arrives; keep the mode continuous so it cannot attempt a
        // chapter index built from a partial document.
        openedContinuously = true
        isOpenComplete = true
        isLoading = false
        let windowEnd = totalTextLengthUTF16
        currentOffsetUTF16 = min(max(savedCharOffset, window.documentStartUTF16), windowEnd)
        currentChapterLocalUTF16 = currentOffsetUTF16
        continuousRestoreGlobalOffset = currentOffsetUTF16
        restoreSuppressUntil = savedLocator?.charOffsetUTF16 != nil
            ? Date().addingTimeInterval(Self.restoreSuppressDuration) : nil
        DiagLog.write(
            "openProgressive window ready: base=\(window.documentStartUTF16) chars=\(windowText.utf16.count) chunks=\(built.chunks.count) at=\(currentOffsetUTF16)"
        )
        do { try lifecycle.beginSession() } catch { }
        Task { await lifecycle.updateLastOpened() }
        broadcastPosition(makeLocator())

        Task { [weak self] in
            guard let self else { return }
            // The window's scope is gone by now: this task outlives the call
            // that took it. A URL outside the sandbox (Files, iCloud, a
            // document provider) loses read access the moment it is released,
            // so the full read has to claim its own.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                guard let prepared = try await Task.detached(priority: .utility, operation: {
                    try TXTService.prepareText(at: url)
                }).value else {
                    self.failBackgroundPreparedText(generation: myGeneration)
                    return
                }
                await self.adoptFullPreparedText(
                    prepared, url: url, layout: layout, savedOffset: savedCharOffset,
                    hadSavedPosition: savedLocator?.charOffsetUTF16 != nil,
                    generation: myGeneration
                )
            } catch is CancellationError {
                return
            } catch {
                await self.failBackgroundPreparedText(generation: myGeneration)
            }
        }
    }

    /// Publishes a complete prepared text (memory hit or post-window upgrade).
    /// The renderer uses document-global offsets, so restoring after replacing
    /// temporary chunks does not move the visible reading location.
    private func publishPreparedText(
        _ prepared: TXTService.PreparedText, url: URL, layout: EPUBLayoutPreference?,
        savedOffset: Int, hadSavedPosition: Bool
    ) {
        TXTDecodedTextMemoryCache.shared.insert(
            .init(text: prepared.text, encoding: prepared.encoding,
                  byteCount: prepared.byteCount, wordCount: prepared.wordCount),
            for: bookFingerprintKey
        )
        textContent = prepared.text
        openedURL = url
        openedEncoding = prepared.encoding
        openedByteCount = prepared.byteCount
        totalTextLengthUTF16 = prepared.text.utf16.count
        totalWordCount = prepared.wordCount
        let built = TXTContinuousChunkBuilder.build(fullText: prepared.text)
        continuousChunks = built.chunks
        continuousChunkStartOffsets = built.chunkStartOffsets
        continuousLoadedStartUTF16 = 0
        layoutPreference = layout
        openedContinuously = layout != .paged
        isOpenComplete = true
        isLoading = false
        currentOffsetUTF16 = min(max(savedOffset, 0), totalTextLengthUTF16)
        currentChapterLocalUTF16 = currentOffsetUTF16
        continuousRestoreGlobalOffset = currentOffsetUTF16
        restoreSuppressUntil = hadSavedPosition
            ? Date().addingTimeInterval(Self.restoreSuppressDuration) : nil
        DiagLog.write(
            "openProgressive full ready: \(totalTextLengthUTF16) chars, \(built.chunks.count) chunks, at=\(currentOffsetUTF16)"
        )
        do { try lifecycle.beginSession() } catch { }
        Task { await lifecycle.updateLastOpened() }
        broadcastPosition(makeLocator())
    }

    private func startPreparedTextBackgroundWork(
        _ text: String, encoding: String, bytes: Int64, url: URL, generation: Int
    ) {
        indexBuildInFlight = true
        Task { [weak self] in
            await self?.buildChapterIndexInBackground(
                text: text, encoding: encoding, bytes: bytes, url: url, generation: generation
            )
        }
    }

    private func adoptFullPreparedText(
        _ prepared: TXTService.PreparedText, url: URL, layout: EPUBLayoutPreference?,
        savedOffset: Int, hadSavedPosition: Bool, generation: Int
    ) {
        guard generation == openGeneration, !Task.isCancelled else { return }
        // Preserve a user scroll made while the cold window was visible. The
        // saved offset remains the fallback if no renderer update arrived.
        let liveOffset = currentOffsetUTF16
        publishPreparedText(
            prepared, url: url, layout: layout,
            savedOffset: liveOffset > 0 ? liveOffset : savedOffset,
            hadSavedPosition: hadSavedPosition
        )
        startPreparedTextBackgroundWork(
            prepared.text, encoding: prepared.encoding, bytes: prepared.byteCount,
            url: url, generation: generation
        )
    }

    private func failBackgroundPreparedText(generation: Int) {
        guard generation == openGeneration else { return }
        // The already-published window remains readable. Full decode failures
        // must never turn a successful first paint back into a blank error view.
        DiagLog.write("openProgressive: background full decode unavailable; keeping window")
    }

    /// Background half of `openProgressive`. No file access, no service state:
    /// rule detection + offset scan over the text already in memory, then the
    /// caches are written so the next open skips it entirely.
    private func buildChapterIndexInBackground(
        text: String, encoding: String, bytes: Int64, url: URL, generation: Int
    ) async {
        defer { indexBuildInFlight = false }
        let started = Date()
        let index = await Task.detached(priority: .utility) { () -> TXTChapterIndex in
            let rule = TXTTocRuleEngine.detectBestRule(
                text: text, rules: TXTTocRuleEngine.defaultRules
            )
            return TXTService.buildChapterIndexFromFullText(
                fullText: text as NSString, totalBytes: bytes,
                encodingName: encoding, rule: rule
            )
        }.value

        guard generation == openGeneration, !Task.isCancelled else { return }

        let cacheDir = TXTService.cacheDirectoryFor(url: url)
        let modDate = TXTService.fileModificationDateFor(url: url) ?? Date()
        try? TXTChapterIndexStore.save(
            index, cacheDir: cacheDir, fileByteCount: bytes, fileModDate: modDate
        )
        DiagLog.write(
            "openProgressive: index ready in \(Int(Date().timeIntervalSince(started) * 1000))ms chapters=\(index.chapters.count)"
        )

        adoptChapterIndex(index, text: text)
    }

    /// Makes a freshly built index usable: picks the chapter under the saved
    /// position and publishes the chapter text the paged surface renders.
    private func adoptChapterIndex(_ index: TXTChapterIndex, text: String) {
        // An empty index means the file itself is empty: every non-empty file
        // goes through the synthetic split, which always produces at least one
        // chapter. Keep the reader's intent and show the paged surface with no
        // pages rather than silently dropping back to scrolling, which is what
        // made a switch look like it had been undone.
        guard !index.chapters.isEmpty else {
            DiagLog.write("adoptChapterIndex: empty book, nothing to paginate")
            return
        }
        // Index + loader are shared data: both layouts need them (TOC, chapter
        // jumps). The CHAPTER DISPLAY state below is paged-only — publishing it
        // in the scrolling layout flipped `isChapterMode` on and left the model
        // in a mixed state that depended on which branch the view happened to
        // evaluate first.
        chapterIndex = index
        chapterContentLoader = TXTChapterContentLoader(decodedText: text, encoding: .utf8)

        // Publish the chapter surface only when the reader is actually asking
        // for paged: either they switched while the index was building, or the
        // book opened straight into paged layout. In a scrolling layout the
        // index is shared data only — publishing chapter text there put the
        // model in a mixed state where a view branch could flip the reader out
        // of scrolling.
        // The reader's intent, not the surface's state, decides: `isPagedMode`
        // reads the layout setting, so a switch made while the index was
        // building must land in paged even though `openedContinuously` is still
        // true at this point. Reading the flag instead is what made a switch
        // during a cache miss quietly finish in the scrolling layout.
        // Scrolling never publishes a chapter surface: its single-chapter
        // view replaces the whole-book list, and dragging past a chapter end
        // then goes nowhere. What scrolling needs from the index is the offset
        // map, which the branch below builds.
        guard wantsPagedLayout || layoutPreference == .paged else {
            // Scrolling reports DOCUMENT-GLOBAL offsets. This map is what tells
            // `updateScrollPosition` so; without it `isChapterMode` was true
            // while the map was nil and every global offset got re-read as
            // chapter-local, drifting positions, bookmarks and locators.
            chapterOffsetIndex = TXTChapterOffsetIndex.build(from: index)
            DiagLog.write("openProgressive: index ready, scroll layout keeps it shared-only")
            return
        }
        // Paged reports CHAPTER-LOCAL offsets, so the global map must be absent
        // or `updateScrollPosition` would add the chapter start a second time.
        chapterOffsetIndex = nil
        publishChapter(from: index, text: text)
        DiagLog.write("openProgressive: adopted chapter \(currentChapterIdx)/\(index.chapters.count)")
    }

    /// Publishes the chapter surface for `index` at the current position.
    /// Shared by the progressive open (index arrived) and the layout switch
    /// (index already present), so both produce identical state.
    private func publishChapter(from index: TXTChapterIndex, text: String) {
        guard !index.chapters.isEmpty else { return }
        let ns = text as NSString
        wantsPagedLayout = false
        // Reached only for paged surfaces (both callers set `.paged` first and
        // `adoptChapterIndex` guards on it). Reading `wantsPagedLayout` here was
        // self-defeating: the line above just cleared it, so the condition was
        // always true and the reader's intent — not the flag — decides.
        if layoutPreference != .scroll {
            openedContinuously = false
        }
        // Invariant: a paged surface reports CHAPTER-LOCAL offsets, so the
        // global map must be absent or `updateScrollPosition` adds the chapter
        // start twice. Clearing it here covers EVERY paged entry — including
        // scroll→paged when the index was already built, which skipped the
        // adopt path and used to leave the map behind.
        chapterOffsetIndex = nil
        // A paged session persists its position as a chapter stamp, because the
        // global offset under it is chapter-local. Resolve the stamp first; the
        // global offset is the fallback for books saved before the stamp.
        var global = min(max(currentOffsetUTF16, 0), ns.length)
        var idx: Int
        // The chapter stamp is a hint, not the truth. Chapter boundaries are
        // regenerated whenever the synthetic rule changes (a re-import, a new
        // 5000-character split), so a saved `txtchapter:3:900` may name a
        // chapter that no longer starts where it did. The global UTF-16 offset
        // is the one value that survives every re-split — use it unless the
        // stamp's chapter still exists AND agrees with that offset.
        if let locator = pendingSavedLocator,
           let saved = TXTFileLoader.savedChapter(locator, in: index),
           let stampIdx = index.chapters.firstIndex(where: {
               $0.globalStartUTF16 == saved.globalStartUTF16
           }),
           let savedOffset = locator.charOffsetUTF16,
           savedOffset >= stampIdxStart(index, stampIdx),
           savedOffset < stampIdxStart(index, stampIdx) + index.chapters[stampIdx].textLengthUTF16 {
            idx = stampIdx
            global = min(max(savedOffset, 0), ns.length)
        } else {
            idx = index.chapters.lastIndex(where: { $0.globalStartUTF16 <= global }) ?? 0
        }
        pendingSavedLocator = nil
        currentOffsetUTF16 = global
        currentChapterIdx = idx
        let chapter = index.chapters[idx]
        let start = min(max(chapter.globalStartUTF16, 0), ns.length)
        let length = min(chapter.textLengthUTF16, ns.length - start)
        currentChapterText = ns.substring(
            with: NSRange(location: start, length: max(length, 0))
        )
        currentChapterLocalUTF16 = max(global - start, 0)
        pagedRestoreAnchorLocalUTF16 = currentChapterLocalUTF16
        pagedRestoreAnchorChapterIdx = idx
    }

    /// 取走首布局锚点（只消费一次；章号不符返回 nil 并清掉陈旧值）。
    func consumePagedRestoreAnchor(chapterIndex: Int) -> Int? {
        defer {
            pagedRestoreAnchorLocalUTF16 = nil
            pagedRestoreAnchorChapterIdx = nil
        }
        guard pagedRestoreAnchorChapterIdx == chapterIndex else { return nil }
        return pagedRestoreAnchorLocalUTF16
    }

    /// Global start of a chapter, clamped to the text bounds.
    private func stampIdxStart(_ index: TXTChapterIndex, _ idx: Int) -> Int {
        guard idx >= 0, idx < index.chapters.count else { return 0 }
        return max(index.chapters[idx].globalStartUTF16, 0)
    }

    // MARK: - Chapter Navigation (WI-5)

    /// Navigates to a specific chapter by index. No-op if out of bounds or not in chapter mode.
    /// Used by TOC / Contents-toolbar chapter jumps in the legacy single-chapter
    /// (Paged) path. In continuous mode the container's `onNavigate` instead
    /// publishes the target as a document-global `uiState.scrollToOffset`
    /// (no text swap); this swap path is the Paged fallback only.
    /// - Parameter landingLocalUTF16: a chapter-LOCAL offset to land on.
    ///   Set in the SAME state update as the new chapter text so the paged
    ///   surface resolves it in its first relayout. Writing it afterwards let
    ///   the first bind use the stale page number and jump a frame later.
    func navigateToChapter(_ index: Int, landingLocalUTF16: Int? = nil) async {
        guard let chIdx = chapterIndex, let loader = chapterContentLoader,
              index >= 0, index < chIdx.chapters.count else { return }
        let chapter = chIdx.chapters[index]
        AppLogger.txt.debug("navigateToChapter: idx=\(index) title=\(chapter.title)")
        do {
            let text = try await loader.loadChapter(chapter)
            let previousIdx = currentChapterIdx
            pagedRestoreAnchorLocalUTF16 = nil
            pagedRestoreAnchorChapterIdx = nil
            currentChapterIdx = index; currentChapterText = text; textContent = text
            currentChapterLocalUTF16 = 0 // Start at top of new chapter
            var landingClamped = 0
            // 向后翻章且未指定落点时，分页应落在上一章末页：预置目标避免在
            // 落地窗口内 close/background 把章首 0 存成进度。
            let pagedIntent = layoutPreference == .paged || wantsPagedLayout
            let effectiveLanding: Int? = landingLocalUTF16
                ?? ((pagedIntent && index < previousIdx) ? max(text.utf16.count - 1, 0) : nil)
            if let landing = effectiveLanding {
                let length = text.utf16.count
                landingClamped = length > 0 ? min(max(landing, 0), length - 1) : 0
                currentChapterLocalUTF16 = landingClamped
                pendingPagedJumpOffset = landingClamped
                pendingPagedJumpToken &+= 1
            }
            // Use globalStartUTF16 only if populated; otherwise estimate from byte ratio.
            // The landing offset is INSIDE the chapter: the document offset has
            // to carry it too, or the locator broadcast below says "chapter
            // start" while the surface lands mid-chapter.
            let chapterStart: Int
            if chapter.globalStartUTF16 >= 0 {
                chapterStart = chapter.globalStartUTF16
            } else {
                // Estimate: byte position × average chars/byte ratio
                let totalBytes = chIdx.totalBytes
                let totalUTF16 = totalTextLengthUTF16
                if totalBytes > 0, totalUTF16 > 0 {
                    chapterStart = Int(Double(chapter.startByte) / Double(totalBytes) * Double(totalUTF16))
                } else {
                    chapterStart = 0
                }
            }
            currentOffsetUTF16 = chapterStart + landingClamped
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
            // Destination offset travels WITH the chapter load: set in the
            // same state update as the new text, so the first relayout lands
            // on it instead of binding the stale page number for a frame.
            let start = chIdx.chapters[targetIndex].globalStartUTF16
            let landing: Int? = start >= 0 ? max(globalUTF16 - start, 0) : nil
            await navigateToChapter(targetIndex, landingLocalUTF16: landing)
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
        // `close()` is what invalidates the in-flight open, so it also owns the
        // spinner that open started. Every stale guard now returns without
        // touching the flag; without this the reader stayed on "opening".
        isLoading = false
    }

    /// 立即写一次当前位置（翻页/自动翻页用），不等 2s 去抖。
    func persistPositionNow() async {
        guard textContent != nil, isOpenComplete else { return }
        await positionService.saveNow(locator: makeLocator())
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
    func updateScrollPosition(charOffsetUTF16: Int, immediate: Bool = false) {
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
        // 分页翻页（仿真/平移）实时落盘：放在抑制窗检查之后，恢复落位窗口内
        // 的瞬时上报不会覆盖存档。由分页回调传 immediate 决定（滚动桥走 2s
        // 去抖，避免章内滚动表面每 0.1s 写一次库）。
        if immediate, isChapterMode, chapterOffsetIndex == nil {
            let vm = self
            Task { @MainActor in await vm.persistPositionNow() }
        }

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

        // Write the chapter stamp whenever a chapter index exists, not only
        // when the model is in chapter mode. A paged session stores a
        // chapter-local reading, and the reopen path resolves the stamp before
        // the index is rebuilt; without it the reader landed near the start of
        // the book. The global offset stays as the always-valid fallback.
        let chapterHref: String? = chapterIndex != nil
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
        // The book identity must die with the text. Left behind, a later memory
        // rebuild would build an index for the PREVIOUS book and write it into
        // that book's cache directory.
        openedURL = nil
        openedEncoding = "UTF-8"
        openedByteCount = 0

        // A closed book has no mode. Leaving the flag set made a reopened or
        // reused model claim "still continuous" and skip the layout switch.
        openedContinuously = false
        layoutPreference = nil
        wantsPagedLayout = false
        textContent = nil
        totalTextLengthUTF16 = 0
        totalWordCount = 0
        currentOffsetUTF16 = 0
        currentSelectionStart = nil
        currentSelectionEnd = nil
        isOpenComplete = false
        restoreSuppressUntil = nil
        pendingSavedLocator = nil
        pagedRestoreAnchorLocalUTF16 = nil
        pagedRestoreAnchorChapterIdx = nil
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
        continuousLoadedStartUTF16 = 0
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
    /// 章内滚动桥（TXTTextViewBridge）上报章内局部偏移，任何时候都接受。
    func scrollPositionDidChange(topCharOffsetUTF16: Int) {
        updateScrollPosition(charOffsetUTF16: topCharOffsetUTF16)
    }

    /// 连续滚动桥（TXTChunkedReaderBridge）上报文档全局偏移：分页章节模式
    /// 下这是冷窗口/切模式残留滚动面的上报，不能当章内偏移写进来。
    func documentGlobalOffsetDidChange(topCharOffsetUTF16: Int) {
        if isChapterMode, layoutPreference == .paged || chapterOffsetIndex == nil { return }
        updateScrollPosition(charOffsetUTF16: topCharOffsetUTF16)
    }

    func selectionDidChange(utf16Range: UTF16Range) {
        updateSelection(startUTF16: utf16Range.startUTF16, endUTF16: utf16Range.endUTF16)
    }
}
#endif
