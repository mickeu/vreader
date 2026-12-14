// Purpose: check for, download and activate a remote content pack.
//
// The flow is the one the pack format implies:
//   manifest.json → same version as active? stop.
//   version directory already on disk? verify EVERY file against the manifest,
//   and only then activate it (a directory someone else put there is not a
//   version until it proves it is).
//   otherwise download only the files whose hash does not match what is already
//   staged, verify every byte, promote the staging directory, activate.
//
// Nothing is used before it verifies, a version only becomes active after the
// whole directory is in place, and an interrupted run leaves the reader exactly
// where it was — it never deletes a version it might still need.

import CryptoKit
import Foundation

@MainActor
final class ContentUpdateManager: ObservableObject {

    static let shared = ContentUpdateManager()

    enum Phase: Equatable {
        case idle
        /// No `ContentUpdateBaseURL` in Info.plist yet.
        case unconfigured
        case checking
        case upToDate(String)
        case downloading(completed: Int, total: Int)
        case installing
        case ready(String)
        case failed(String)
    }

    enum UpdateError: LocalizedError {
        case badManifest
        case unsafePath(String)
        case missingFile(String)
        case hashMismatch(String)
        case unverified(String)
        case rollbackFailed(String)

        var errorDescription: String? {
            switch self {
            case .badManifest: return "清单格式不正确"
            case .unsafePath(let path): return "清单中有非法路径：\(path)"
            case .missingFile(let path): return "内容缺少文件：\(path)"
            case .hashMismatch(let path): return "校验失败：\(path)"
            case .unverified(let version): return "内容未通过校验：\(version)"
            case .rollbackFailed(let version): return "更新失败且无法恢复旧版本：\(version)，已回到内置内容"
            }
        }
    }

    @Published private(set) var phase: Phase = .idle

    private var running = false

