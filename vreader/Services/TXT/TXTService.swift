// Purpose: Production implementation of TXTServiceProtocol.
// Reads a TXT file, detects encoding, and returns metadata + content.
//
// Key decisions:
// - Actor-isolated for thread safety.
// - Uses NSString heuristic detection first (handles CJK, BOM, etc.).
// - Falls back to manual encoding attempts in safe order.
// - Catch-all encodings (ISO-8859-1, CP1252) tried last — they match any byte sequence.
// - Word count uses whitespace splitting (locale-independent).
// - Chapter-based open (WI-5) builds index from streaming blocks without full decode.
//
// @coordinates-with: TXTServiceProtocol.swift, TXTReaderViewModel.swift,
//   TXTChapterIndex.swift, TXTChapterIndexBuilder.swift, TXTChapterContentLoader.swift,
//   TXTChapterIndexStore.swift, TXTOffsetTranslator.swift, TXTTocRuleEngine.swift

import Foundation

/// Production TXT file loader.
actor TXTService: TXTServiceProtocol {
    private var _isOpen = false
    /// Guards against concurrent open() calls (audit fix: Task.detached reentrancy).
    private var _isOpening = false
    /// Monotonic epoch invalidating detached open work when close() wins the race.
    private var _openingGeneration = 0
    /// Bumped on every successful open. A caller that opened the file passes
    /// the lease back to `close(lease:)`, which then does nothing if somebody
    /// else has opened since — a stale task must not close a live reader.
    private var _openLease = 0

    var isOpen: Bool { _isOpen }

    var lease: Int { _openLease }

    func open(url: URL) async throws -> TXTFileMetadata {
        guard !_isOpen, !_isOpening else { throw TXTServiceError.alreadyOpen }
        _isOpening = true
        // A close() may run while this method is suspended in detached I/O.
        // Capture the opening epoch so a stale continuation cannot revive the
        // service after the reader has been dismissed or switched to a new file.
        let openingGeneration = _openingGeneration
        guard FileManager.default.fileExists(atPath: url.path) else {
            _isOpening = false
            throw TXTServiceError.fileNotFound(url.lastPathComponent)
        }

        // PERF: Move ALL heavy work (file I/O + decode + word count) off the
        // calling actor to prevent UI thread stall. This is the #1 performance
        // fix for TXT opening — Legado-inspired (they never block the UI thread
        // with file operations).
        let result: TXTFileMetadata
        do {
            result = try await Task.detached {
                // Use mappedIfSafe to avoid copying entire file into heap memory
                let data = try Data(contentsOf: url, options: .mappedIfSafe)

            // Bug #99 cause #2: single decode entry point shared with the
            // search-indexing path so display and search always agree on
            // offsets.
            let text: String
            let detectedEncoding: String
            if let (decoded, enc) = Self.decodeForDisplayAndSearch(data) {
                text = decoded
                detectedEncoding = enc
            } else {
                throw TXTServiceError.decodingFailed(
                    "Could not decode the file with any supported encoding"
                )
            }

            // Phase 2: Word count in same background context (no extra hop)
            let wordCount = Self.countWords(text)

            return TXTFileMetadata(
                text: text,
                fileByteCount: Int64(data.count),
                detectedEncoding: detectedEncoding,
                totalTextLengthUTF16: text.utf16.count,
                totalWordCount: wordCount
            )
            }.value
        } catch {
            _isOpening = false
            throw error
        }

        guard openingGeneration == _openingGeneration, _isOpening else {
            // `close()` won while detached decoding was in flight. Do not
            // resurrect a reader that has already been dismissed. Clearing the
            // flag here keeps this exit self-contained instead of relying on
            // whoever cancelled us having done it.
            _isOpening = false
            throw CancellationError()
        }
        _isOpen = true
        _isOpening = false
        _openLease &+= 1
        return result
    }

    func close(lease: Int) async {
        // Only the session that opened the file may close it. An older task
        // finishing late carries an older lease and leaves the new reader be.
        guard lease == _openLease else { return }
        _isOpen = false
        _isOpening = false
        _openingGeneration &+= 1
    }

    func close() async {
        // Invalidate any in-flight open. `Task.detached` work is not cancelled
        // by actor reentrancy, so without resetting this flag a close during
        // open could be followed by the stale continuation marking the service
        // open again after the reader has gone away.
        _isOpen = false
        _isOpening = false
        _openingGeneration &+= 1
    }

    // MARK: - Chapter-Based Open (WI-5)

    func openChapterBased(url: URL) async throws -> TXTChapterOpenResult {
        guard !_isOpen, !_isOpening else { throw TXTServiceError.alreadyOpen }
        _isOpening = true
        // A close() may run while this method is suspended in detached I/O.
        // Capture the opening epoch so a stale continuation cannot revive the
        // service after the reader has been dismissed or switched to a new file.
        let openingGeneration = _openingGeneration
        guard FileManager.default.fileExists(atPath: url.path) else {
            _isOpening = false
            throw TXTServiceError.fileNotFound(url.lastPathComponent)
        }

        let result: TXTChapterOpenResult
        do {
            result = try await Task.detached {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let fileByteCount = Int64(data.count)

                guard !data.isEmpty else {
                    let emptyIndex = TXTChapterIndex(
                        chapters: [], totalBytes: 0, detectedEncoding: "UTF-8"
                    )
                    let loader = TXTChapterContentLoader(fileData: data, encoding: .utf8)
                    return TXTChapterOpenResult(
                        chapterIndex: emptyIndex, contentLoader: loader,
                        fileByteCount: 0, detectedEncoding: "UTF-8"
                    )
                }

                // Bug #99 cause #2: align with `open(url:)` and the search
                // path by using the unified decode entry point. Pre-fix:
                // this branch picked encoding from sample-detection only
                // with NO fallback — display could fail to decode and throw,
                // while the search path's `decodeText` succeeded with a
                // different encoding, producing a string with offsets the
                // chapter loader couldn't reach.
                let cacheDir = Self.cacheDirectory(for: url)
                let fileModDate = Self.fileModificationDate(url: url) ?? Date()

                // Cache first, decode second. The index is validated by byte
                // count + mtime, so its recorded encoding is trustworthy and the
                // full decode below can be skipped entirely on a re-open — which
                // is what makes the second open instant instead of paying 2.4 MB
                // of GB18030 again.
                // Only the decoded text is needed to rebuild the index, and the
                // cache can be read without knowing the encoding — so a cache hit
                // here skips the sniff, the decode AND the file read cost twice.
                // One meta read: text and its recorded encoding together, so the
                // index rebuild never has to guess or re-sniff.
                let cachedHit = TXTTextCacheStore.loadWithEncoding(
                    cacheDir: cacheDir, fileByteCount: fileByteCount, fileModDate: fileModDate
                )
                let cachedText = cachedHit?.text

                if let cachedIndex = TXTChapterIndexStore.load(
                    cacheDir: cacheDir, fileByteCount: fileByteCount, fileModDate: fileModDate
                ), cachedIndex.totalTextLengthUTF16 > 0,
                   cachedIndex.chapters.first.map({ $0.startByte == 0 }) ?? false {
                    let cachedEncoding = cachedIndex.detectedEncoding
                    let encoding = Self.encodingFromName(cachedEncoding) ?? .utf8
                    // With the decoded text beside it, the loader never touches
                    // the bytes at all; without it, it decodes lazily on the
                    // first chapter and the open still returns immediately.
                    let loader: TXTChapterContentLoader
                    if let cachedText = TXTTextCacheStore.load(
                        cacheDir: cacheDir, fileByteCount: fileByteCount,
                        fileModDate: fileModDate, detectedEncoding: cachedEncoding
                    ) {
                        loader = TXTChapterContentLoader(
                            decodedText: cachedText, encoding: encoding
                        )
                        DiagLog.write("txt open: index+text cache hit")
                    } else {
                        // The cached chapter offsets are UTF-16 positions in
                        // the PARAGRAPH-NORMALIZED text (`normalizedParagraphs`).
                        // A loader that lazily decodes the raw bytes would slice
                        // at raw offsets instead, and every chapter after the
                        // first joined line starts in the wrong place.
                        let normalized = Self.decodeForDisplayAndSearch(data)?.0
                            ?? String(data: data, encoding: encoding) ?? ""
                        loader = TXTChapterContentLoader(
                            decodedText: normalized, encoding: encoding
                        )
                        DiagLog.write("txt open: index cache hit, text normalized")
                    }
                    return TXTChapterOpenResult(
                        chapterIndex: cachedIndex, contentLoader: loader,
                        fileByteCount: fileByteCount, detectedEncoding: cachedEncoding
                    )
                }

                // Text cache without an index (first run wrote it, index build
                // was interrupted): reuse the text, just rebuild the chapters.
                let decodedFullText: String
                let encodingName: String
                if let cachedHit {
                    decodedFullText = cachedHit.text
                    encodingName = cachedHit.encoding
                    DiagLog.write("txt open: text cache hit, index rebuilt from it")
                } else if let decoded = Self.decodeForDisplayAndSearch(data) {
                    decodedFullText = decoded.0
                    encodingName = decoded.1
                    DiagLog.write("txt open: cold decode \(fileByteCount) B")
                } else {
                    throw TXTServiceError.decodingFailed(
                        "Could not decode the file with any supported encoding"
                    )
                }
                let encoding = Self.encodingFromName(encodingName) ?? .utf8

                // GH #30 (Legado strategy): Decode full file → regex → chapters
                // with exact UTF-16 offsets. One system for TOC + content + position.
                // Bug #99 cause #2: reuse the already-decoded `decodedFullText`
                // from the unified decode call above — re-decoding via
                // `String(data:encoding:)` could pick different bytes when
                // the unified decode fell back through NSString heuristic
                // (which has subtle differences from raw String(data:encoding:)).
                let fullString = decodedFullText
                let fullText = fullString as NSString
                // GH #30 / bug #286: select the rule from the same decoded full
                // string the chapter index is built over (detectBestRule still
                // samples the first 512K UTF-16 for the *decision*, then extracts
                // over the full text). The TOC path (`buildTXTTOCEntries`) now
                // derives its entries from THIS same chapter index, so both share
                // one decode + one rule-selection. Pre-fix the TOC ran its own
                // decode + rule pass, so a non-UTF-8 decode (or sample misdetect)
                // could diverge from the reader's chapters, sending TOC taps to
                // the wrong chapter.
                let rule = TXTTocRuleEngine.detectBestRule(
                    text: fullString, rules: TXTTocRuleEngine.defaultRules
                )

                let index = Self.buildChapterIndexFromFullText(
                    fullText: fullText, totalBytes: Int64(data.count),
                    encodingName: encodingName, rule: rule
                )

                try? FileManager.default.createDirectory(
                    at: cacheDir, withIntermediateDirectories: true
                )
                try? TXTChapterIndexStore.save(
                    index, cacheDir: cacheDir,
                    fileByteCount: fileByteCount, fileModDate: fileModDate
                )
                // Keep the decoded text beside the index: the next open then
                // skips both the sniff and the decode.
                TXTTextCacheStore.save(
                    fullString, cacheDir: cacheDir,
                    fileByteCount: fileByteCount, fileModDate: fileModDate,
                    detectedEncoding: encodingName
                )

                let loader = TXTChapterContentLoader(
                    decodedText: fullString, encoding: encoding
                )
                return TXTChapterOpenResult(
                    chapterIndex: index, contentLoader: loader,
                    fileByteCount: fileByteCount, detectedEncoding: encodingName
                )
            }.value
        } catch {
            _isOpening = false
            throw error
        }

        guard openingGeneration == _openingGeneration, _isOpening else {
            // `close()` won while detached decoding was in flight. Do not
            // resurrect a reader that has already been dismissed. Clearing the
            // flag here keeps this exit self-contained instead of relying on
            // whoever cancelled us having done it.
            _isOpening = false
            throw CancellationError()
        }
        _isOpen = true
        _isOpening = false
        _openLease &+= 1
        return result
    }

    // MARK: - Full-Text Chapter Builder (GH #30, Legado strategy)

    /// Builds chapter index by running regex on the full decoded text.
    /// UTF-16 offsets are exact (from NSRegularExpression match positions).
    /// This is the same text the TOC uses, guaranteeing perfect alignment.
    ///
    /// Internal (not private) so `buildTXTTOCEntries` — and the TOC path that
    /// calls it — can share this single chapter-detection pass (bug #286).
    static func buildChapterIndexFromFullText(
        fullText: NSString,
        totalBytes: Int64,
        encodingName: String,
        rule: TXTTocRule?
    ) -> TXTChapterIndex {
        let totalUTF16 = fullText.length
        guard totalUTF16 > 0 else {
            return TXTChapterIndex(
                chapters: [], totalBytes: totalBytes,
                detectedEncoding: encodingName, totalTextLengthUTF16: 0
            )
        }

        var chapters: [TXTChapter] = []

        if let rule, let regex = try? NSRegularExpression(
            pattern: rule.rule, options: [.anchorsMatchLines]
        ) {
            let matches = TXTTocRuleEngine.chapterMatches(
                in: fullText as String,
                regex: regex
            )
            for match in matches {
                guard match.range.location != NSNotFound else { continue }
                let title = fullText.substring(with: match.range)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { continue }

                let utf16Start = match.range.location

                // Close previous chapter
                if !chapters.isEmpty {
                    let last = chapters.count - 1
                    chapters[last] = TXTChapter(
                        index: chapters[last].index,
                        title: chapters[last].title,
                        startByte: 0, endByte: totalBytes,
                        globalStartUTF16: chapters[last].globalStartUTF16,
                        textLengthUTF16: utf16Start - chapters[last].globalStartUTF16
                    )
                }

                chapters.append(TXTChapter(
                    index: chapters.count,
                    title: title,
                    startByte: 0, endByte: totalBytes,
                    globalStartUTF16: utf16Start,
                    textLengthUTF16: totalUTF16 - utf16Start
                ))
            }
        }

        // Add preamble if first chapter doesn't start at 0
        if let first = chapters.first, first.globalStartUTF16 > 0 {
            var updated = [TXTChapter(
                index: 0, title: "前言",
                startByte: 0, endByte: totalBytes,
                globalStartUTF16: 0,
                textLengthUTF16: first.globalStartUTF16
            )]
            for (i, ch) in chapters.enumerated() {
                updated.append(TXTChapter(
                    index: i + 1, title: ch.title,
                    startByte: 0, endByte: totalBytes,
                    globalStartUTF16: ch.globalStartUTF16,
                    textLengthUTF16: ch.textLengthUTF16
                ))
            }
            chapters = updated
        }

        // Close last chapter
        if !chapters.isEmpty {
            let last = chapters.count - 1
            chapters[last] = TXTChapter(
                index: chapters[last].index,
                title: chapters[last].title,
                startByte: 0, endByte: totalBytes,
                globalStartUTF16: chapters[last].globalStartUTF16,
                textLengthUTF16: totalUTF16 - chapters[last].globalStartUTF16
            )
        }

        // Need at least 2 chapters
        if chapters.count < 2 {
            chapters = buildSyntheticChaptersUTF16(
                fullText: fullText, totalBytes: totalBytes
            )
        }

        return TXTChapterIndex(
            chapters: chapters, totalBytes: totalBytes,
            detectedEncoding: encodingName, totalTextLengthUTF16: totalUTF16
        )
    }

    /// Synthetic chapters at ~50K UTF-16 boundaries (paragraph breaks).
    private static func buildSyntheticChaptersUTF16(
        fullText: NSString, totalBytes: Int64
    ) -> [TXTChapter] {
        let total = fullText.length
        // Up to 15000 characters: three equal chapters. Longer: 5000-character
        // slices. Fewer than three chapters is what the paged reader treats as
        // "no chapters" (`isChapterlessPagedFallback`) and falls back to
        // scrolling, so no real book may land there.
        let size = total > TXTChapterIndexBuilder.syntheticShortBookLimit
            ? TXTChapterIndexBuilder.syntheticChapterSize
            : max(total / TXTChapterIndexBuilder.syntheticMinimumChapters, 1)
        // Empty text has nothing to split; every other length goes through the
        // slicer so the three-chapter floor is applied in one place.
        guard total > 0 else {
            return [TXTChapter(
                index: 0, title: TXTChapterIndexBuilder.syntheticChapterTitle(0),
                startByte: 0, endByte: totalBytes,
                globalStartUTF16: 0, textLengthUTF16: 0
            )]
        }

        var chapters: [TXTChapter] = []
        var pos = 0
        while pos < total {
            let target = min(pos + size, total)
            if target >= total {
                chapters.append(TXTChapter(
                    index: chapters.count,
                    title: TXTChapterIndexBuilder.syntheticChapterTitle(chapters.count),
                    startByte: 0, endByte: totalBytes,
                    globalStartUTF16: pos, textLengthUTF16: total - pos
                ))
                break
            }

            // Prefer a blank-line paragraph boundary after the target, then a
            // regular newline on either side. NSRange offsets are UTF-16, so
            // every generated boundary is valid for Chinese and surrogate pairs.
            let forwardRange = NSRange(location: target, length: min(2_000, total - target))
            let backwardStart = max(pos + 1, target - 2_000)
            let backwardRange = NSRange(location: backwardStart, length: target - backwardStart)
            let paragraphForward = fullText.range(of: "\n\n", options: [], range: forwardRange)
            let paragraphBackward = fullText.range(of: "\n\n", options: .backwards, range: backwardRange)
            let lineForward = fullText.range(of: "\n", options: [], range: forwardRange)
            let lineBackward = fullText.range(of: "\n", options: .backwards, range: backwardRange)
            let split: Int
            if paragraphForward.location != NSNotFound { split = paragraphForward.location + 2 }
            else if paragraphBackward.location != NSNotFound { split = paragraphBackward.location + 2 }
            else if lineForward.location != NSNotFound { split = lineForward.location + 1 }
            else if lineBackward.location != NSNotFound { split = lineBackward.location + 1 }
            else { split = safeUTF16Boundary(in: fullText, near: target, floor: pos + 1) }

            chapters.append(TXTChapter(
                index: chapters.count,
                title: TXTChapterIndexBuilder.syntheticChapterTitle(chapters.count),
                startByte: 0, endByte: totalBytes,
                globalStartUTF16: pos, textLengthUTF16: split - pos
            ))
            pos = split
        }
        return Self.mergeShortTail(
            Self.fillToMinimumChapters(chapters, fullText: fullText, totalBytes: totalBytes)
        )
    }

    /// Folds a stub last chapter into the one before it: 15001 characters used
    /// to produce a four-chapter book whose final chapter was one character.
    private static func mergeShortTail(_ chapters: [TXTChapter]) -> [TXTChapter] {
        guard chapters.count >= 2, let last = chapters.last,
              last.textLengthUTF16 < TXTChapterIndexBuilder.syntheticChapterSize / 4
        else { return chapters }
        var result = chapters
        let previous = result[result.count - 2]
        result[result.count - 2] = TXTChapter(
            index: previous.index,
            title: previous.title,
            startByte: previous.startByte, endByte: previous.endByte,
            globalStartUTF16: previous.globalStartUTF16,
            textLengthUTF16: previous.textLengthUTF16 + last.textLengthUTF16
        )
        result.removeLast()
        return result
    }

    /// Paragraph splitting can stall (a file with no newlines at all), which
    /// leaves fewer chapters than the paged reader needs. Redistribute the
    /// text evenly over `syntheticMinimumChapters` so the page unit exists.
    private static func fillToMinimumChapters(
        _ chapters: [TXTChapter],
        fullText: NSString,
        totalBytes: Int64
    ) -> [TXTChapter] {
        let total = fullText.length
        guard chapters.count < TXTChapterIndexBuilder.syntheticMinimumChapters, total >= TXTChapterIndexBuilder.syntheticMinimumChapters else {
            return chapters
        }
        let step = total / TXTChapterIndexBuilder.syntheticMinimumChapters
        return (0..<TXTChapterIndexBuilder.syntheticMinimumChapters).map { index in
            let start = index * step
            let end = index == TXTChapterIndexBuilder.syntheticMinimumChapters - 1 ? total : (index + 1) * step
            return TXTChapter(
                index: index,
                title: TXTChapterIndexBuilder.syntheticChapterTitle(index),
                startByte: 0, endByte: totalBytes,
                globalStartUTF16: start, textLengthUTF16: end - start
            )
        }
    }

    /// Prevent a fallback split from landing between the two UTF-16 code units
    /// of an astral Unicode scalar (for example an emoji).
    private static func safeUTF16Boundary(in text: NSString, near target: Int, floor: Int) -> Int {
        var split = min(max(target, floor), text.length)
        if split > floor, split < text.length {
            let previous = text.character(at: split - 1)
            let next = text.character(at: split)
            if (0xD800...0xDBFF).contains(previous), (0xDC00...0xDFFF).contains(next) {
                split += 1
            }
        }
        return split
    }

    // MARK: - TOC Entries (Bug #286: single source of truth with the reader)

    /// Decodes TXT bytes for the TOC path using the SAME entry point the reader
    /// uses for display + search (`decodeForDisplayAndSearch`). Bug #286: the
    /// pre-fix TOC builder decoded via `detectEncodingFromSample` + raw
    /// `String(data:encoding:)` with a UTF-8-only fallback, so on a non-UTF-8
    /// (GBK/Big5/…) file the TOC string could differ from the reader's string,
    /// shifting every UTF-16 offset. Routing both through one decoder makes the
    /// asserted "TOC and chapters are perfectly aligned" invariant true.
    static func decodeTXTForTOC(_ data: Data) -> (String, String)? {
        decodeForDisplayAndSearch(data)
    }

    /// Builds TOC entries from the reader's full-text chapter index — the single
    /// source of truth (bug #286). Each emitted entry's `charOffsetUTF16` equals
    /// a chapter's `globalStartUTF16` in `buildChapterIndexFromFullText`, so a
    /// TOC tap resolved via `navigateToGlobalOffset` floor-snaps to exactly that
    /// chapter. The synthetic "前言" preamble (offset 0, inserted by the chapter
    /// builder when the first detected chapter doesn't start at 0) is NOT emitted
    /// as a tappable entry, preserving the prior TOC semantics (detected chapters
    /// only).
    ///
    /// Synthetic chapters are intentionally not exposed as source TOC entries.
    /// The reader header itself displays their stable `第 N 章` title; emitting
    /// them here would incorrectly claim that the TXT contained a real TOC.
    ///
    /// Returns `[]` when no rule matches (matching the pre-fix `TOCBuilder.forTXT`
    /// behavior — `detectBestRule` returns nil for fewer than 2 sample matches).
    static func buildTXTTOCEntries(
        data: Data,
        fingerprint: DocumentFingerprint
    ) -> [TOCEntry] {
        guard !data.isEmpty,
              let (fullString, encodingName) = decodeTXTForTOC(data),
              !fullString.isEmpty else { return [] }

        // Same rule-selection the reader runs in `openChapterBased`: detectBestRule
        // samples the first 512K UTF-16 to pick the rule, run over the same decoded
        // full string, so the TOC and the reader's chapter index choose identically.
        guard let rule = TXTTocRuleEngine.detectBestRule(
            text: fullString, rules: TXTTocRuleEngine.defaultRules
        ) else { return [] }

        let index = buildChapterIndexFromFullText(
            fullText: fullString as NSString,
            totalBytes: Int64(data.count),
            encodingName: encodingName,
            rule: rule
        )

        var entries: [TOCEntry] = []
        for chapter in index.chapters {
            // Skip the synthetic preamble: a chapter starting at offset 0 with
            // the builder-assigned "前言" title is not a detected chapter and
            // was never tappable in the pre-fix TOC.
            if chapter.globalStartUTF16 == 0 && chapter.title == "前言" { continue }
            guard chapter.globalStartUTF16 >= 0 else { continue }

            let locator = LocatorFactory.txtPosition(
                fingerprint: fingerprint,
                charOffsetUTF16: chapter.globalStartUTF16,
                sourceText: fullString
            )
            guard let locator else { continue }

            entries.append(TOCEntry(
                title: chapter.title,
                level: 0,
                locator: locator,
                sequenceIndex: entries.count
            ))
        }
        return entries
    }

    // MARK: - File Helpers

    /// Returns a cache directory for chapter index persistence.
    /// Uses a stable key derived from filename + file size (audit fix: hashValue is randomized per process).
    /// Drops the chapter index for one book. The cache key is the file name
    /// and size, so this has to run while the book file still exists.
    /// Stable cache key for one book file: "<filename>-<bytes>", percent-encoded.
    /// Nil when the file is unreadable (already deleted) — callers that need it
    /// must capture it BEFORE removing the file.
    static func cacheKeyFor(url: URL) -> String? {
        guard let size = try? FileManager.default
            .attributesOfItem(atPath: url.path)[.size] as? Int64
        else { return nil }
        return "\(url.lastPathComponent)-\(size)"
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    }

    /// Deletes both homes of one book's cache by stable key. Used by the delete
    /// path, which captures the key while the file still exists.
    static func removeCache(stableKey: String) {
        let fm = FileManager.default
        let bases = [
            fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
            fm.urls(for: .cachesDirectory, in: .userDomainMask).first
        ].compactMap { $0 }
        for base in bases {
            try? fm.removeItem(at: base.appendingPathComponent("chapter-index/\(stableKey)"))
        }
    }


    /// Cache location for one book. Exposed so the progressive open can read and
    /// write the caches without going through the service's open state.
    static func cacheDirectoryFor(url: URL) -> URL { cacheDirectory(for: url) }

    static func fileModificationDateFor(url: URL) -> Date? { fileModificationDate(url: url) }

    /// Decoded text for a book: disk cache first, decode second, cache written
    /// on a miss.
    ///
    /// A pure function of the file on disk — no service state, no UI state — so
    /// it is safe to call from any thread and both open paths share one copy of
    /// this logic instead of each carrying its own.
    struct PreparedText: Sendable {
        let text: String
        let encoding: String
        let byteCount: Int64
        let wordCount: Int
    }

    /// Decodes only a byte window around a saved byte position. The caller uses
    /// this solely for the first render while `prepareText(at:)` continues in
    /// the background; it intentionally neither reads nor writes the full-text
    /// disk cache.
    ///
    /// The window is expanded to newline boundaries so the first visible line
    /// is not a fragment. `documentStartUTF16` records the source-text offset
    /// of the returned window, allowing the scroll renderer to retain the
    /// document-global coordinate contract before the full decode lands.
    struct PreparedTextWindow: Sendable {
        let text: String
        let encoding: String
        let byteCount: Int64
        let documentStartUTF16: Int
    }

    nonisolated static func prepareTextWindow(
        at url: URL, aroundByteOffset: Int64, radius: Int = 256 * 1024
    ) throws -> PreparedTextWindow? {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard !data.isEmpty else {
            return PreparedTextWindow(
                text: "", encoding: "UTF-8", byteCount: 0, documentStartUTF16: 0
            )
        }

        // Detect from the first sample, but decode the full prefix only after
        // the window bounds are known. `Data.prefix` produces a subsequence on
        // some SDKs, so copy it explicitly for the shared decoder signature.
        let sample = Data(data.prefix(min(data.count, encodingSampleSize)))
        let detected = decodeForDisplayAndSearch(sample)
        guard let (_, encoding) = detected else { return nil }
        // `decodeForDisplayAndSearch` may report the canonical lower-case
        // gb18030 name while `encodingFromName` retains the older GBK spelling.
        let stringEncoding = encodingFromName(encoding)
            ?? (encoding == "gb18030" ? gbkEncoding : nil)
        guard let stringEncoding else { return nil }

        let target = min(max(aroundByteOffset, 0), Int64(data.count))
        var lower = max(0, Int(target) - radius)
        var upper = min(data.count, Int(target) + radius)
        if lower > 0 {
            while lower > 0, data[lower - 1] != 0x0A, data[lower - 1] != 0x0D {
                lower -= 1
            }
        }
        if upper < data.count {
            while upper < data.count, data[upper] != 0x0A, data[upper] != 0x0D {
                upper += 1
            }
        }
        // UTF-16 files have no 0x0A byte at a character boundary: the scan
        // above stops on the low byte of any BMP character, which lands the
        // window in the middle of a code unit and decodes to nil. Byte
        // encoding is the only case where a text file can carry a single-byte
        // newline, so the boundary search is skipped for UTF-16 and the bounds
        // are aligned to the code-unit size instead.
        if stringEncoding == .utf16 {
            // 2-byte units: round each bound up to the next boundary.
            if lower % 2 != 0 { lower = min(lower + 1, data.count) }
            if upper % 2 != 0, upper < data.count { upper = min(upper + 1, data.count) }
        }

        let prefix = Data(data.prefix(lower))
        let window = Data(data[lower..<upper])
        guard let prefixText = String(data: prefix, encoding: stringEncoding),
              let windowText = String(data: window, encoding: stringEncoding) else { return nil }
        // Same paragraph join as the full decode: a window that starts or
        // ends mid-sentence must merge its boundary lines exactly the way the
        // whole-file decode would, or the offsets here drift from the index.
        let joinedPrefix = normalizedParagraphs(prefixText)
        // The prefix ends with the line break that preceded the window, so
        // the paragraph to carry is the line before it: drop that trailing
        // newline and take the last line.
        var prefixBody = joinedPrefix
        if prefixBody.hasSuffix("\n") { prefixBody.removeLast() }
        let carry = prefixBody.components(separatedBy: "\n").last ?? ""
        let (joinedWindow, merged) = normalizedParagraphsWithState(
            windowText, previousParagraph: carry
        )
        // Joined onto the prefix's unfinished paragraph, the newline between
        // them is gone in whole-file normalization: the window then starts
        // one UTF-16 unit earlier than the prefix's length says.
        let start = joinedPrefix.utf16.count - (merged ? 1 : 0)
        return PreparedTextWindow(
            text: joinedWindow,
            encoding: encoding,
            byteCount: Int64(data.count),
            documentStartUTF16: max(start, 0)
        )
    }

    nonisolated static func prepareText(at url: URL) throws -> PreparedText? {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        // An empty file is a valid book with no text, not a failure: the
        // chapter-based path has always opened it to an empty reader, and the
        // progressive path used to report "无法打开文件。" for the same file.
        guard !data.isEmpty else {
            return PreparedText(text: "", encoding: "UTF-8", byteCount: 0, wordCount: 0)
        }

        let bytes = Int64(data.count)
        let cacheDir = cacheDirectory(for: url)
        let modDate = fileModificationDate(url: url) ?? Date()

        if let hit = TXTTextCacheStore.loadWithEncoding(
            cacheDir: cacheDir, fileByteCount: bytes, fileModDate: modDate
        ) {
            DiagLog.write("prepareText: cache hit")
            return PreparedText(
                text: hit.text, encoding: hit.encoding,
                byteCount: bytes, wordCount: countWords(hit.text)
            )
        }

        guard let (text, encoding) = decodeForDisplayAndSearch(data) else { return nil }
        TXTTextCacheStore.save(
            text, cacheDir: cacheDir, fileByteCount: bytes,
            fileModDate: modDate, detectedEncoding: encoding
        )
        DiagLog.write("prepareText: cold decode \(bytes) B")
        return PreparedText(
            text: text, encoding: encoding,
            byteCount: bytes, wordCount: countWords(text)
        )
    }

    private static func cacheDirectory(for url: URL) -> URL {
        // Application Support, not Caches: the system may purge `Library/Caches`
        // at any time, and losing the index (and the decoded text beside it) is
        // what made every re-open pay the full cost again.
        let cacheBase = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        let stableKey = "\(url.lastPathComponent)-\(size)"
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "unknown"
        let dir = cacheBase.appendingPathComponent("chapter-index/\(stableKey)")
        migrateFromCachesIfNeeded(dir, stableKey: stableKey)
        return dir
    }

    /// One-time move of a book's cache from the old `Library/Caches` home.
    ///
    /// `Caches` is system-purgeable, which is why the cache lives in Application
    /// Support now. Readers who already had an index there would otherwise pay a
    /// full rebuild on their next open — once per book, silently.
    private static func migrateFromCachesIfNeeded(_ dir: URL, stableKey: String) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: dir.path) else { return }
        guard let cachesBase = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let legacy = cachesBase.appendingPathComponent("chapter-index/\(stableKey)")
        guard fm.fileExists(atPath: legacy.path) else { return }

        try? fm.createDirectory(
            at: dir.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        do {
            try fm.moveItem(at: legacy, to: dir)
        } catch {
            // Keep the old location usable rather than losing the work.
            try? fm.copyItem(at: legacy, to: dir)
        }
    }

    /// Returns the modification date of a file.
    private static func fileModificationDate(url: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    // MARK: - Encoding Detection

    /// Bug #99 cause #2: single source of truth for "load and decode TXT bytes
    /// to a String + encoding name". Use this from BOTH display paths
    /// (`open`, `openChapterBased`) AND the search-indexing path
    /// (`TXTTextExtractor.decodeFile`) so the two surfaces always agree on
    /// the decoded bytes. Pre-fix: display used sample-detection-then-decode
    /// while search jumped straight to `decodeText`; for non-UTF-8 files
    /// where the sample detector and NSString heuristic could disagree, the
    /// two paths produced different decoded strings → different UTF-16
    /// offsets → search hits landed on the wrong characters.
    ///
    /// Strategy: prefer sample-detection (fast, accurate for CJK), fall back
    /// to `decodeText` only when the sample-suggested encoding fails to decode
    /// (e.g. ambiguous bytes near the sample boundary).
    /// Rebuilds natural paragraphs from "one sentence per line" TXT sources.
    ///
    /// 知轩藏书-style files (and many web-novel dumps) end EVERY sentence with
    /// a newline and indent each line with two full-width spaces. Rendered
    /// literally every sentence becomes its own paragraph — the reported
    /// "一句话分了一段". The reference reader keeps a per-line
    /// `continuesParagraph` decision and joins the pieces back: a line that
    /// ends inside an opened quotation, or that does not end in closing
    /// punctuation, belongs to the paragraph before it.
    ///
    /// The chapter index, the search index and the display all decode through
    /// `decodeForDisplayAndSearch`, so normalizing here keeps every UTF-16
    /// offset consistent between them (the join happens before any offset is
    /// recorded). Heading lines are never merged: a new chapter losslessly
    /// adds zero to the chapter it follows, while a joined heading would
    /// swallow the chapter title into the prose and break TOC detection.
    static func normalizedParagraphs(
        _ text: String, previousParagraph: String? = nil
    ) -> String {
        normalizedParagraphsWithState(text, previousParagraph: previousParagraph).text
    }

    /// Same normalization, plus whether the first line was joined onto
    /// `previousParagraph`. `prepareTextWindow` needs that answer directly:
    /// the joined text looks the same as the unjoined one (the inherited
    /// paragraph is not repeated in the output), so it cannot be inferred
    /// from the text.
    static func normalizedParagraphsWithState(
        _ text: String, previousParagraph: String? = nil
    ) -> (text: String, firstLineMerged: Bool) {
        guard text.contains("\n") else {
            return (text, false)
        }

        // One regex decides chapter headings, the same rule the TOC uses.
        var headingRegex: NSRegularExpression?
        if let rule = TXTTocRuleEngine.detectBestRule(
            text: text, rules: TXTTocRuleEngine.defaultRules
        ) {
            headingRegex = try? NSRegularExpression(
                pattern: rule.rule, options: [.anchorsMatchLines]
            )
        }

        // Fallback shape when no TOC rule wins the sample vote: a line that
        // opens like a chapter heading must never be joined with the prose
        // after it, or the heading's own anchors stop matching and the TOC
        // loses the chapter.
        let headingShape = try? NSRegularExpression(
            pattern: #"^\s*(?:第\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*[章回节卷部集]|[卷部集]\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+|Chapter\s+[0-9IVXLCDM]+|序章|楔子|序言|引子|前言|后记|後記|尾声|尾聲|终章|終章|大结局|番外|【\s*(?:第\s*)?[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*[章回节卷部集])"#,
            options: [.caseInsensitive]
        )

        func isHeading(_ line: String) -> Bool {
            let range = NSRange(line.startIndex..., in: line)
            if let headingRegex, headingRegex.firstMatch(in: line, range: range) != nil {
                return true
            }
            return headingShape?.firstMatch(in: line, range: range) != nil
        }

        // The reference app's own "finished sentence" class, byte for byte
        // from its print-boundary join regex:
        //   [。，.！？!?；;：:、」』”’）)〕】》〉…—]$
        // A line ending in any of these is a finished sentence; anything
        // else (，、：； included) ran on into the next line.
        let terminal: Set<Character> = [
            "。", "，", ".", "！", "？", "!", "?", "；", ";", "：", ":",
            "、", "」", "』", "”", "’", "）", ")", "〕", "】", "》", "〉",
            "…", "—"
        ]

        func quoteBalance(_ s: String) -> Int {
            var open = 0
            for ch in s {
                switch ch {
                case "“", "「", "『": open += 1
                case "”", "」", "』": open -= 1
                default: break
                }
            }
            return open
        }

        func continuesParagraph(_ previous: String, _ next: String) -> Bool {
            let head = previous.trimmingCharacters(in: .whitespacesAndNewlines)
            if head.isEmpty { return false }
            // Still inside an opened quotation: the next line is its body.
            if quoteBalance(head) > 0 { return true }
            // No closing punctuation: the sentence (and paragraph) ran on.
            if let last = head.last, !terminal.contains(last) { return true }
            return false
        }

        var out: [String] = []
        var paragraph: String?
        var firstLineMerged = false
        // A window that starts in the middle of a paragraph is handed the
        // paragraph before it so its first line still joins the way the
        // whole-file decode joins it; the inherited text itself is not
        // repeated in the output.
        var inherited = previousParagraph

        func flush() {
            if let paragraph { out.append(paragraph) }
            paragraph = nil
        }

        for rawLine in text.components(separatedBy: "\n") {
            // CRLF: the "\r" belongs to the line break, not the text. Left
            // inside a joined paragraph it would still break the line there,
            // so the merge would show nothing on screen.
            let baseLine = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
            let line = baseLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty {
                flush()
                // The window's inherited paragraph (if any) can only join
                // the very first prose line; an empty line or a heading
                // ends that opportunity for good.
                inherited = nil
                out.append("")
                continue
            }
            if isHeading(line) {
                flush()
                inherited = nil
                out.append(baseLine)
                continue
            }
            if let current = paragraph, continuesParagraph(current, line) {
                // Strip the continuation line's own indent: the joined
                // paragraph has one indent, at its start.
                paragraph = current + line
                inherited = nil
            } else if paragraph == nil, let carry = inherited,
                      continuesParagraph(carry, line) {
                // The window's very first line is the tail of the previous
                // paragraph: keep it flush (no indent), like a continuation.
                paragraph = line
                inherited = nil
                firstLineMerged = true
            } else {
                flush()
                paragraph = baseLine
            }
        }
        flush()
        return (out.joined(separator: "\n"), firstLineMerged)
    }

    static func decodeForDisplayAndSearch(_ data: Data) -> (String, String)? {
        guard let decoded = rawDecodeForDisplayAndSearch(data) else { return nil }
        return (normalizedParagraphs(decoded.0), decoded.1)
    }

    static func rawDecodeForDisplayAndSearch(_ data: Data) -> (String, String)? {
        if data.isEmpty { return ("", "UTF-8") }

        // Strict passes first. CP1252/Latin-1 accept every byte sequence, so a
        // heuristic that reaches them turns a GBK novel into mojibake; a real
        // GB18030 decode of Chinese text will beat that whenever it applies.
        if let utf8 = String(data: data, encoding: .utf8) {
            return (utf8, "UTF-8")
        }
        if let gb = String(data: data, encoding: gbkEncoding),
           EncodingDetector.looksLikeChineseText(gb) {
            return (gb, "gb18030")
        }
        if let big5 = String(data: data, encoding: big5Encoding),
           EncodingDetector.looksLikeChineseText(big5) {
            return (big5, "big5")
        }

        return decodeWithHint(data, hintName: detectEncodingFromSample(data))
    }

    /// Inner helper exposed for testing the sample-hint vs fallback branch
    /// independently. Production callers go through `decodeForDisplayAndSearch`.
    static func decodeWithHint(_ data: Data, hintName: String) -> (String, String)? {
        if let hintEnc = encodingFromName(hintName),
           let decoded = String(data: data, encoding: hintEnc) {
            return (decoded, hintName)
        }
        return decodeText(data)
    }

    /// Detects encoding and decodes text data.
    ///
    /// Strategy:
    /// 1. UTF-8 (most common, BOM-aware via Foundation).
    /// 2. NSString heuristic detection (handles GBK, Big5, Shift_JIS, etc.).
    /// 3. Manual fallback list with CJK encodings before catch-all single-byte encodings.
    /// 4. ISO-8859-1 last — it accepts any byte sequence and acts as a catch-all.
    ///
    /// Note: production callers should prefer `decodeForDisplayAndSearch(_:)`
    /// (bug #99 cause #2) so display and search agree on offsets. Direct
    /// callers of `decodeText` skip the sample-hint path and risk diverging
    /// from `open`/`openChapterBased`.
    static func decodeText(_ data: Data) -> (String, String)? {
        // Empty data is valid UTF-8
        if data.isEmpty {
            return ("", "UTF-8")
        }

        // 1. Try UTF-8 first (fast path, handles BOM)
        if let text = String(data: data, encoding: .utf8) {
            return (text, "UTF-8")
        }

        // 2. Try UTF-16 only if BOM is present (avoid false positives on arbitrary data)
        if data.count >= 2 {
            let bom = (UInt16(data[0]) << 8) | UInt16(data[1])
            if bom == 0xFEFF || bom == 0xFFFE {
                if let text = String(data: data, encoding: .utf16) {
                    return (text, "UTF-16")
                }
            }
        }

        // 3. Use NSString heuristic detection
        if let (text, name) = detectWithNSString(data) {
            return (text, name)
        }

        // 4. Manual fallback: CJK encodings first, then catch-all single-byte last
        let fallbacks: [(String.Encoding, String)] = [
            (gbkEncoding, "GBK"),
            (big5Encoding, "Big5"),
            (.japaneseEUC, "EUC-JP"),
            (.shiftJIS, "Shift_JIS"),
            (eucKREncoding, "EUC-KR"),
            (.windowsCP1252, "Windows-1252"),
            (.isoLatin1, "ISO-8859-1"),  // catch-all — must be last
        ]
        for (encoding, name) in fallbacks {
            if let text = String(data: data, encoding: encoding) {
                return (text, name)
            }
        }

        return nil
    }

    // MARK: - Sample-Based Encoding Detection (WI-F05)

    /// Sample size for encoding detection. 8KB is sufficient for BOM detection
    /// and NSString heuristic analysis -- encoding patterns appear in first few KB.
    static let encodingSampleSize = 8192

    /// Detects encoding by analyzing only the first 8KB of data.
    /// Returns the detected encoding name (e.g., "UTF-8", "GBK").
    /// For files smaller than 8KB, analyzes the entire data.
    /// Avoids splitting multi-byte sequences at the sample boundary.
    static func detectEncodingFromSample(_ data: Data) -> String {
        if data.isEmpty { return "UTF-8" }

        let sample: Data
        if data.count <= encodingSampleSize {
            sample = data
        } else {
            // Walk backwards from the cut point to avoid splitting a multi-byte
            // UTF-8 or CJK sequence. Continuation bytes are 10xxxxxx (0x80-0xBF).
            var end = encodingSampleSize
            while end > 0 && data[end - 1] & 0xC0 == 0x80 {
                end -= 1
            }
            // If the byte at end-1 is a multi-byte lead but has no room for
            // all continuation bytes, step back one more.
            if end > 0 {
                let lead = data[end - 1]
                let needed: Int
                if lead & 0xE0 == 0xC0 { needed = 2 }
                else if lead & 0xF0 == 0xE0 { needed = 3 }
                else if lead & 0xF8 == 0xF0 { needed = 4 }
                else { needed = 1 }
                if end - 1 + needed > encodingSampleSize { end -= 1 }
            }
            // CJK 2-byte encodings (GBK, Big5, Shift_JIS): their lead bytes
            // (0x81-0xFE) overlap with UTF-8 continuation (0x80-0xBF) and
            // multi-byte lead (0xC0-0xF7) ranges, so the UTF-8 walkback above
            // already handles boundary splits for these encodings. A lone
            // trailing byte (< 0x80) at the boundary may leave a CJK lead
            // inside the sample, but encoding detectors (NSString heuristic,
            // manual fallback) tolerate an incomplete final character in an
            // 8KB sample — 8191 valid bytes is sufficient for detection.
            sample = data.prefix(max(1, end))
        }

        guard let (_, encodingName) = decodeText(sample) else {
            return "UTF-8" // Fallback
        }
        return encodingName
    }

    // MARK: - NSString Heuristic Detection

    /// Uses NSString's built-in encoding detection heuristics.
    /// This handles GBK, Big5, Shift_JIS, EUC-KR, and many others.
    private static func detectWithNSString(_ data: Data) -> (String, String)? {
        var usedLossyConversion: ObjCBool = false
        let detectedRaw = NSString.stringEncoding(
            for: data,
            encodingOptions: [
                .suggestedEncodingsKey: [
                    String.Encoding.utf8.rawValue,
                    gbkEncoding.rawValue,
                    big5Encoding.rawValue,
                    String.Encoding.japaneseEUC.rawValue,
                    String.Encoding.shiftJIS.rawValue,
                    eucKREncoding.rawValue,
                    String.Encoding.windowsCP1252.rawValue,
                    String.Encoding.isoLatin1.rawValue,
                ],
                .allowLossyKey: false,
            ],
            convertedString: nil,
            usedLossyConversion: &usedLossyConversion
        )
        let detected = String.Encoding(rawValue: detectedRaw)

        // Skip if lossy or if it fell through to a catch-all
        guard !usedLossyConversion.boolValue, detectedRaw != 0 else { return nil }

        if let text = String(data: data, encoding: detected) {
            let name = encodingName(detected)
            return (text, name)
        }
        return nil
    }

    // MARK: - Encoding Constants

    /// GBK / GB18030 encoding (covers GB2312 as a subset).
    private static let gbkEncoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
    )

    /// Big5 encoding (Traditional Chinese).
    private static let big5Encoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.big5.rawValue)
        )
    )

    /// EUC-KR encoding (Korean).
    private static let eucKREncoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.EUC_KR.rawValue)
        )
    )

    /// Counts words without allocating split substrings. O(n) single pass.
    static func countWords(_ text: String) -> Int {
        var count = 0
        var inWord = false
        for char in text {
            if char.isWhitespace || char.isNewline {
                inWord = false
            } else if !inWord {
                count += 1
                inWord = true
            }
        }
        return count
    }

    /// Maps a human-readable encoding name back to a String.Encoding.
    /// Reverse of `encodingName(_:)`. Returns nil for unknown names.
    static func encodingFromName(_ name: String) -> String.Encoding? {
        switch name {
        case "UTF-8": return .utf8
        case "UTF-16": return .utf16
        case "ISO-8859-1": return .isoLatin1
        case "Windows-1252": return .windowsCP1252
        case "EUC-JP": return .japaneseEUC
        case "Shift_JIS": return .shiftJIS
        case "GBK": return gbkEncoding
        // The detector reports the newer spelling, the enum carries the old
        // one. Without this arm a cached index opened with the wrong encoding
        // and every GB18030 book came up as mojibake on the second visit.
        case "gb18030", "GB18030": return gbkEncoding
        case "Big5": return big5Encoding
        case "EUC-KR": return eucKREncoding
        default: return nil
        }
    }

    /// Maps a String.Encoding to a human-readable name.
    private static func encodingName(_ encoding: String.Encoding) -> String {
        switch encoding {
        case .utf8: return "UTF-8"
        case .utf16: return "UTF-16"
        case .isoLatin1: return "ISO-8859-1"
        case .windowsCP1252: return "Windows-1252"
        case .japaneseEUC: return "EUC-JP"
        case .shiftJIS: return "Shift_JIS"
        case gbkEncoding: return "GBK"
        case big5Encoding: return "Big5"
        case eucKREncoding: return "EUC-KR"
        default:
            let cfEnc = CFStringConvertNSStringEncodingToEncoding(encoding.rawValue)
            if cfEnc != kCFStringEncodingInvalidId,
               let cfName = CFStringConvertEncodingToIANACharSetName(cfEnc) {
                return cfName as String
            }
            return L10n.text("filesizeformatter.swift.unknown")
        }
    }
}
