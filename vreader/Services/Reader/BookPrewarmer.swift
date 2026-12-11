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
    /// Warming tasks in flight, so a new library appearance (or the user
    /// opening a book) can stop the old ones instead of decoding the same
    /// files twice in the background.
    private static var tasks: [String: Task<Void, Never>] = [:]
    /// Identity of each warm task, so a finished one only clears its own slot.
    private static var tokens: [String: UUID] = [:]

    private static func releaseTask(for key: String, token: UUID) {
        guard tokens[key] == token else { return }
        tasks[key] = nil
        tokens[key] = nil
    }

    /// Stops every warm in flight. Called when the library goes away: a warm
    /// whose screen is gone is pure cost.
    static func cancelAll() {
        for (_, task) in tasks { task.cancel() }
        tasks.removeAll()
        tokens.removeAll()
    }

    /// Stops the warm for one book, so the user's own open does not queue
    /// behind a background decode of the same file.
    static func cancelWarm(for key: String) {
        tokens[key] = nil
        tasks.removeValue(forKey: key)?.cancel()
    }

    /// Warms the most recently read books that are not cached yet.
    /// - Parameters:
    ///   - books: library items, newest first.
    ///   - modelContainer: the app's SwiftData container, for position lookups.
    static func warmRecentlyRead(_ books: [LibraryBookItem], modelContainer: ModelContainer) {
        // A fresh set replaces the previous one: its books may no longer be on
        // screen, and two generations warming at once doubles the CPU.
        let wanted = Set(books.prefix(prefetchLimit).map(\.fingerprintKey))
        let stale = tasks.keys.filter { !wanted.contains($0) }
        for key in stale {
            tokens[key] = nil
            tasks.removeValue(forKey: key)?.cancel()
            tokens[key] = nil
        }
        let candidates = books
            .filter { $0.fileState == .local && !$0.isFileMissing }
            .prefix(prefetchLimit)

        for book in candidates {
            let key = book.fingerprintKey
            guard !BookOpenCache.shared.contains(key),
                  !BookOpenCache.shared.isLoading(key) else { continue }
            guard let fingerprint = makeFingerprint(for: book) else { continue }
            // Replacing a task for the same book cancels the old one: two
            // warms of one file would fight over the same cache key.
            tasks.removeValue(forKey: key)?.cancel()
            // The handle is identified by a token, not by state: a finished
            // task is not cancelled, so `isCancelled` cannot tell "still me"
            // from "replaced by a newer warm".
            let token = UUID()
            tokens[key] = token
            // BookPrewarmer is an enum, so there is no `self` to capture
            // weakly; the static helpers are reachable directly.
            let task = Task(priority: .background) {
                guard !Task.isCancelled else { return }
                await Self.warm(book: book, fingerprint: fingerprint, modelContainer: modelContainer)
                Self.releaseTask(for: key, token: token)
            }
            tasks[key] = task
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

        guard !Task.isCancelled else { return }
        _ = await BookOpenCache.shared.loadIfNeeded(key, allowsBackgroundWork: true) { [self] in
            guard !Task.isCancelled else { return nil }
            return await load(book: book, fingerprint: fingerprint, url: url, key: key, modelContainer: modelContainer)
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
            // Cancelled while parsing (the book was deleted, or the user opened
            // something else): storing now would put a deleted book back.
            guard !Task.isCancelled,
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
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
            guard !Task.isCancelled,
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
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