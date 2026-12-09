// Purpose: page-curl page turn — the real book-flip feel (like Apple Books).
// Replaces cover's flat slide with a 3D rotation about the spine edge plus a
// sheen that darkens as the page lifts.
//
// @coordinates-with: PageTurnAnimator.swift (style enum + dispatch)

#if canImport(UIKit)
import UIKit

extension PageTurnAnimator {
    /// Curl: the outgoing page rotates about its trailing edge (forward) or
    /// leading edge (backward) on the y-axis, with the incoming page revealed
    /// underneath. Perspective is applied through the layer's
    /// `sublayerTransform` so the rotation reads as paper, not a flat wipe.
    @MainActor static func curlTransition(
        from: UIView,
        to: UIView,
        direction: Direction,
        duration: TimeInterval,
        completion: @escaping @Sendable () -> Void
    ) {
        let width = from.superview?.bounds.width ?? from.bounds.width
        guard width > 0 else {
            from.isHidden = true
            to.isHidden = false
            completion()
            return
        }

        // Incoming page sits still underneath.
        to.isHidden = false
        to.transform = .identity

        // Perspective on the container makes the rotation read as depth.
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 900.0
        from.superview?.layer.sublayerTransform = perspective

        // Pivot about the spine edge: forward -> trailing edge, backward -> leading.
        let forward = direction == .forward
        let pivotX = forward ? 1.0 : 0.0
        from.layer.anchorPoint = CGPoint(x: pivotX, y: 0.5)
        from.layer.position = CGPoint(x: forward ? width : 0, y: from.frame.midY)

        // Sheen: a gradient that deepens as the page curves away.
        let sheen = CAGradientLayer()
        sheen.frame = from.bounds
        sheen.colors = [UIColor.black.withAlphaComponent(0.0).cgColor,
                        UIColor.black.withAlphaComponent(0.45).cgColor]
        let darkAt = forward ? CGPoint(x: 0.0, y: 0.5) : CGPoint(x: 1.0, y: 0.5)
        let lightAt = forward ? CGPoint(x: 1.0, y: 0.5) : CGPoint(x: 0.0, y: 0.5)
        sheen.startPoint = lightAt
        sheen.endPoint = darkAt
        sheen.opacity = 0
        from.layer.addSublayer(sheen)

        let angle = forward ? -CGFloat.pi / 2 : CGFloat.pi / 2
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            from.isHidden = true
            from.layer.transform = CATransform3DIdentity
            from.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            from.layer.position = CGPoint(x: from.frame.midX, y: from.frame.midY)
            sheen.removeFromSuperlayer()
            from.superview?.layer.sublayerTransform = CATransform3DIdentity
            completion()
        }
        let anim = CABasicAnimation(keyPath: "transform.rotation.y")
        anim.fromValue = 0
        anim.toValue = angle
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        from.layer.transform = CATransform3DMakeRotation(angle, 0, 1, 0)
        from.layer.add(anim, forKey: "curl")

        let sheenAnim = CABasicAnimation(keyPath: "opacity")
        sheenAnim.fromValue = 0
        sheenAnim.toValue = 1
        sheenAnim.duration = duration
        sheenAnim.timingFunction = CAMediaTimingFunction(name: .easeIn)
        sheen.opacity = 1
        sheen.add(sheenAnim, forKey: "sheen")
        CATransaction.commit()
    }
}
#endif
