// Purpose: page-curl page turn using clipped snapshots and a moving fold shadow.
//
// @coordinates-with: PageTurnAnimator.swift (style enum + dispatch)

#if canImport(UIKit)
import UIKit

extension PageTurnAnimator {
    /// Reveals the already-prepared incoming page beneath a clipped outgoing
    /// snapshot. The moving curved mask edge and fold shadow make the paper
    /// curl visible without changing the reader's page/content update order.
    @MainActor static func curlTransition(
        from: UIView,
        to: UIView,
        direction: Direction,
        duration: TimeInterval,
        completion: @escaping @Sendable () -> Void
    ) {
        let bounds = from.bounds
        guard bounds.width > 0, bounds.height > 0 else {
            from.isHidden = true
            to.isHidden = false
            completion()
            return
        }

        // `to` is the freshly applied page and stays underneath throughout.
        to.isHidden = false
        to.transform = .identity
        from.isHidden = false

        let forward = direction == .forward
        let mask = CAShapeLayer()
        mask.frame = bounds
        mask.fillColor = UIColor.black.cgColor
        mask.path = curlMaskPath(in: bounds, progress: 0, forward: forward).cgPath
        from.layer.mask = mask

        // A narrow gradient tracks the curved fold. It makes the curl apparent
        // even on pages with sparse or uniform content.
        let foldShadow = CAGradientLayer()
        let foldWidth = min(max(bounds.width * 0.16, 28), 72)
        foldShadow.frame = CGRect(x: forward ? -foldWidth : bounds.width,
                                  y: 0, width: foldWidth, height: bounds.height)
        foldShadow.colors = [
            UIColor.black.withAlphaComponent(0.42).cgColor,
            UIColor.black.withAlphaComponent(0.10).cgColor,
            UIColor.black.withAlphaComponent(0.0).cgColor,
        ]
        foldShadow.locations = [0, 0.38, 1]
        foldShadow.startPoint = CGPoint(x: forward ? 1 : 0, y: 0.5)
        foldShadow.endPoint = CGPoint(x: forward ? 0 : 1, y: 0.5)
        from.layer.addSublayer(foldShadow)

        let animationDuration = min(max(duration, 0.35), 0.45)
        let curve = CAMediaTimingFunction(name: .easeInEaseOut)
        let finalPath = curlMaskPath(in: bounds, progress: 1, forward: forward).cgPath

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            from.layer.mask = nil
            foldShadow.removeFromSuperlayer()
            from.layer.transform = CATransform3DIdentity
            from.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            from.isHidden = true
            completion()
        }

        let maskAnimation = CABasicAnimation(keyPath: "path")
        maskAnimation.fromValue = mask.path
        maskAnimation.toValue = finalPath
        maskAnimation.duration = animationDuration
        maskAnimation.timingFunction = curve
        mask.path = finalPath
        mask.add(maskAnimation, forKey: "pageCurlMask")

        let startX = forward ? -foldWidth : bounds.width
        let endX = forward ? bounds.width : -foldWidth
        let shadowAnimation = CABasicAnimation(keyPath: "position.x")
        shadowAnimation.fromValue = startX + foldWidth / 2
        shadowAnimation.toValue = endX + foldWidth / 2
        shadowAnimation.duration = animationDuration
        shadowAnimation.timingFunction = curve
        foldShadow.position.x = endX + foldWidth / 2
        foldShadow.add(shadowAnimation, forKey: "pageCurlFoldShadow")
        CATransaction.commit()
    }

    /// The visible side of the outgoing page. Its advancing edge bows into the
    /// old page, creating a distinct curved peel rather than a straight wipe.
    private static func curlMaskPath(
        in bounds: CGRect,
        progress: CGFloat,
        forward: Bool
    ) -> UIBezierPath {
        let p = min(max(progress, 0), 1)
        let x = forward ? bounds.minX + bounds.width * p : bounds.maxX - bounds.width * p
        let bow = min(bounds.width * 0.10, 40) * sin(.pi * p)
        let path = UIBezierPath()

        if forward {
            path.move(to: CGPoint(x: bounds.minX, y: bounds.minY))
            path.addLine(to: CGPoint(x: x, y: bounds.minY))
            path.addCurve(
                to: CGPoint(x: x, y: bounds.maxY),
                controlPoint1: CGPoint(x: x + bow, y: bounds.height * 0.28),
                controlPoint2: CGPoint(x: x - bow, y: bounds.height * 0.72)
            )
            path.addLine(to: CGPoint(x: bounds.minX, y: bounds.maxY))
        } else {
            path.move(to: CGPoint(x: x, y: bounds.minY))
            path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY))
            path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.maxY))
            path.addLine(to: CGPoint(x: x, y: bounds.maxY))
            path.addCurve(
                to: CGPoint(x: x, y: bounds.minY),
                controlPoint1: CGPoint(x: x - bow, y: bounds.height * 0.72),
                controlPoint2: CGPoint(x: x + bow, y: bounds.height * 0.28)
            )
        }
        path.close()
        return path
    }
}
#endif