    /// One session for every content request. Redirects are refused outright:
    /// a pack is served from a single fixed origin, so a 30x can only be either
    /// a misconfiguration or an attempt to move the fetch somewhere else.
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(
            configuration: configuration,
            delegate: ContentUpdateSessionGuard(),
            delegateQueue: nil
        )
    }()

    /// Content host. Set it here, rebuild once, and every later content change
    /// is data-only.
    ///
    /// It cannot live in `SupportingFiles/Info.plist`: this target builds with
    /// `GENERATE_INFOPLIST_FILE = YES`, so that file is not what ships and a key
    /// added to it is silently dropped. An Info.plist key is still read first in
    /// case the target ever switches back to a checked-in plist.
    private static let configuredBaseURLString = ""

    var baseURL: URL? {
        let candidates: [String?] = [
            Bundle.main.object(forInfoDictionaryKey: "ContentUpdateBaseURL") as? String,
            Self.configuredBaseURLString,
        ]
        for candidate in candidates {
            let trimmed = (candidate ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, let url = URL(string: trimmed), url.scheme == "https" {
                return url
            }
        }
        return nil
    }

    var activeVersion: String? { VReaderContentStore.activeVersion }

    // MARK: - Entry point

    func checkForUpdate() async {
        guard !running else { return }
        guard let base = baseURL else {
            phase = .unconfigured
            return
        }
        running = true
        defer { running = false }
        phase = .checking

        do {
            let manifest = try await fetchManifest(from: base)
            if manifest.contentVersion == VReaderContentStore.activeVersion {
                phase = .upToDate(manifest.contentVersion)
                return
            }
            // A published version only ever moves forward. Anything else is a
            // misconfigured host or a stale CDN edge, not a rollback we asked
            // for — rolling back is `deactivate()`.
            if let active = VReaderContentStore.activeVersion,
               !Self.isNewer(manifest.contentVersion, than: active) {
                phase = .upToDate(active)
                return
            }
            // A directory is not a version until every file matches the
            // manifest: an interrupted run, a restored backup or anything else
            // that left one behind must not become active on trust.
            if await isVerified(manifest) {
                try VReaderContentStore.activate(manifest.contentVersion)
                VReaderContentStore.prune()
                phase = .ready(manifest.contentVersion)
                return
            }
            try await download(manifest, from: base)
            try VReaderContentStore.activate(manifest.contentVersion)
            VReaderContentStore.prune()
            phase = .ready(manifest.contentVersion)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    // MARK: - Network

    private func fetchManifest(from base: URL) async throws -> ContentUpdateManifest {
        let data = try await fetch(base.appendingPathComponent("manifest.json"))
        guard let manifest = try? JSONDecoder().decode(ContentUpdateManifest.self, from: data),
              !manifest.files.isEmpty,
              isValidVersion(manifest.contentVersion)
        else {
            throw UpdateError.badManifest
        }
        // A path may appear once: two entries for one file cannot both be
        // honoured, and the second would silently overwrite the first.
        var seen = Set<String>()
        for file in manifest.files {
            _ = try Self.safePath(file.path)
            guard isValidHash(file.sha256), seen.insert(Self.canonicalKey(file.path)).inserted else {
                throw UpdateError.badManifest
            }
        }
        return manifest
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        // No cookies, no identity: a content fetch must not carry the reader's
        // account or library anywhere.
        request.httpShouldHandleCookies = false
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private func download(_ manifest: ContentUpdateManifest, from base: URL) async throws {
        let staging = VReaderContentStore.directory(for: manifest.contentVersion, staging: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        phase = .downloading(completed: 0, total: manifest.files.count)

        var completed = 0
        for file in manifest.files {
            try Task.checkCancellation()
            let relative = try Self.safePath(file.path)
            let target = staging.appendingPathComponent(relative)

            // Incremental: a file already staged with the right hash is not
            // fetched again, so an interrupted run resumes where it stopped.
            if let onDisk = try? Data(contentsOf: target, options: .mappedIfSafe),
               Self.sha256(onDisk) == file.sha256.lowercased() {
                completed += 1
                phase = .downloading(completed: completed, total: manifest.files.count)
                continue
            }

            // Another installed version may already hold a byte-identical
            // copy: reusing it is what makes this an incremental update rather
            // than a full download of the pack on every release.
            if let donor = Self.donorURL(
                forPath: relative,
                sha256: file.sha256.lowercased(),
                excluding: manifest.contentVersion
            ) {
                try FileManager.default.createDirectory(
                    at: target.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.copyItem(at: donor, to: target)
                completed += 1
                phase = .downloading(completed: completed, total: manifest.files.count)
                continue
            }

            let url = base
                .appendingPathComponent("versions")
                .appendingPathComponent(manifest.contentVersion)
                .appendingPathComponent(relative)
            let data = try await fetch(url)
            guard Self.sha256(data) == file.sha256.lowercased() else {
                throw UpdateError.hashMismatch(file.path)
            }
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: target, options: .atomic)
            completed += 1
            phase = .downloading(completed: completed, total: manifest.files.count)
        }

        phase = .installing
        try await promote(manifest, staging: staging)
    }

    /// Moves a verified staging directory into place without ever destroying a
    /// version that might still be needed. A directory is immutable, so an
    /// existing one that verifies is kept as-is; one that does not verify is
    /// moved aside (never deleted) and replaced.
    private func promote(_ manifest: ContentUpdateManifest, staging: URL) async throws {
        let manager = FileManager.default
        let final = VReaderContentStore.directory(for: manifest.contentVersion, staging: false)
        // The directory being promoted is the one that has to prove itself:
        // files can still have changed since each download verified, and a
        // staging directory can hold more than this run wrote.
        guard await isVerified(manifest, in: staging) else {
            throw UpdateError.unverified(manifest.contentVersion)
        }
        try manager.createDirectory(at: VReaderContentStore.versionsURL, withIntermediateDirectories: true)

        var aside: URL?
        if manager.fileExists(atPath: final.path) {
            if await isVerified(manifest) {
                try? manager.removeItem(at: staging)
                return
            }
            // Move, never delete: the directory may be the one the reader is
            // on. The name gets a counter because a second failed attempt in the
            // same second must not fail on a taken name.
            let stamp = Int(Date().timeIntervalSince1970)
            var moved = VReaderContentStore.versionsURL
                .appendingPathComponent(".unverified-\(manifest.contentVersion)-\(stamp)", isDirectory: true)
            var attempt = 0
            while manager.fileExists(atPath: moved.path), attempt < 20 {
                attempt += 1
                moved = VReaderContentStore.versionsURL
                    .appendingPathComponent(
                        ".unverified-\(manifest.contentVersion)-\(stamp)-\(attempt)",
                        isDirectory: true
                    )
            }
            try manager.moveItem(at: final, to: moved)
            aside = moved
        }
        try manager.moveItem(at: staging, to: final)
        // The directory that gets activated is the one that verifies HERE, not
        // the one that verified in staging a moment ago. This is as close to the
        // write of `state.json` as the file system lets us get.
        guard await isVerified(manifest, in: final) else {
            // A failed publish must not cost the reader the version it is on:
            // take the bad directory away and put the previous one back.
            let stamp = Int(Date().timeIntervalSince1970)
            let broken = VReaderContentStore.versionsURL
                .appendingPathComponent(".broken-\(manifest.contentVersion)-\(stamp)", isDirectory: true)
            do {
                try manager.moveItem(at: final, to: broken)
                if let aside {
                    try manager.moveItem(at: aside, to: final)
                }
            } catch {
                // Even putting the previous version back failed. Point the
                // reader at nothing rather than at a directory that does not
                // verify: it falls back to the shipped bundle, and the next
                // check downloads again. Never a silently broken active.
                VReaderContentStore.deactivate()
                throw UpdateError.rollbackFailed(manifest.contentVersion)
            }
            throw UpdateError.unverified(manifest.contentVersion)
        }
    }

    // MARK: - Verification

    private func isVerified(_ manifest: ContentUpdateManifest, in directory: URL? = nil) async -> Bool {
        let directory = directory
            ?? VReaderContentStore.directory(for: manifest.contentVersion, staging: false)
        // Hashing megabytes belongs off the main actor: the sheet is on screen
        // while this runs.
        return await Task.detached(priority: .userInitiated) {
            (try? Self.verify(manifest, in: directory)) != nil
        }.value
    }

    nonisolated private static func verify(
        _ manifest: ContentUpdateManifest,
        in directory: URL
    ) throws {
        let manager = FileManager.default
        for file in manifest.files {
            let target = directory.appendingPathComponent(try safePath(file.path))
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: target.path, isDirectory: &isDirectory),
                  !isDirectory.boolValue
            else {
                throw UpdateError.missingFile(file.path)
            }
            let data = try Data(contentsOf: target, options: .mappedIfSafe)
            guard sha256(data) == file.sha256.lowercased() else {
                throw UpdateError.hashMismatch(file.path)
            }
        }
    }

    private func isValidVersion(_ version: String) -> Bool {
        !version.isEmpty && version.count <= 64 && version.allSatisfy { ch in
            ch.isASCII && (ch.isLetter || ch.isNumber || ch == "." || ch == "-" || ch == "_")
        }
    }

    private func isValidHash(_ hash: String) -> Bool {
        hash.count == 64 && hash.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// A manifest is remote input: paths must stay inside the version directory
    /// and must name exactly one file. `foo//bar`, a trailing slash and a `.`
    /// segment all resolve to a path another entry could also name, so they are
    /// refused rather than normalized.
    nonisolated private static func safePath(_ path: String) throws -> String {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.hasSuffix("/"),
              !path.contains(".."),
              !path.contains("://"),
              !path.contains("//"),
              !path.contains("\\"),
              !path.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
        else {
            throw UpdateError.unsafePath(path)
        }
        guard !path.split(separator: "/").contains(".") else { throw UpdateError.unsafePath(path) }
        return path
    }

    /// Two manifest entries that differ only by case name one file on APFS.
    nonisolated static func canonicalKey(_ path: String) -> String {
        path.lowercased()
    }

    /// A byte-identical file in another installed version, so a release only
    /// downloads what actually changed.
    nonisolated static func donorURL(forPath path: String, sha256 expected: String, excluding version: String) -> URL? {
        let manager = FileManager.default
        let names = (try? manager.contentsOfDirectory(atPath: VReaderContentStore.versionsURL.path)) ?? []
        for name in names where name != version && !name.hasPrefix(".") {
            let candidate = VReaderContentStore.directory(for: name, staging: false)
                .appendingPathComponent(path)
            guard (try? candidate.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
                  let data = try? Data(contentsOf: candidate, options: .mappedIfSafe),
                  sha256(data) == expected
            else { continue }
            return candidate
        }
        return nil
    }

    /// Published versions only move forward (`YYYYMMDD-N` today, compared piece
    /// by piece so a two-digit counter still sorts after a one-digit one).
    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = candidate.split(separator: "-")
        let rhs = current.split(separator: "-")
        // A missing piece counts as 0, so `20261214-1` is newer than
        // `20261214` and `20261214-2` is older than `20261214-10`.
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : "0"
            let right = index < rhs.count ? rhs[index] : "0"
            if left == right { continue }
            if let x = Int(left), let y = Int(right) { return x > y }
            return left > right
        }
        return false
    }

    nonisolated private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Refuses every HTTP redirect for a content fetch: the pack lives on one fixed
/// HTTPS origin, so a redirect can only be a misconfiguration or an attempt to
/// move the request elsewhere.
private final class ContentUpdateSessionGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
