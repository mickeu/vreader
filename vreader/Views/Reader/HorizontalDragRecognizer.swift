// Purpose: a horizontal drag that decides *after* the finger has moved.
//
// The stock `UIPanGestureRecognizer` is asked "should you begin?" the moment
// the touch crosses its slop threshold. At that instant the velocity is often
// still zero, so a direction test there rejects the very gesture it is meant
// to accept — which is why the paged text view could only ever be tapped.
//
// This recogniser stays out of the way until the finger has actually travelled
// far enough for direction to be meaningful. Until then it reports `.possible`
// and lets every built-in text gesture (selection, long press, the scroll
// view's own pan) run untouched. Only a clear horizontal travel takes the
// gesture; anything else fails quietly and the touch stays with the text.

import UIKit

@MainActor
final class HorizontalDragRecognizer: UIGestureRecognizer {

    /// Travel needed before direction is trusted. Close to UIKit's own pan
    /// slop, so a committed drag is claimed at once with no dead zone.
    private let lockDistance: CGFloat = 10
    /// A drag is horizontal when it is at least this much wider than tall.
    private let horizontalBias: CGFloat = 1.6

    private var origin: CGPoint = .zero
    private var latest: CGPoint = .zero
    private var previous: CGPoint = .zero
    private var sampledAt = CACurrentMediaTime()
    /// Horizontal speed in points per second, refreshed on every move.
    private(set) var horizontalVelocity: CGFloat = 0

    /// +1 for a leftward drag (next page), -1 for rightward, 0 before locking.
    private(set) var direction: CGFloat = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = true
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard state == .possible, let location = touches.first?.location(in: view) else {
            return
        }
        origin = location
        latest = location
        previous = location
        sampledAt = CACurrentMediaTime()
        horizontalVelocity = 0
        direction = 0
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let location = touches.first?.location(in: view) else { return }
        previous = latest
        latest = location
        let now = CACurrentMediaTime()
        let elapsed = now - sampledAt
        if elapsed > 0.004 {
            horizontalVelocity = (latest.x - previous.x) / CGFloat(elapsed)
            sampledAt = now
        }

        guard state == .possible else {
            if state == .began { state = .changed }
            return
        }

        let dx = latest.x - origin.x
        let dy = latest.y - origin.y
        guard abs(dx) >= lockDistance || abs(dy) >= lockDistance else { return }

        if abs(dx) > abs(dy) * horizontalBias {
            direction = dx < 0 ? 1 : -1
            state = .began
        } else {
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        switch state {
        case .began, .changed: state = .ended
        case .possible: state = .failed
        default: break
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        switch state {
        case .began, .changed: state = .cancelled
        default: state = .failed
        }
    }

    override func reset() {
        super.reset()
        direction = 0
        horizontalVelocity = 0
        origin = .zero
        latest = .zero
    }

    /// Displacement since the touch began. Only meaningful once the recogniser
    /// has claimed the gesture.
    var translation: CGPoint {
        CGPoint(x: latest.x - origin.x, y: latest.y - origin.y)
    }
}
