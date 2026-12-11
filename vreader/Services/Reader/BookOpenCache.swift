// Purpose: Keeps an opened book's view model alive across reader-page
// entries, so reopening a book shows content immediately instead of
// re-parsing the file.
//
// Key decisions:
// - One entry per book (`DocumentFingerprint.canonicalKey`), shared by every
//   format, so TXT / MD / EPUB / PDF / AZW3-MOBI behave the same way.
// - A book the user has opened stays warm: entries are dropped oldest-first
//   under memory pressure, and never while the book is on screen. A hard cap
//   of 12 books bounds the object graph even when memory is plentiful.
// - The book currently being read is marked active and is skipped by every
//   eviction path; closing its parser underneath a live reader would break
//   the page that is still displaying it.
// - Eviction closes the entry's resources once, asynchronously, so an entry
//   that is dropped and immediately reopened cannot end up with two live
//   sessions racing to close the same parser.
//
// @coordinates-with ReaderFormatHosts.swift, ReaderContainerView.swift

#if canImport(UIKit)
import Darwin.Mach
import Foundation
import UIKit

/// Process-wide cache of opened book view models.
@MainActor
final class BookOpenCache {
    static let shared = BookOpenCache()

    /// A book's decoded text and pagination state are the largest things a
    /// reader holds, so the cache stops growing once the process passes this
    /// budget. Books beyond it are dropped oldest-first.
    ///
    /// 512MB was the old trigger and left nothing for the renderer, WebKit and
    /// PDF decode that run on top of the cached bytes — the system killed the
    /// app before the cache ever reacted. Trim now starts at 380MB and stops
    /// once the process is back under 300MB.
    private static let softMemoryLimitBytes: UInt64 = 380 * 1024 * 1024
    private static let trimTargetBytes: UInt64 = 300 * 1024 * 1024
    /// A hard ceiling on cached books regardless of memory, so "no limit" can
    /// never turn into an unbounded object graph on a large-memory device.
    private static let maximumEntries = 12
    /// Trimming walks the whole process's footprint, so it is throttled: only
    /// every `trimInterval` between checks.
    private static let trimInterval: TimeInterval = 20
    private var lastTrimAt = Date.distantPast

    private final class Entry {
        let value: AnyObject
        var lastUsed: Date
        /// Runs when the entry leaves the cache, so a cached book can release
        /// what it holds (open parsers, file handles). Runs at most once.
        let onEvict: (@MainActor () async -> Void)?
        private(set) var evicted = false

        init(value: AnyObject, onEvict: (@MainActor () async -> Void)?) {
            self.value = value
            self.lastUsed = Date()
            self.onEvict = onEvict
        }

        /// Claims the single eviction for this entry. Returns false when it
        /// has already been claimed, so a close never runs twice.
        func claimEviction() -> Bool {
            guard !evicted else { return false }
            evicted = true
            return true
        }
    }

    private var entries: [String: Entry] = [:]
    /// Books currently being loaded by a prewarm or an open. Only one load
    /// runs per book: a second caller waits for the first instead of building
    /// a competing model that would then replace the cached one.
    private var loading: [String: Task<Void, Never>] = [:]
    /// Result of each in-flight load, kept on the main actor so a waiter never
    /// has to pull a non-`Sendable` object out of a task's value.
    private var loadResults: [String: AnyObject?] = [:]
    /// Entries removed while their reader was still on screen. They are
    /// released when that reader goes away, never while it is showing them.
    private var deferredReleases: [String: Entry] = [:]
    /// The book currently on screen. Never evicted.
    private var activeKey: String?
    private var memoryWarningObserver: NSObjectProtocol?

