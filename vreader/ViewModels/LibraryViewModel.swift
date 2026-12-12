// Purpose: ViewModel for the library view. Manages book list, sorting,
// view mode, deletion, import wiring, and pull-to-refresh with throttling.
//
// Key decisions:
// - @Observable + @MainActor for SwiftUI integration.
// - Uses LibraryPersisting protocol for testability.
// - Uses BookImporting protocol for import testability.
// - Pull-to-refresh throttled to minimum 5s interval (configurable for tests).
// - Sort applied locally after fetch for responsiveness.
// - Books stored as [LibraryBookItem] (value types, not @Model).
// - Import processes all URLs, collects first error, reloads books after all imports.
//
// @coordinates-with: LibraryPersisting.swift, LibraryBookItem.swift, BookImporting.swift

import Foundation
import SwiftData

/// View mode for the library display.
enum LibraryViewMode: String, Sendable {
    case grid
    case list
}

/// ViewModel for the library screen.
@Observable
@MainActor
final class LibraryViewModel {
    // MARK: - Published State

    /// Current list of books, sorted by current sort order.
    private(set) var books: [LibraryBookItem] = []

    /// Current view mode (grid or list). Persisted via PreferenceStore. (bug #75)
    var viewMode: LibraryViewMode = .grid {
        didSet {
            if oldValue != viewMode {
                preferenceStore?.set(viewMode.rawValue, forKey: Self.viewModeKey)
            }
        }
    }

    /// Current sort order. Changing triggers re-sort and persists. (bug #75)
    var sortOrder: LibrarySortOrder = .title {
        didSet {
            if oldValue != sortOrder {
                books = Self.sorted(unsortedBooks, by: sortOrder)
                preferenceStore?.set(sortOrder.rawValue, forKey: Self.sortOrderKey)
            }
        }
    }

    /// Whether the initial load has not yet completed.
    /// True until the first `loadBooks()` call finishes (success or failure).
    private(set) var isInitialLoad = true

    /// Whether a refresh is in progress.
    private(set) var isRefreshing = false

    /// Error message from the last failed operation, if any.
    private(set) var errorMessage: String?

    /// Whether the library is empty.
    var isEmpty: Bool { books.isEmpty }

    // MARK: - Private

    /// Unsorted backing store for re-sorting without re-fetch.
    private var unsortedBooks: [LibraryBookItem] = []

    /// Persistence layer (injected for testability).
    private let persistence: any LibraryPersisting
    /// The app's SwiftData container, injected by the view layer so the
    /// prewarmer can build reader models. Optional: previews and tests run
    /// without one, and prewarming is then skipped.
    var modelContainer: ModelContainer?

    /// Book importer (injected for testability). Nil means import is a no-op.
    private let importer: (any BookImporting)?

    /// Preference store for persisting sort order and view mode. (bug #75)
    private let preferenceStore: (any PreferenceStoring)?

    /// Minimum interval between refreshes.
    private let throttleInterval: TimeInterval

    /// Disk-probe used by the availability pass (bug: empty-shell shelf
    /// rows). Injected so tests can fake "file missing" without a real
    /// sandbox. It is only touched off the main actor inside
    /// `annotatingAvailability`.
    private let fileExistenceChecker: any FileExistenceChecking

    /// Timestamp of last successful refresh. Only updated on success
    /// so that failed refreshes don't block retry.
    private var lastRefreshTime: Date?

    /// Bug #197: when a `refresh()` call arrives while another is in flight,
    /// we set this flag and run one trailing refresh after the current one
    /// finishes — so a burst of `.bookDidImport` notifications from a
    /// multi-import (e.g., WebDAV restore inserting several books in quick
    /// succession) doesn't leave the library stale because the second
    /// notification arrived during the first refresh's DB fetch and got
    /// dropped. Only the trailing edge is coalesced; intermediate calls
    /// don't queue up.
    private var hasPendingRefresh = false

    // MARK: - Init

    // Persistence keys for UserDefaults (bug #75)
    static let sortOrderKey = "library.sortOrder"
    static let viewModeKey = "library.viewMode"

