// Purpose: Extension adding LibraryPersisting conformance to PersistenceActor.
// Provides library-specific queries: fetch all books with stats, delete book.
// On delete, also removes the custom cover file (if any) via CustomCoverStore.
//
// @coordinates-with: PersistenceActor.swift, LibraryPersisting.swift, LibraryBookItem.swift,
//   CustomCoverStore.swift

import Foundation
import SwiftData

extension PersistenceActor: LibraryPersisting {

    /// Fetches all books with their associated reading stats for library display.
    func fetchAllLibraryBooks() async throws -> [LibraryBookItem] {
        let context = ModelContext(modelContainer)

        let bookDescriptor = FetchDescriptor<Book>()
        let books = try context.fetch(bookDescriptor)

        // Fetch all reading stats in one query for efficiency.
        // If duplicates exist (data integrity issue), keep the first entry
        // for deterministic results.
        let statsDescriptor = FetchDescriptor<ReadingStats>()
        let allStats = try context.fetch(statsDescriptor)
        var statsByKey: [String: ReadingStats] = [:]
        for stat in allStats where statsByKey[stat.bookFingerprintKey] == nil {
            statsByKey[stat.bookFingerprintKey] = stat
        }

        return books.map { book in
            let stats = statsByKey[book.fingerprintKey]
            return LibraryBookItem(
                fingerprintKey: book.fingerprintKey,
                title: book.title,
                author: book.author,
                coverImagePath: book.coverImagePath,
                format: book.format,
                fileByteCount: book.fileByteCount,
                addedAt: book.addedAt,
                lastOpenedAt: book.lastOpenedAt,
                isFavorite: book.isFavorite,
                totalReadingSeconds: stats?.totalReadingSeconds ?? 0,
                lastReadAt: stats?.lastReadAt,
                averagePagesPerHour: stats?.averagePagesPerHour,
                averageWordsPerMinute: stats?.averageWordsPerMinute,
                fileState: BookFileState(rawValue: book.fileState) ?? .local,
                blobPath: book.blobPath,
                collectionNames: book.bookCollections.map { $0.name },
                progressFraction: book.readingPosition?.locator.totalProgression,
                totalPageCount: book.totalPageCount
            )
        }
    }

    /// Deletes a book and all associated data.
    /// SwiftData cascade delete rules handle related entities
    /// (readingPosition, bookmarks, highlights, annotations).
    /// ReadingStats and ReadingSessions are deleted explicitly since they
    /// use fingerprintKey reference rather than a SwiftData relationship.
    ///
    /// Bug (empty-shell shelf rows): deletion must ALWAYS succeed for a row
    /// whose bytes are already gone (uninstall/reinstall leaves the record
    /// but not `ImportedBooks/`). Therefore:
    ///   - auxiliary fetches are best-effort (`try?`) — they can never abort
    ///     the Book delete;
    ///   - the sandbox bytes are removed with `try?` only when present — a
    ///     missing file is the normal case here, not an error;
    ///   - a failed save is retried once from a rolled-back context so a
    ///     stale pending change in this fresh context cannot pin the row.
    func deleteBook(fingerprintKey: String) async throws {
        let context = ModelContext(modelContainer)

        // Capture the format BEFORE deleting so the sandbox path can still
        // be resolved (ImportedBookFileURL needs fingerprintKey + format).
        let bookPredicate = #Predicate<Book> { $0.fingerprintKey == fingerprintKey }
        var descriptor = FetchDescriptor<Book>(predicate: bookPredicate)
        descriptor.fetchLimit = 1
        let book = try? context.fetch(descriptor).first
        let format = book?.format

        // The file goes first, while the row still says which format it was and
        // can therefore find every candidate path. A file left behind after its
        // row is gone is an orphan the library can never show or delete again.
        if let format {
            removeSandboxFileIfPresent(fingerprintKey: fingerprintKey, format: format)
        }

        deleteAuxiliaryRows(for: fingerprintKey, in: context)

        // Remove custom cover file (if any). Non-fatal — don't block book deletion.
        try? CustomCoverStore.removeCover(for: fingerprintKey)

        do {
            try context.save()
        } catch {
            // Retry once from a clean slate: a pending change left in this
            // context must not make a shell row undeletable.
            context.rollback()
            deleteAuxiliaryRows(for: fingerprintKey, in: context)
            try context.save()
        }
    }

    /// Deletes the ReadingSession / ReadingStats / Book rows for a key.
    /// Auxiliary fetches are `try?` on purpose: a fetch failure on
    /// ReadingSession or ReadingStats must not keep the Book row alive.
    private func deleteAuxiliaryRows(for fingerprintKey: String, in context: ModelContext) {
        let sessionPredicate = #Predicate<ReadingSession> {
            $0.bookFingerprintKey == fingerprintKey
        }
        if let sessions = try? context.fetch(FetchDescriptor<ReadingSession>(
            predicate: sessionPredicate
        )) {
            for session in sessions {
                context.delete(session)
            }
        }

        let statsPredicate = #Predicate<ReadingStats> {
            $0.bookFingerprintKey == fingerprintKey
        }
        if let stats = try? context.fetch(FetchDescriptor<ReadingStats>(
            predicate: statsPredicate
        )) {
            for stat in stats {
                context.delete(stat)
            }
        }

        // Delete the book itself (cascade handles related entities)
        let bookPredicate = #Predicate<Book> { $0.fingerprintKey == fingerprintKey }
        var descriptor = FetchDescriptor<Book>(predicate: bookPredicate)
        descriptor.fetchLimit = 1
        if let book = try? context.fetch(descriptor).first {
            context.delete(book)
        }
    }

    /// Best-effort removal of the imported bytes. `try?` + existence guard:
    /// a file that is already missing (sandbox wiped by a reinstall) is the
    /// expected input here and must never surface as a delete failure.
    private func removeSandboxFileIfPresent(fingerprintKey: String, format: String) {
        let urls = ImportedBookFileURL.candidateURLs(
            fingerprintKey: fingerprintKey,
            format: format
        )
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
