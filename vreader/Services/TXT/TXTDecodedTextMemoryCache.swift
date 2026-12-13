// Purpose: Keeps the two most recently decoded TXT books in memory so reopening
// a book can hand text to the reader without disk I/O or decoding.

import Foundation

/// Thread-safe, two-entry LRU cache for decoded TXT text.
///
/// The caller supplies the stable book fingerprint key, not a path, so renamed
/// or moved files retain the same reader identity. This cache is deliberately
/// small: the disk cache remains the durable layer while memory avoids the
/// immediate reopen / mode-transition decode path.
final class TXTDecodedTextMemoryCache: @unchecked Sendable {
    static let shared = TXTDecodedTextMemoryCache(capacity: 2)

    struct Entry: Sendable {
        let text: String
        let encoding: String
        let byteCount: Int64
        let wordCount: Int
    }

    private let capacity: Int
    private var entries: [String: Entry] = [:]
    private var lru: [String] = []
    private let lock = NSLock()

    init(capacity: Int) {
        self.capacity = max(capacity, 1)
    }

    func value(for bookID: String) -> Entry? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[bookID] else { return nil }
        touch(bookID)
        return entry
    }

    func insert(_ entry: Entry, for bookID: String) {
        lock.lock()
        defer { lock.unlock() }
        entries[bookID] = entry
        touch(bookID)
        while lru.count > capacity {
            let evicted = lru.removeFirst()
            entries.removeValue(forKey: evicted)
        }
    }

    private func touch(_ bookID: String) {
        lru.removeAll { $0 == bookID }
        lru.append(bookID)
    }
}