    init(
        persistence: any LibraryPersisting,
        importer: (any BookImporting)? = nil,
        preferenceStore: (any PreferenceStoring)? = nil,
        throttleInterval: TimeInterval = 5.0,
        fileExistenceChecker: any FileExistenceChecking = DefaultFileExistenceChecker()
    ) {
        self.persistence = persistence
        self.importer = importer
        self.preferenceStore = preferenceStore
        self.throttleInterval = throttleInterval
        self.fileExistenceChecker = fileExistenceChecker

        // Restore persisted preferences (bug #75)
        if let store = preferenceStore {
            if let raw = store.string(forKey: Self.sortOrderKey),
               let order = LibrarySortOrder(rawValue: raw) {
                self.sortOrder = order
            }
            if let raw = store.string(forKey: Self.viewModeKey),
               let mode = LibraryViewMode(rawValue: raw) {
                self.viewMode = mode
            }
        }
    }

    // MARK: - Actions

    /// Loads all books from persistence, verifies each `.local` row's bytes
    /// still exist on disk, and applies the current sort order.
    ///
    /// The availability pass is what makes the library self-heal after an
    /// uninstall/reinstall: the SwiftData store can come back while
    /// `Application Support/ImportedBooks/` does not, so every survivor row
    /// still claims `fileState == .local`. Probing here (and only here — the
    /// flag lives on the value type, not in the DB) means no schema
    /// migration and no stale persisted truth.
    func loadBooks() async {
        do {
            let fetched = try await persistence.fetchAllLibraryBooks()
            let annotated = await Self.annotatingAvailability(
                fetched,
                using: fileExistenceChecker
            )
            unsortedBooks = annotated
            books = Self.sorted(annotated, by: sortOrder)
            DiagLog.write("loadBooks count=\(books.count) missing=\(books.filter(\.isFileMissing).count)")
            // A successful reload says nothing about a failed import: clearing
            // here hid the only explanation the user could get, because the
            // import path sets its error and then reloads. The banner now
            // stays until the user dismisses it.
            // Warm the books the user is most likely to open next while the
            // library is on screen, so the next tap does not wait on a decode.
            // The container comes from the view layer; see `LibraryView`.
            if let modelContainer {
                BookPrewarmer.warmRecentlyRead(books, modelContainer: modelContainer)
            }
        } catch {
            errorMessage = error is CancellationError
                ? nil
                : ErrorMessageAuditor.sanitize(error)
        }
        isInitialLoad = false
    }

    /// Removes everything that belongs to a book but not to its `Book` row.
    ///
    /// Deleting the row and the file leaves a surprising amount behind: the
    /// per-book reading settings, the chapter index, the EPUB extraction
    /// cache, the search index, the translation rows (and any translation job
    /// still running, which would otherwise write those rows straight back),
    /// and the in-memory reading position. All of it is keyed by the same
    /// fingerprint, so one pass here covers every format.
    /// Cache paths for this book's TXT files, computed while they still exist.
    private static func pendingTXTCacheKeys(for fingerprintKey: String) -> [String] {
        var keys: [String] = []
        for format in ["txt", "md"] {
            let url = ImportedBookFileURL.resolve(
                fingerprintKey: fingerprintKey, format: format
            )
            if let key = TXTService.cacheKeyFor(url: url) { keys.append(key) }
        }
        return keys
    }

    private func purgeDerivedData(for fingerprintKey: String, txtCacheKeys: [String]) async {
        await BookTranslationCoordinator.shared.cancelAndPurgeThrowing(
            bookFingerprintKey: fingerprintKey
        )
        await SearchIndexPurger.cancelAndRemoveIndex(fingerprintKey: fingerprintKey)
        PerBookSettingsStore.delete(
            for: fingerprintKey,
            baseURL: PerBookSettingsStore.baseURL
        )
        ReaderPositionHandoff.shared.remove(forKey: fingerprintKey)
        for key in txtCacheKeys {
            TXTService.removeCache(stableKey: key)
        }
        for format in ["epub", "txt", "md"] {
            let url = ImportedBookFileURL.resolve(
                fingerprintKey: fingerprintKey,
                format: format
            )
            EPUBPreExtractor.removeCache(for: url)
        }
    }

