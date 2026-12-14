// Purpose: where a downloaded content version lives, and how the reader finds a
// file through it.
//
// Lay-out under Application Support:
//
//   vreader-content/
//     versions/<contentVersion>/…   # complete, verified versions only
//     staging/<contentVersion>/…    # download in progress
//     state.json                    # { "activeVersion": "<contentVersion>" }
//
// Lookup is always "active version first, app bundle as the fallback". A version
// only becomes active after every file passed its hash, and deleting state.json
// puts the reader back on the shipped bundle — that is the rollback.

import Foundation

enum VReaderContentStore {

    // MARK: - Locations

    static var rootURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("vreader-content", isDirectory: true)
    }

    static var versionsURL: URL { rootURL.appendingPathComponent("versions", isDirectory: true) }
    static var stagingURL: URL { rootURL.appendingPathComponent("staging", isDirectory: true) }

    private static var stateURL: URL { rootURL.appendingPathComponent("state.json") }

    /// Directory of one version, complete or staging.
    static func directory(for version: String, staging: Bool) -> URL {
        (staging ? stagingURL : versionsURL).appendingPathComponent(version, isDirectory: true)
    }

    // MARK: - Active version

    private struct State: Codable {
        var activeVersion: String
    }

    /// Cached so every resource lookup does not hit the disk. A `static let` of
    /// a locked box rather than a mutable static: Swift 6 rejects the latter as
    /// nonisolated shared mutable state, and the reader asks for this from
    /// whatever thread opens a book.
    private final class ActiveCache: @unchecked Sendable {
        private let lock = NSLock()
        private var loaded = false
        private var value: String?

        func read(_ load: () -> String?) -> String? {
            lock.lock()
            defer { lock.unlock() }
            if loaded { return value }
            let loadedValue = load()
            value = loadedValue
            loaded = true
            return loadedValue
        }

        func store(_ newValue: String?) {
            lock.lock()
            value = newValue
            loaded = true
            lock.unlock()
        }
    }

    private static let activeCache = ActiveCache()

    static var activeVersion: String? {
        activeCache.read { VReaderContentStore.readState()?.activeVersion }
    }

    /// Points the reader at a version. Only call after the directory is complete
    /// and verified.
    static func activate(_ version: String) throws {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(State(activeVersion: version))
        try data.write(to: stateURL, options: .atomic)
        activeCache.store(version)
    }

    /// Drops the override; the shipped bundle takes over on the next lookup.
    static func deactivate() {
        try? FileManager.default.removeItem(at: stateURL)
        activeCache.store(nil)
    }

    private static func readState() -> State? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? JSONDecoder().decode(State.self, from: data)
    }

    // MARK: - Lookup

    /// Resolves a content file: the active version first, then the app bundle.
    ///
    /// Callers pass the same names they would pass to `Bundle.main`, so a file
    /// that is not in any pack keeps working exactly as shipped.
    static func url(forResource name: String, withExtension ext: String) -> URL? {
        let file = "\(name).\(ext)"
        if let version = activeVersion {
            let root = directory(for: version, staging: false)
            let candidate = root.appendingPathComponent(file)
            // A version directory is our own output, but it lives in a folder
            // that restores and other tools can touch: only hand back a real
            // file that still resolves inside the version it belongs to.
            let resolved = candidate.resolvingSymlinksInPath().standardizedFileURL
            let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
            let inside = resolved.path.hasPrefix(rootPath + "/")
            let regular = (try? resolved.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
            if inside, regular { return resolved }
        }
        return Bundle.main.url(forResource: name, withExtension: ext)
    }

    /// Keeps the newest `keep` versions and drops older ones plus every staging
    /// directory. The active version is never pruned.
    static func prune(keeping keep: Int = 2) {
        let manager = FileManager.default
        let active = activeVersion
        let names = (try? manager.contentsOfDirectory(atPath: versionsURL.path)) ?? []
        // Version names are `YYYYMMDD-N` today, but the code must not depend on
        // that: the folder's install time is what says which copies are oldest.
        // Unverified leftovers (`.unverified-…`) sort by the same clock and are
        // dropped here once they are old enough.
        func installed(_ name: String) -> Date {
            let url = directory(for: name, staging: false)
            return (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
        }
        // Unverified leftovers (`.unverified-…`) are not versions: they must
        // not take a retention slot, and only the newest is kept for diagnosis.
        let ordered = names.filter { !$0.hasPrefix(".") }.sorted { installed($0) < installed($1) }
        for name in ordered.dropLast(keep) where name != active {
            try? manager.removeItem(at: directory(for: name, staging: false))
        }
        let leftovers = names.filter { $0.hasPrefix(".") }.sorted { installed($0) < installed($1) }
        for name in leftovers.dropLast(1) {
            try? manager.removeItem(at: directory(for: name, staging: false))
        }
        let staging = (try? manager.contentsOfDirectory(atPath: stagingURL.path)) ?? []
        for name in staging {
            try? manager.removeItem(at: directory(for: name, staging: true))
        }
    }

    /// Version currently overriding the bundle, for the settings row.
    static var displayVersion: String { activeVersion ?? "内置" }
}
