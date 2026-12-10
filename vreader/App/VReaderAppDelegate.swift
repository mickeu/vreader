// Purpose: Captures `file://` URLs that iOS delivers before SwiftUI's
// `.onOpenURL` is wired up.
//
// Sharing a book into a *cold* vreader lost the file: the App opened, but the
// URL arrived while the scene was still being built, and SwiftUI's scene-level
// handler dropped it. UIApplication's delegate callback is the only hook that
// is guaranteed to run for a launch-by-file event, so it parks the URL here and
// the library drains the queue once it is ready.

import Foundation
import UIKit

@MainActor
enum PendingFileURLQueue {
    static let didEnqueue = Notification.Name("vreader.pendingFileURL.enqueued")

    private static var pending: [URL] = []

    static func enqueue(_ url: URL) {
        guard url.isFileURL else { return }
        guard !pending.contains(url) else { return }
        pending.append(url)
        NotificationCenter.default.post(name: didEnqueue, object: url)
    }

    /// Returns and clears everything queued so far.
    static func drain() -> [URL] {
        let urls = pending
        pending.removeAll()
        return urls
    }
}

final class VReaderAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if let url = launchOptions?[.url] as? URL {
            MainActor.assumeIsolated { PendingFileURLQueue.enqueue(url) }
        }
        return true
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.isFileURL else { return false }
        MainActor.assumeIsolated { PendingFileURLQueue.enqueue(url) }
        return true
    }
}