    /// Refreshes the book list, throttled to prevent rapid consecutive calls.
    /// Re-entrant calls (while already refreshing) are coalesced into one
    /// trailing refresh — see `hasPendingRefresh` above for the rationale.
    /// - Parameter force: If true, bypasses the throttle (e.g., after navigation back from reader).
    func refresh(force: Bool = false) async {
        // Re-entrancy: mark a trailing refresh and bail; the in-flight call
        // will pick it up after it finishes (bug #197 coalescing).
        if isRefreshing {
            hasPendingRefresh = true
            return
        }

        // Throttle check (skip when force is true)
        if !force, let last = lastRefreshTime,
           Date().timeIntervalSince(last) < throttleInterval {
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }

        // Drain pending work until quiescent. Each iteration clears
        // `hasPendingRefresh` BEFORE the fetch so any refresh that arrives
        // DURING the fetch flips the flag back on, ensuring it isn't lost.
        // Safety bound (8 iterations) defends against a runaway loop if
        // an external poster ever fires faster than the fetch can drain;
        // in practice 1–2 iterations is the normal case.
        var iterations = 0
        repeat {
            hasPendingRefresh = false
            await loadBooks()
            if errorMessage == nil {
                lastRefreshTime = Date()
            }
            iterations += 1
        } while hasPendingRefresh && iterations < 8

        // If the safety bound tripped while pending work was still queued,
        // don't abandon it — dispatch a follow-up Task that re-enters
        // `refresh(force:)` after `isRefreshing` has been cleared by the
        // `defer`. This preserves the invariant "every observed pending
        // refresh runs at least one fetch after it was observed" even
        // under sustained notification bursts that exceed the loop bound.
        if hasPendingRefresh {
            hasPendingRefresh = false
            Task { @MainActor [weak self] in
                await self?.refresh(force: true)
            }
        }
    }

    /// Deletes a book by fingerprint key.
    ///
    /// The row is dropped from the in-memory lists whether or not
    /// persistence reported an error: a shell row whose file is gone used to
    /// appear "undeletable" precisely because the early-return on `catch`
    /// left it on screen. A persistence failure is still surfaced through
    /// `errorMessage`, but the user's delete always takes effect in the UI,
    /// and the next `loadBooks()` reconciles with the store.
    func deleteBook(fingerprintKey: String) async {
        // Capture the TXT cache identity BEFORE the file goes away. The cache
        // key is "<filename>-<bytes>", so purging after deletion computed
        // "<filename>-0" and deleted nothing — every deleted book kept its
        // decoded text and chapter index on disk forever.
        let txtCacheKeys = Self.pendingTXTCacheKeys(for: fingerprintKey)
        do {
            try await persistence.deleteBook(fingerprintKey: fingerprintKey)
            errorMessage = nil
        } catch {
            errorMessage = ErrorMessageAuditor.sanitize(error)
        }
        unsortedBooks.removeAll { $0.fingerprintKey == fingerprintKey }
        books.removeAll { $0.fingerprintKey == fingerprintKey }
        // Drop the warm copy too: the file is gone, so a cached reader would
        // still be showing a book the library no longer has.
        // Stop the background warm first: a load already past its cancel check
        // would otherwise store the deleted book back into the cache.
        BookPrewarmer.cancelWarm(for: fingerprintKey)
        await purgeDerivedData(for: fingerprintKey, txtCacheKeys: txtCacheKeys)
        BookOpenCache.shared.removeForced(for: fingerprintKey)
        FoliateWebSessionCache.shared.remove(for: fingerprintKey)
    }

    /// Books whose bytes are missing on disk — the empty-shell entries the
    /// reinstall left behind. Drives the "Clean up missing files" action.
    var missingFileBooks: [LibraryBookItem] {
        books.filter(\.isFileMissing)
    }

