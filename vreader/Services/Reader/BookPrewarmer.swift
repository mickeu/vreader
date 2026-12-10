// Purpose: Warms `BookOpenCache` in the background so opening a book the user
// has read before shows content immediately instead of parsing the file on
// the tap.
//
// Key decisions:
// - Runs while the library is on screen, at background priority, one book at a
//   time: the point is to have the next book ready, not to compete with the
//   reader the user is about to open.
// - Builds the same view model the reader would build (`ReaderModelFactory`)
//   and runs the same open path, then hands the result to `BookOpenCache`. The
//   cache entry is therefore identical to what a tap would have produced.
// - Skips books already cached, so a book's in-memory position and pagination
//   are never replaced by a freshly parsed copy.
// - A book deleted while warming is dropped by the same `removeForced` path the
//   library uses, so a warmed entry can never outlive its file.
//
// @coordinates-with BookOpenCache.swift, ReaderModelFactory.swift,
//   LibraryViewModel.swift

#if canImport(UIKit)
import Foundation
import SwiftData

/// Fills `BookOpenCache` ahead of the user's next tap.
@MainActor
enum BookPrewarmer {
    /// Books warmed per library appearance. Kept small: warming everything
    /// would spend the whole session on books the user may never open.
    private static let prefetchLimit = 3

    /// Warms the most recently read books that are not cached yet.
    /// - Parameters:
    ///   - books: library items, newest first.
    ///   - modelContainer: the app's SwiftData container, for position lookups.
    static func warmRecentlyRead(_ books: [LibraryBookItem], modelContainer: ModelContainer) {
        let candidates = books
            .filter { $0.fileState == .local && !$0.isFileMissing }
            .prefix(prefetchLimit)

        for book in candidates {
            let key = book.fingerprintKey
            guard !BookOpenCache.shared.contains(key),
                  !BookOpenCache.shared.isLoading(key) else { continue }
            guard let fingerprint = makeFingerprint(for: book) else { continue }
            Task(priority: .background) {
                await warm(book: book, fingerprint: fingerprint, modelContainer: modelContainer)
            }
        }
    }

    /// Rebuilds the document fingerprint from the library row. The library
    /// stores the canonical key as `format:sha256:byteCount`.
    private static func makeFingerprint(for book: LibraryBookItem) -> DocumentFingerprint? {
        let parts = book.fingerprintKey.split(separator: ":", maxSplits: 2)
        guard parts.count == 3,
              let format = BookFormat(rawValue: String(parts[0])),
              let byteCount = Int64(parts[2]) else { return nil }
        return DocumentFingerprint(
            contentSHA256: String(parts[1]),
            fileByteCount: byteCount,
            format: format
        )
    }

    /// Loads one book into the cache using the reader's own open path.
    private static func warm(
        book: LibraryBookItem,
        fingerprint: DocumentFingerprint,
        modelContainer: ModelContainer
    ) async {
        let url = fileURL(for: book)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let key = book.fingerprintKey

        _ = await BookOpenCache.shared.loadIfNeeded(key, allowsBackgroundWork: true) { [self] in
            await load(book: book, fingerprint: fingerprint, url: url, key: key, modelContainer: modelContainer)
        }
    }

    /// Performs the format-specific load. Runs inside the cache's single-flight
    /// gate, so an open that arrives while this runs shares the same result.
    private static func load(
        book: LibraryBookItem,
        fingerprint: DocumentFingerprint,
        url: URL,
        key: String,
        modelContainer: ModelContainer
    ) async -> AnyObject? {
        switch fingerprint.format {
        case .txt:
            let model = ReaderModelFactory.makeTXT(
                fingerprint: fingerprint, modelContainer: modelContainer
            )
            if BookOpenCache.shared.contains(key) { return nil }
            await model.openChapterBased(url: url)
            // Only a model that actually loaded may enter the cache: a failed
            // warm would otherwise leave an empty reader that shows as loaded.
            guard model.textContent != nil || model.currentChapterText != nil else { return nil }
            BookOpenCache.shared.store(model, for: key)
            return model

        case .md:
            let model = ReaderModelFactory.makeMD(
                fingerprint: fingerprint, modelContainer: modelContainer
            )
            if BookOpenCache.shared.contains(key) { return nil }
            await model.open(url: url)
            guard model.renderedText != nil else { return nil }
            BookOpenCache.shared.store(model, for: key)
            return model

        case .pdf:
            // PDFKit parses lazily and holds its own document handle; warming
            // would duplicate that work in the reader, so the record is kept
            // for the reader to fill on first open.
            return nil

        case .epub:
            // EPUB is routed to the Readium host by default, which builds its
            // own `ReadiumEPUBReaderViewModel`. Warming the legacy model would
            // produce a cache entry the reader can never hit, so EPUB is left
            // to the reader and cached from there.
            return nil

        case .azw3:
            // Foliate renders through its own WebView; the model alone cannot
            // produce a positioned page, so it is left to the reader.
            return nil
        }
    }

    /// Same convention as `ReaderContainerView.resolvedFileURL`.
    private static func fileURL(for book: LibraryBookItem) -> URL {
        let booksDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ImportedBooks", isDirectory: true)
        let safeName = book.fingerprintKey.replacingOccurrences(of: ":", with: "_")
        let bookFormat = BookFormat(rawValue: book.format.lowercased())
        let ext = bookFormat?.fileExtensions.first ?? book.format.lowercased()
        return booksDir
            .appendingPathComponent(safeName)
            .appendingPathExtension(ext)
    }
}
#endif