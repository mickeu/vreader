//
// Purpose: On-disk cache of a TXT book's DECODED text, so the second and later
// opens skip GB18030/Big5/UTF-16 sniffing and decoding entirely.
//
// Why this exists: the chapter index was already cached, but every open still
// ran the full decode before consulting it — 2.4 MB of GB18030 costs ~250–450 ms
// per open, on top of the index rebuild. Decoding is the expensive half and it
// was never cached.
//
// Key decisions:
// - Stored in Application Support, not Caches: `Library/Caches` is purgeable by
//   the system and its absence is what made a re-open feel like a first open.
// - Marked excluded-from-backup: it is derived data, reconstructible from the
//   book, and must not inflate iCloud backups.
// - Validated by byte count + modification date + detected encoding, the same
//   triple the chapter index uses; any mismatch is a miss, never a stale hit.
// - Text is written UTF-8 regardless of the source encoding, so it round-trips
//   through `String(contentsOf:encoding:.utf8)` without a second sniff.
//
// @coordinates-with: TXTService.swift, TXTChapterIndexStore.swift,
//                    TXTChapterContentLoader.swift
//

import Foundation

/// Persists/loads a book's decoded text, keyed by file identity.
enum TXTTextCacheStore {

    /// Serialises the text + meta pair. Each file is written atomically, but the
    /// PAIR is not: two opens racing could leave one run's text beside another's
    /// meta, and a matching UTF-16 length would make that poison read as a hit.
    private static let writeQueue = DispatchQueue(label: "app.vreader.txt-text-cache")

    private static let textFileName = "decoded.txt"
    private static let metaFileName = "decoded.meta.json"

    struct Meta: Codable {
        let fileByteCount: Int64
        let fileModTime: TimeInterval
        let detectedEncoding: String
        let textLengthUTF16: Int
        /// Bumped whenever `TXTService.normalizedParagraphs` changes its
        /// join rule. The cached text IS the normalized text, so a rule
        /// change would never reach a book that was already opened once.
        let normalizationVersion: Int?
    }

    /// 2 = the reference reader's terminal-punctuation set (，；：、”’…—
    /// finish a sentence too).
    static let currentNormalizationVersion = 2

    /// Loads the cached text when the book is byte-identical. Passing nil for
    /// `detectedEncoding` accepts whatever encoding was recorded, which lets the
    /// very first cache read happen BEFORE any sniff — the whole point of the
    /// cache is to skip that work.
    static func load(
        cacheDir: URL,
        fileByteCount: Int64,
        fileModDate: Date,
        detectedEncoding: String? = nil
    ) -> String? {
        let metaURL = cacheDir.appendingPathComponent(metaFileName)
        let textURL = cacheDir.appendingPathComponent(textFileName)

        guard let hit = loadWithEncoding(
            cacheDir: cacheDir, fileByteCount: fileByteCount,
            fileModDate: fileModDate, detectedEncoding: detectedEncoding
        ) else { return nil }
        return hit.text
    }

    /// Text and its recorded encoding from ONE meta read.
    ///
    /// Reading them separately meant a caller that also needed the encoding did
    /// two reads of the same file and could observe two different generations;
    /// it also let "text hit, encoding missing" silently fall through to a full
    /// re-decode.
    static func loadWithEncoding(
        cacheDir: URL,
        fileByteCount: Int64,
        fileModDate: Date,
        detectedEncoding: String? = nil
    ) -> (text: String, encoding: String)? {
        let metaURL = cacheDir.appendingPathComponent(metaFileName)
        let textURL = cacheDir.appendingPathComponent(textFileName)

        guard let metaData = try? Data(contentsOf: metaURL),
              let meta = try? JSONDecoder().decode(Meta.self, from: metaData),
              meta.fileByteCount == fileByteCount,
              meta.fileModTime == fileModDate.timeIntervalSince1970,
              meta.normalizationVersion == Self.currentNormalizationVersion,
              detectedEncoding == nil || meta.detectedEncoding == detectedEncoding
        else { return nil }

        guard let text = try? String(contentsOf: textURL, encoding: .utf8),
              text.utf16.count == meta.textLengthUTF16
        else { return nil }

        return (text, meta.detectedEncoding)
    }

    /// Writes the decoded text. Best-effort: a failed write costs time later,
    /// never correctness, so it does not throw.
    static func save(
        _ text: String,
        cacheDir: URL,
        fileByteCount: Int64,
        fileModDate: Date,
        detectedEncoding: String
    ) {
        writeQueue.sync {
            write(text, cacheDir: cacheDir, fileByteCount: fileByteCount,
                  fileModDate: fileModDate, detectedEncoding: detectedEncoding)
        }
    }

    private static func write(
        _ text: String,
        cacheDir: URL,
        fileByteCount: Int64,
        fileModDate: Date,
        detectedEncoding: String
    ) {
        let fm = FileManager.default
        try? fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        excludeFromBackup(cacheDir)

        let textURL = cacheDir.appendingPathComponent(textFileName)
        guard let data = text.data(using: .utf8) else { return }
        try? data.write(to: textURL, options: .atomic)

        let meta = Meta(
            fileByteCount: fileByteCount,
            fileModTime: fileModDate.timeIntervalSince1970,
            detectedEncoding: detectedEncoding,
            textLengthUTF16: text.utf16.count,
            normalizationVersion: Self.currentNormalizationVersion
        )
        if let metaData = try? JSONEncoder().encode(meta) {
            try? metaData.write(
                to: cacheDir.appendingPathComponent(metaFileName),
                options: .atomic
            )
        }
    }

    /// Derived data must not be backed up to iCloud.
    private static func excludeFromBackup(_ url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
    }
}