    /// Deletes every record whose file is missing ("clean up empty shells").
    /// Per-row tolerant: one failing delete does not abort the sweep, and the
    /// rows are removed from the in-memory list regardless — so a repeat
    /// invocation always converges to zero shells.
    /// - Returns: how many rows were removed.
    @discardableResult
    func deleteMissingFileBooks() async -> Int {
        let keys = missingFileBooks.map(\.fingerprintKey)
        guard !keys.isEmpty else { return 0 }

        var firstError: (any Error)?
        for key in keys {
            do {
                try await persistence.deleteBook(fingerprintKey: key)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        let removed = Set(keys)
        unsortedBooks.removeAll { removed.contains($0.fingerprintKey) }
        books.removeAll { removed.contains($0.fingerprintKey) }
        // Capture TXT cache identities before the batch delete removes the files:
        // the cache key embeds the file size, which is gone afterwards.
        var txtCacheKeys: [String: [String]] = [:]
        for key in removed { txtCacheKeys[key] = Self.pendingTXTCacheKeys(for: key) }
        for key in removed {
            BookPrewarmer.cancelWarm(for: key)
            await purgeDerivedData(for: key, txtCacheKeys: txtCacheKeys[key] ?? [])
            BookOpenCache.shared.removeForced(for: key)
            FoliateWebSessionCache.shared.remove(for: key)
        }
        errorMessage = firstError.map { ErrorMessageAuditor.sanitize($0) }
        return keys.count
    }

    /// Imports files from the given URLs via the BookImporter pipeline.
    /// Processes all URLs sequentially, collecting the first error encountered.
    /// Reloads the book list after all imports complete.
    func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        DiagLog.write("importFiles count=\(urls.count) importerNil=\(importer == nil)")
        guard let importer else {
            // No importer configured — nothing to do.
            // This is expected only in tests using ViewModel without import wiring.
            return
        }

        var firstError: (any Error)?

        for url in urls {
            do {
                _ = try await importer.importFile(at: url, source: .filesApp)
            } catch is CancellationError {
                // Don't surface cancellation as user-facing error
                continue
            } catch {
                DiagLog.write(
                    "importFile error \(error) spaceFree=\(FreeSpace.mb())"
                )
                if firstError == nil {
                    firstError = error
                }
            }
        }

        await loadBooks()

        if let error = firstError {
            errorMessage = ErrorMessageAuditor.sanitize(error)
        }
    }

    /// Toggles between grid and list view modes.
    func toggleViewMode() {
        viewMode = viewMode == .grid ? .list : .grid
    }

    /// Updates the in-memory lastReadAt for a book that was just closed,
    /// bypassing SwiftData ModelContext isolation (bug #45 v4).
    /// Does NOT call loadBooks() — that re-fetches from DB and overwrites
    /// the in-memory fix with stale data before recomputeStats() commits.
    func markBookAsJustRead(fingerprintKey: String) {
        let now = Date()
        // Update in-memory backing store directly
        if let idx = unsortedBooks.firstIndex(where: { $0.fingerprintKey == fingerprintKey }) {
            unsortedBooks[idx].lastReadAt = now
        }
        // Re-sort immediately with updated data
        books = Self.sorted(unsortedBooks, by: sortOrder)
    }

    /// Clears the current error message.
    func clearError() {
        errorMessage = nil
    }

    /// Importer used by the app-level external file URL router.
    /// Kept optional because test-only view models may intentionally omit it.
    var importerForExternalURLRouting: any BookImporting {
        guard let importer else {
            preconditionFailure("External URL routing requires a configured BookImporter")
        }
        return importer
    }

    /// Sets an error message from external callers (e.g., file importer failures).
    func setError(_ message: String) {
        errorMessage = message
    }

    // MARK: - Availability

    /// Marks every `.local` row whose file is absent from disk as
    /// `isFileMissing`. Runs off the main actor because it touches the file
    /// system once per candidate path (a few hundred stat calls for a large
    /// library). Rows already in a non-`.local` state are left alone — their
    /// `BookFileState` already explains why they can't be opened.
    static func annotatingAvailability(
        _ items: [LibraryBookItem],
        using checker: any FileExistenceChecking
    ) async -> [LibraryBookItem] {
        guard !items.isEmpty else { return items }
        return await Task.detached(priority: .utility) {
            items.map { item in
                guard item.fileState == .local else { return item }
                let exists = ImportedBookFileURL
                    .candidateURLs(fingerprintKey: item.fingerprintKey, format: item.format)
                    .contains { checker.fileExists(atPath: $0.path) }
                guard !exists else { return item }
                var shell = item
                shell.isFileMissing = true
                return shell
            }
        }.value
    }

    // MARK: - Sorting

    /// Sorts books by the given sort order.
    private static func sorted(
        _ books: [LibraryBookItem],
        by order: LibrarySortOrder
    ) -> [LibraryBookItem] {
        switch order {
        case .title:
            return books.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .addedAt:
            return books.sorted { $0.addedAt > $1.addedAt }
        case .lastReadAt:
            return books.sorted { lhs, rhs in
                switch (lhs.lastReadAt, rhs.lastReadAt) {
                case let (l?, r?): return l > r
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return false
                }
            }
        case .totalReadingTime:
            return books.sorted { $0.totalReadingSeconds > $1.totalReadingSeconds }
        }
    }
}
