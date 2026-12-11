// Purpose: Keeps an AZW3/MOBI book's WebView (and everything loaded inside it)
// alive across reader entries, so returning to the book shows the page that
// was already rendered instead of loading and paginating the file again.
//
// Key decisions:
// - The WebView is the renderer: foliate-js, the parsed book, the pagination
//   and the DOM all live inside it. Caching only the view model would still
//   cost a full reload, which is exactly what the user should not pay twice.
// - One WebView per book, keyed by `DocumentFingerprint.canonicalKey`, and the
//   same eviction rules as `BookOpenCache`: a book on screen is never dropped,
//   and only memory pressure removes the rest.
// - A detached WebView keeps its content; re-attaching it to a fresh
//   representable restores the page without reloading.
//
// @coordinates-with FoliateViewBridge.swift, BookOpenCache.swift

#if canImport(UIKit)
import Darwin.Mach
import UIKit
import WebKit

/// WebViews kept warm per book, so a re-entry renders immediately.
@MainActor
final class FoliateWebSessionCache {
    static let shared = FoliateWebSessionCache()

    private final class Session {
        let webView: WKWebView
        /// Book title reported by the renderer when it finished opening.
        /// A warm WebView does not fire that event again, so the value has to
        /// travel with the session or the reopening reader shows no title.
        var bookTitle: String?
        /// Last time this book was on screen. Idle sessions are dropped
        /// oldest-first once the cache is over its size budget.
        var lastUsed = Date()

        init(webView: WKWebView) {
            self.webView = webView
        }
    }

    private var sessions: [String: Session] = [:]
    /// The book currently on screen; never evicted.
    private var activeKey: String?
    /// Sessions removed while their book was on screen, released once the
    /// reader leaves them.
    private var deferredRemovals: [String: Session] = [:]
    private var memoryWarningObserver: NSObjectProtocol?

    private init() {
        // Every warm WebView holds a fully parsed book. On a memory warning
        // the idle ones go first; the book on screen stays until it leaves.
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.removeAll(exceptActive: true)
            }
        }
    }

    /// Returns the warm WebView for `key`, or nil when this book has none.
    func webView(for key: String) -> WKWebView? {
        guard let session = sessions[key] else { return nil }
        session.lastUsed = Date()
        // A hit is the only event on a reader who keeps opening cached books,
        // so the budget has to be re-checked here too — waiting for the next
        // store or a memory warning let it sit over budget indefinitely.
        trimForFootprint()
        return session.webView
    }

    /// Stores `webView` for `key`, replacing any previous one.
    func store(_ webView: WKWebView, for key: String) {
        sessions[key] = Session(webView: webView)
        // Two warm pages is the useful number: the current book and the one
        // just left. More than that is memory spent on books nobody reopens.
        trimToCount(Self.maximumSessions)
        trimForFootprint()
    }

    /// A warm WebView costs far more than the file it came from, so the count
    /// is capped independently of the memory budget — but at the same twelve
    /// books the reader cache keeps, so reopening a book you read recently
    /// never reloads it.
    private static let maximumSessions = BookOpenCache.maximumEntries

    private func trimToCount(_ limit: Int) {
        guard sessions.count > limit else { return }
        let candidates = sessions
            .filter { $0.key != activeKey }
            .sorted { $0.value.lastUsed < $1.value.lastUsed }
        var excess = sessions.count - limit
        for (key, session) in candidates where excess > 0 {
            sessions.removeValue(forKey: key)
            Self.dispose(session.webView)
            excess -= 1
        }
    }

    /// Books stay warm without a count limit; the only guard is the process
    /// budget. A parsed WebView costs far more than the file it came from, so
    /// once the process crosses the ceiling the oldest off-screen books are
    /// dropped. The book on screen is never touched.
    private func trimForFootprint() {
        guard processFootprint() > Self.footprintCeiling else { return }
        let candidates = sessions
            .filter { $0.key != activeKey }
            .sorted { $0.value.lastUsed < $1.value.lastUsed }
        for (key, session) in candidates {
            guard processFootprint() > Self.footprintCeiling * 7 / 10 else { break }
            sessions.removeValue(forKey: key)
            Self.dispose(session.webView)
        }
    }

    /// Roughly when the app should start giving back warm books. iOS kills
    /// apps well before the device is full, so waiting for the memory warning
    /// alone is too late.
    private static let footprintCeiling: UInt64 = 350 * 1024 * 1024

    /// Resident bytes for this process, or 0 when unavailable.
    private func processFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return UInt64(info.phys_footprint)
    }

    /// Drops one book's session (its file was deleted).
    ///
    /// A book that is on screen is left alone: its WebView is the one the
    /// reader is displaying, and tearing it out would blank the page the user
    /// is looking at. It leaves the cache now (so it can never be reopened
    /// from cache) and the reader discards it when it goes away.
    func remove(for key: String) {
        guard let session = sessions.removeValue(forKey: key) else { return }
        guard key != activeKey else {
            deferredRemovals[key] = session
            return
        }
        Self.dispose(session.webView)
    }

    /// Drops the session for `key` (book deleted) or for every book but the
    /// one on screen (memory pressure). The WebView is stopped and detached.
    /// Tears a warm page down for good.
    ///
    /// `stopLoading` ends navigation and `removeFromSuperview` drops the view,
    /// but neither empties the document: a WebKit content process can hold the
    /// DOM, images and JS heap for a long time after that. Loading a blank
    /// document is what actually releases the page's memory.
    @MainActor
    private static func dispose(_ webView: WKWebView) {
        webView.stopLoading()
        webView.removeFromSuperview()
        webView.loadHTMLString("<!DOCTYPE html><html><head></head><body></body></html>", baseURL: nil)
    }

    func removeAll(exceptActive: Bool = true) {
        let doomed = sessions.filter { !(exceptActive && $0.key == activeKey) }
        for (key, session) in doomed {
            sessions.removeValue(forKey: key)
            Self.dispose(session.webView)
        }
    }

    /// Marks the book on screen. Its WebView is never evicted, and a book that
    /// was removed while on screen is released once the reader leaves it.
    func setActiveBook(_ key: String?) {
        if let key {
            sessions[key]?.lastUsed = Date()
        }
        if let key, key != activeKey {
            releaseDeferred()
        }
        activeKey = key
    }

    /// Releases WebViews whose book was deleted while it was on screen.
    func releaseDeferred() {
        guard !deferredRemovals.isEmpty else { return }
        let pending = deferredRemovals
        deferredRemovals.removeAll()
        for session in pending.values {
            Self.dispose(session.webView)
        }
    }

    /// Drops a book whose WebView content process died. The object still
    /// exists but cannot render, so keeping it would hand the next entry a
    /// blank page.
    func discardDeadSession(for key: String) {
        if deferredRemovals[key] != nil {
            let session = deferredRemovals.removeValue(forKey: key)
            if let web = session?.webView { Self.dispose(web) }
        }
        guard let session = sessions.removeValue(forKey: key) else { return }
        Self.dispose(session.webView)
    }

    /// Records the title a book reported when it opened, so a warm session can
    /// restore it without waiting for an event that will not fire again.
    func setBookTitle(_ title: String, for key: String) {
        sessions[key]?.bookTitle = title
    }

    /// The title this book reported when it opened, if it is cached.
    func bookTitle(for key: String) -> String? {
        sessions[key]?.bookTitle
    }
}
#endif