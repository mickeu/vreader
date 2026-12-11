// Purpose: removes one book's rows from the on-disk search index.
//
// The index lives in its own SQLite database, opened lazily by
// `PersistentSearchIndex`. Deleting a book is rare and must never fail the
// deletion itself, so the open is best-effort: if the database is missing or
// cannot be opened there is nothing to clean anyway.

import Foundation

enum SearchIndexPurger {
    /// Deletes the FTS rows, token spans and metadata for one fingerprint.
    ///
    /// Safe to call for books that were never indexed.
    nonisolated static func removeBook(fingerprintKey: String) {
        guard let store = try? PersistentSearchIndex.makeStore() else { return }
        try? store.removeBook(fingerprintKey: fingerprintKey)
    }

    /// Removes a book that a background index job may still be writing.
    ///
    /// Cancelling first is not optional: the job awaits the indexer, so a
    /// deletion that only wiped the rows would be undone the moment the
    /// in-flight job resumed. `waitForQueueToDrain` gives it a chance to stop.
    static func cancelAndRemoveIndex(fingerprintKey: String) async {
        guard let fingerprint = DocumentFingerprint(canonicalKey: fingerprintKey) else {
            removeBook(fingerprintKey: fingerprintKey)
            return
        }
        if let store = try? PersistentSearchIndex.makeStore() {
            let service = SearchService(store: store)
            let coordinator = BackgroundIndexingCoordinator(searchService: service)
            await coordinator.cancelIndexing(fingerprint: fingerprint)
        }
        removeBook(fingerprintKey: fingerprintKey)
    }
}
