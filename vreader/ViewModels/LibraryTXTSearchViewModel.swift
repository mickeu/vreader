// Purpose: Owns cancellable, generation-isolated TXT full-text search state for
// the library search surface.

import Foundation
import Observation

@Observable
@MainActor
final class LibraryTXTSearchViewModel {
    private(set) var runID: UInt64 = 0
    private(set) var query = ""
    private(set) var progress: LibraryTXTSearchProgress?
    private(set) var results: [LibraryTXTSearchResult] = []
    private(set) var isSearching = false
    private(set) var oversizedCount = 0
    private(set) var unavailableCount = 0
    private(set) var hasCompleted = false
    /// The on-disk index could not be opened, so there is nothing to search.
    /// Distinct from "searched and found nothing": one is a broken index, the
    /// other is an answer about the library.
    private(set) var isIndexUnavailable = false

    private var searchTask: Task<Void, Never>?
    /// Bumped for every query, including the window where the index is still
    /// opening. The view cannot hold this itself: a `@State` read inside an
    /// escaping task is the value captured when the task was built, so it can
    /// never see a newer query.
    private(set) var preparationToken: UInt64 = 0

    // No `deinit` cancel: a `@MainActor` type's deinit is nonisolated, so it
    // cannot touch `searchTask`. Every exit already cancels explicitly —
    // `cancel()` from the view's disappear and from a new query.

    func beginSearch(query: String, books: [LibraryBookItem], backend: any LibrarySearchBackend) {
        searchTask?.cancel()
        runID &+= 1
        let currentRunID = runID
        self.query = query
        progress = nil
        results = []
        oversizedCount = 0
        unavailableCount = 0
        hasCompleted = false
        isIndexUnavailable = false

        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            isSearching = false
            return
        }

        let searchableBooks = books.compactMap { book -> LibraryTXTSearchBook? in
            guard book.isReadable,
                  book.format.lowercased() == "txt",
                  let fingerprint = DocumentFingerprint(canonicalKey: book.fingerprintKey)
            else { return nil }
            return LibraryTXTSearchBook(book: book, fingerprint: fingerprint)
        }
        guard !searchableBooks.isEmpty else {
            isSearching = false
            hasCompleted = true
            return
        }

        isSearching = true
        searchTask = Task { [weak self] in
            let session = LibraryTXTSearchSession(
                runID: currentRunID,
                query: normalizedQuery,
                books: searchableBooks,
                backend: backend
            )
            for await (eventRunID, eventProgress) in await session.run() {
                guard !Task.isCancelled, eventRunID == currentRunID else { continue }
                self?.apply(eventProgress, for: eventRunID)
            }
            guard !Task.isCancelled, currentRunID == self?.runID else { return }
            self?.isSearching = false
            self?.hasCompleted = true
        }
    }

    /// Claims the next generation for a query that is about to open its
    /// index. Returns the token the caller must present to `beginSearch`.
    func claimPreparationToken() -> UInt64 {
        preparationToken &+= 1
        return preparationToken
    }

    func isCurrent(preparationToken token: UInt64) -> Bool {
        token == preparationToken
    }

    func markIndexUnavailable() {
        isIndexUnavailable = true
        isSearching = false
        hasCompleted = false
        results = []
        progress = nil
    }

    func cancel() {
        preparationToken &+= 1
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
    }

    private func apply(_ progress: LibraryTXTSearchProgress, for runID: UInt64) {
        guard runID == self.runID else { return }
        self.progress = progress
        results = progress.matchedBooks.sorted {
            $0.book.title.localizedCaseInsensitiveCompare($1.book.title) == .orderedAscending
        }
        oversizedCount = progress.oversizedIDs.count
        unavailableCount = progress.unavailableIDs.count
    }
}
