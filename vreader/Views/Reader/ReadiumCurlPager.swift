// Purpose: make 「仿真」 apply to a SWIPE in the Readium EPUB reader.
//
// Readium renders pages inside its own paging controller, whose gesture is a
// horizontal pan that slides the next page in. The host's curl overlay only runs
// when a turn arrives as a notification (side taps, auto page turn), so with
// 「仿真」 selected a swipe still slid — the setting had no effect on the gesture
// a reader actually uses.
//
// This takes the pan away while the curl animation is selected in paged layout,
// and posts the same notifications the side taps post. The overlay then
// snapshots, curls and calls `goForward(animated: false)` exactly as it does for
// a tap, so both inputs produce one animation.
//
// Only the PAGING scroll view is silenced (UIKit's queuing scroll view inside the
// page controller). Spine WebViews keep their own pan so long-press text
// selection and drag-to-extend still work.

#if canImport(UIKit)
import UIKit

/// Owns the swipe-to-turn gesture for the Readium paged surface.
///
/// Every member touches UIKit and every call arrives from the representable's
/// main-actor build/update path or from a gesture callback, so no actor hop is
/// involved; it is deliberately not `@MainActor` because the coordinator that
/// owns it is a plain `NSObject`.
final class ReadiumCurlPager: NSObject, UIGestureRecognizerDelegate {

    /// Distance that counts as an intentional turn. Below it the gesture was a
    /// tap that drifted, and the reader did not mean to move.
    private static let threshold: CGFloat = 36

    private weak var surface: UIView?
    private var ownPan: UIPanGestureRecognizer?
    /// Pans this pager turned off, so restoring only touches those.
    private var silenced: [UIPanGestureRecognizer] = []

    /// Idempotent: the representable calls this from build and from every
    /// settings update.
    func apply(to surface: UIView, enabled: Bool) {
        guard enabled else { uninstall(); return }
        guard ownPan == nil || self.surface !== surface else {
            // The page controller creates its scroll carrier lazily: a surface
            // that was already installed can grow one after the first pass, and
            // an un-silenced carrier would slide while we also post a turn.
            // Re-scanning only picks up pans still enabled, so it never doubles
            // an entry.
            silencePagingPans(in: surface)
            return
        }
        uninstall()
        install(on: surface)
    }

    /// Drops the takeover without needing a view (the navigator may already be
    /// gone when the setting changes).
    func disable() {
        uninstall()
    }

    // MARK: - Install

    private func install(on surface: UIView) {
        self.surface = surface
        silencePagingPans(in: surface)
        // Diagnosable from `diag.log`: which view we took over and what we
        // silenced. Without this a "still slides" report cannot be told apart
        // from "the pager never ran".
        DiagLog.write(
            "curl pager: install on \(NSStringFromClass(type(of: surface))) "
                + "silenced=\(silenced.count) "
                + silenced.map { NSStringFromClass(type(of: $0.view ?? UIView())) }.joined(separator: ",")
        )
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        // The paging scroll view is off, so nothing else claims a horizontal
        // drag; adding ours to the root keeps taps and long presses untouched.
        surface.addGestureRecognizer(pan)
        ownPan = pan
    }

    private func uninstall() {
        if let pan = ownPan {
            surface?.removeGestureRecognizer(pan)
            ownPan = nil
        }
        for pan in silenced { pan.isEnabled = true }
        // Readium can rebuild its paging carrier while we hold it: a recognizer
        // that appeared after our scan is not in `silenced`, so restore by
        // scanning the live tree too — otherwise the rebuilt carrier stays off
        // in 「平移」 and the swipe does nothing.
        if let surface { restorePagingPans(in: surface) }
        silenced.removeAll()
        surface = nil
    }

    private func restorePagingPans(in root: UIView) {
        var stack: [UIView] = [root]
        while let view = stack.popLast() {
            if let scroll = view as? UIScrollView, isPagingCarrier(scroll),
               !scroll.panGestureRecognizer.isEnabled {
                scroll.panGestureRecognizer.isEnabled = true
            }
            stack.append(contentsOf: view.subviews)
        }
    }

    /// Walks the tree for the page controller's own scroll view. Class names are
    /// UIKit-internal, so the test is deliberately narrow: WebKit's scroll view
    /// is excluded by name (text selection needs its pan), and a candidate has
    /// to be paging-enabled — that is what a page carrier is, whatever it is
    /// called.
    private func silencePagingPans(in root: UIView) {
        var stack: [UIView] = [root]
        var seen: [String] = []
        while let view = stack.popLast() {
            if let scroll = view as? UIScrollView {
                seen.append("\(NSStringFromClass(type(of: scroll)))(paging=\(scroll.isPagingEnabled))")
                if isPagingCarrier(scroll), scroll.panGestureRecognizer.isEnabled {
                    scroll.panGestureRecognizer.isEnabled = false
                    silenced.append(scroll.panGestureRecognizer)
                }
            }
            stack.append(contentsOf: view.subviews)
        }
        DiagLog.write("curl pager: scan silenced=\(silenced.count) scrolls=\(seen.prefix(6).joined(separator: ","))")
    }

    private func isPagingCarrier(_ scroll: UIScrollView) -> Bool {
        let name = NSStringFromClass(type(of: scroll))
        if name.contains("WK") { return false }
        return name.contains("Queuing") || name.contains("Page") || scroll.isPagingEnabled
    }

    // MARK: - Gesture

    @objc private func handle(_ pan: UIPanGestureRecognizer) {
        guard pan.state == .ended || pan.state == .cancelled else { return }
        let translation = pan.translation(in: pan.view)
        // A mostly-vertical drag belongs to the content, not to the turn.
        guard abs(translation.x) > Self.threshold,
              abs(translation.x) > abs(translation.y)
        else { return }
        let name: Notification.Name = translation.x < 0 ? .readerNextPage : .readerPreviousPage
        DiagLog.write("curl pager: turn dx=\(Int(translation.x)) name=\(name.rawValue)")
        NotificationCenter.default.post(name: name, object: nil)
    }

    /// A drag that is mostly vertical, or a slow drift while the reader is
    /// selecting text, is not a page turn — refuse it before it competes with
    /// the content's own gestures.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: pan.view)
        let horizontal = abs(velocity.x) > abs(velocity.y) * 1.2
        if !horizontal {
            DiagLog.write("curl pager: refused pan vx=\(Int(velocity.x)) vy=\(Int(velocity.y))")
        }
        return horizontal
    }

    /// One finger, one turn: never run alongside the content's own gestures.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        false
    }
}
#endif
