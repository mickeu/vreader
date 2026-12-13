#if canImport(UIKit)
import UIKit

/// The three actionable regions shared by every reader surface.
/// `Equatable` so the resolution can be asserted directly in unit tests.
enum ReaderTapRegion: Equatable {
    case previous
    case toggleChrome
    case next
}

/// Resolves a tap into the reader's three columns: the left third turns back,
/// the right third turns forward, and the whole centre column toggles the
/// chrome. The column runs the full height on purpose — capping it vertically
/// left a dead band in the middle of the page, and any control that wants that
/// touch should claim it in its own view rather than have the reader swallow
/// it silently.
func readerTapRegion(at point: CGPoint, in bounds: CGRect) -> ReaderTapRegion? {
    guard bounds.width > 0, bounds.height > 0 else { return nil }

    if point.x < bounds.width / 3 { return .previous }
    if point.x > bounds.width * 2 / 3 { return .next }
    return .toggleChrome
}

/// Dispatches a resolved reader command through the existing notification API.
///
/// `isPaged` keeps the legacy scroll-mode contract: a scrolling surface has no
/// page-turn columns at all, so a side tap is inert there and only the centre
/// column toggles the chrome. Paged surfaces get the left/right turn columns.
func postReaderTapRegion(at point: CGPoint, in bounds: CGRect, isPaged: Bool = true) {
    switch readerTapRegion(at: point, in: bounds) {
    case .previous:
        if isPaged {
            NotificationCenter.default.post(name: .readerPreviousPage, object: nil)
        }
    case .toggleChrome:
        // Historical notification name retained for compatibility: this is now
        // emitted by a single tap in the center region, never by a double tap.
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    case .next:
        if isPaged {
            NotificationCenter.default.post(name: .readerNextPage, object: nil)
        }
    case nil:
        break
    }
}

/// A tap recognizer that yields all drags to the reader's native paging and
/// scroll recognizers: any movement past 12 pt fails it, so a drag never ends
/// up reported as a tap.
final class ReaderPagingTapGestureRecognizer: UIGestureRecognizer {
    private static let tapCancellationDistance: CGFloat = 12

    private var startPoint: CGPoint?
    private var isDragging = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible, let touch = touches.first, startPoint == nil else { return }
        startPoint = touch.location(in: view)
        isDragging = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let startPoint else { return }
        let point = touch.location(in: view)
        let moved = max(abs(point.x - startPoint.x), abs(point.y - startPoint.y))

        if moved > Self.tapCancellationDistance {
            isDragging = true
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard !touches.isEmpty else {
            state = .failed
            resetTracking()
            return
        }
        state = isDragging ? .failed : .ended
        resetTracking()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .cancelled
        resetTracking()
    }

    override func reset() {
        super.reset()
        resetTracking()
    }

    private func resetTracking() {
        startPoint = nil
        isDragging = false
    }
}

/// Preserves paging exclusivity while letting a deliberate selection press win.
final class SimultaneousGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        let recognizers = [gestureRecognizer, otherGestureRecognizer]
        let hasTap = recognizers.contains { $0 is ReaderPagingTapGestureRecognizer }
        let hasPan = recognizers.contains { $0 is UIPanGestureRecognizer }
        // A tap and a drag describe incompatible reading intents, so paging
        // must not wait for a tap recognizer that has not failed yet.
        if hasTap && hasPan { return false }
        return true
    }
}
#endif