    private init() {
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.trimForMemoryPressure(keepingActiveBook: true)
            }
        }
    }

    /// Returns the cached value for `key`, if it is still the same type.
    func value<T: AnyObject>(for key: String, as type: T.Type) -> T? {
        guard let entry = entries[key] else { return nil }
        guard let typed = entry.value as? T else {
            entries.removeValue(forKey: key)
            return nil
        }
        entry.lastUsed = Date()
        // A hit is the only thing that happens when the reader keeps opening
        // already-cached books, so this is where the budget has to be
        // re-checked — waiting for a new store or a memory warning meant the
        // cache could sit over budget indefinitely.
        trimIfNeeded(keepingActiveBook: true)
        return typed
    }

    /// Whether `key` is cached, without touching its last-used time. Used by
    /// the reader's teardown, which must not keep a book warm merely by
    /// passing through: only an actual open refreshes recency.
    func contains(_ key: String) -> Bool {
        entries[key] != nil
    }

    /// Whether `key` is currently being loaded.
    func isLoading(_ key: String) -> Bool {
        loading[key] != nil
    }

    /// Runs `work` as the single load for `key`. A second call while the first
    /// is still running returns the first one's result instead of starting a
    /// competing load.
    func loadIfNeeded(
        _ key: String,
        allowsBackgroundWork: Bool = false,
        work: @escaping @MainActor () async -> AnyObject?
    ) async -> AnyObject? {
        if let running = loading[key] {
            // A task's priority cannot be changed after creation, so a tap that
            // lands on an in-flight prewarm waits on it as-is.
            _ = await running.value
            return loadResults[key] ?? nil
        }
        // The task registers itself only after it is stored under `key`, so a
        // fast `work()` cannot clear a slot that has not been filled yet and
        // leave the book marked as loading forever.
        let task = Task(
            priority: allowsBackgroundWork ? .background : .userInitiated
        ) { @MainActor () -> Void in
            let result = await work()
            // The model is `AnyObject` and not `Sendable`; keeping the result
            // in main-actor state is what lets the task itself return `Void`.
            BookOpenCache.shared.loadResults[key] = result
        }
        loading[key] = task
        _ = await task.value
        let result = loadResults[key] ?? nil
        if loading[key] == task {
            loading[key] = nil
            loadResults.removeValue(forKey: key)
        }
        return result
    }

    /// Stores `value` under `key`. Called once per freshly opened book.
    func store(
        _ value: AnyObject,
        for key: String,
        onEvict: (@MainActor () async -> Void)? = nil
    ) {
        if let existing = entries[key] {
            // Replacing an entry must not close the instance the reader may
            // still be showing: the old entry is retired only when nothing
            // else holds it, which the reader's own teardown handles.
            entries.removeValue(forKey: key)
            guard existing.value !== value else {
                // Same instance re-stored: keep it, just refresh recency.
                entries[key] = existing
                existing.lastUsed = Date()
                return
            }
            releaseOnce(existing)
        }
        entries[key] = Entry(value: value, onEvict: onEvict)
        trimForMemoryPressure(keepingActiveBook: true)
    }

    /// Marks the book currently on screen. Its entry survives every eviction
    /// path until another book becomes active or it leaves the reader.
    func setActiveBook(_ key: String?) {
        // Entering a book means every previously shown book has torn down, so
        // its deferred entries can be released now. This keeps a deleted book
        // from holding its parser far past the reader that was showing it.
        if let key, activeKey != key {
            let pending = deferredReleases
            deferredReleases.removeAll()
            for entry in pending.values { releaseOnce(entry) }
        }
        activeKey = key
    }

    /// Clears the active mark, but only when it still refers to `key`. Called
    /// when a reader leaves, so a stale mark cannot keep an abandoned book
    /// pinned (and so memory pressure is free to reclaim it).
    func clearActiveBook(ifMatching key: String) {
        guard activeKey == key else { return }
        activeKey = nil
    }

    /// Releases the deferred entry for one book, after its reader has gone
    /// away. Scoped by key so a reader leaving cannot release a different
    /// book that is still on screen.
    func releaseDeferred(for key: String) {
        guard let entry = deferredReleases.removeValue(forKey: key) else { return }
        releaseOnce(entry)
    }

    /// Forgets one book unconditionally, e.g. after its file is deleted. The
    /// active-mark protection is bypassed here: a deleted book must not stay
    /// in memory and reopen from the cache.
    func removeForced(for key: String) {
        let wasActive = activeKey == key
        if wasActive { activeKey = nil }
        guard let entry = entries.removeValue(forKey: key) else { return }
        // A book on screen is still held by its reader: closing it here would
        // pull the parser out from under the page the user is looking at. The
        // entry leaves the cache now (so it can never be reopened from cache),
        // and the reader's own teardown releases it when it goes away.
        guard !wasActive else {
            deferredReleases[key] = entry
            return
        }
        // The book is not on screen, but a reader may still be showing it
        // (e.g. its page is no longer in the navigation stack but its view
        // has not torn down yet). Its reader releases the entry when it goes
        // away; if none does, the next reader entry releases it.
        releaseOnce(entry)
    }

    /// Forgets one book, e.g. after its file is deleted.
    func remove(for key: String) {
        guard key != activeKey else { return }
        guard let entry = entries.removeValue(forKey: key) else { return }
        releaseOnce(entry)
    }

    /// Forgets every book except the one on screen. Used when storage changes
    /// underneath the cache (import, delete, restore).
    func removeAll(exceptActive: Bool = true) {
        let dropped = entries.filter { !(exceptActive && $0.key == activeKey) }
        for (key, entry) in dropped {
            entries.removeValue(forKey: key)
            releaseOnce(entry)
        }
    }

    /// Drops the oldest books while the process is over its soft budget.
    /// `keepingActiveBook` also protects the book on screen.
    /// Throttled budget check, safe to call on any path.
    @MainActor
    private func trimIfNeeded(keepingActiveBook: Bool) {
        let now = Date()
        guard now.timeIntervalSince(lastTrimAt) >= Self.trimInterval else { return }
        lastTrimAt = now
        trimForMemoryPressure(keepingActiveBook: keepingActiveBook)
    }

    private func trimForMemoryPressure(keepingActiveBook: Bool) {
        var candidates = entries
            .filter { !(keepingActiveBook && $0.key == activeKey) }
            .sorted { $0.value.lastUsed < $1.value.lastUsed }

        // Too many books: drop the oldest few until the count fits, even when
        // memory is fine. Cached books cost more than the sum of their text.
        // The cap covers everything this cache still holds, deferred releases
        // included: a book waiting for its reader to go away keeps its whole
        // parser alive and must not be free headroom.
        while entries.count + deferredReleases.count > Self.maximumEntries,
              let victim = candidates.first {
            candidates.removeFirst()
            entries.removeValue(forKey: victim.key)
            releaseOnce(victim.value)
        }

        guard processFootprint() > Self.softMemoryLimitBytes else { return }
        for (key, entry) in candidates {
            entries.removeValue(forKey: key)
            releaseOnce(entry)
            if processFootprint() <= Self.trimTargetBytes { return }
        }
    }

    /// Claims the entry's single eviction and runs its close handler.
    ///
    /// The handler tears down a parser or a WebView, which is the most
    /// expensive thing this class does. Closing several books in one trim used
    /// to run them back to back on the main actor and drop frames; each now
    /// yields once so the run loop gets a turn between books.
    private func releaseOnce(_ entry: Entry) {
        guard entry.claimEviction(), let onEvict = entry.onEvict else { return }
        Task { @MainActor in
            await Task.yield()
            await onEvict()
        }
    }

    /// Resident memory of this process, in bytes. Replaced with the
    /// physical-footprint reading so the budget tracks real usage rather than
    /// virtual size.
    private func processFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return UInt64(info.phys_footprint)
    }

    /// Number of books currently held. Exposed for diagnostics.
    var count: Int { entries.count }
}
#endif
