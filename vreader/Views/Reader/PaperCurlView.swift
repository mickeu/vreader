// Purpose: Interactive, snapshot-backed paper corner curl for reader drags.
#if canImport(UIKit)
import UIKit

/// A composited paper curl. Its two images are supplied once; `update` only
/// changes masks, transforms and opacity, never captures or lays out content.
@MainActor
final class PaperCurlView: UIView {
    private let oldImage: UIImage
    private let newImage: UIImage
    private let direction: PageTurnAnimator.Direction
    private let stripCount = 8
    private let oldLayer = CALayer()
    private let oldMask = CAShapeLayer()
    private let newLayer = CALayer()
    private let backLayer = CALayer()
    private let backMask = CAShapeLayer()
    private let seamShadow = CAGradientLayer()
    private var strips: [CALayer] = []
    private var lastTouchY: CGFloat = 0
    private var currentProgress: CGFloat = 0
    private var isSettling = false

    init(
        frame: CGRect,
        oldImage: UIImage,
        newImage: UIImage,
        direction: PageTurnAnimator.Direction,
        paperColor: UIColor
    ) {
        self.oldImage = oldImage
        self.newImage = newImage
        self.direction = direction
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.isOpaque = false

        newLayer.contents = newImage.cgImage
        newLayer.contentsGravity = .resize
        newLayer.frame = bounds
        layer.addSublayer(newLayer)

        oldLayer.contents = oldImage.cgImage
        oldLayer.contentsGravity = .resize
        oldLayer.frame = bounds
        oldLayer.mask = oldMask
        layer.addSublayer(oldLayer)

        backLayer.backgroundColor = paperColor.cgColor
        backLayer.contents = oldImage.cgImage
        backLayer.contentsGravity = .resize
        backLayer.opacity = 0.10
        backLayer.mask = backMask
        layer.addSublayer(backLayer)

        seamShadow.colors = [UIColor.black.withAlphaComponent(0.30).cgColor,
                              UIColor.black.withAlphaComponent(0.08).cgColor,
                              UIColor.clear.cgColor]
        seamShadow.locations = [0, 0.45, 1]
        layer.addSublayer(seamShadow)

        let visible = CGFloat(stripCount)
        for index in 0..<stripCount {
            let strip = CALayer()
            strip.contents = oldImage.cgImage
            strip.contentsGravity = .resize
            strip.contentsRect = CGRect(x: CGFloat(index) / visible, y: 0, width: 1 / visible, height: 1)
            strip.anchorPoint = CGPoint(x: direction == .forward ? 1 : 0, y: 0.5)
            strip.opacity = 0
            layer.addSublayer(strip)
            strips.append(strip)
        }
        update(progress: 0, touchY: bounds.midY)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        oldLayer.frame = bounds
        newLayer.frame = bounds
        update(progress: currentProgress, touchY: lastTouchY == 0 ? bounds.midY : lastTouchY)
        CATransaction.commit()
    }

    /// Updates the curl geometry. `touchY` is in this view's coordinate space.
    func update(progress: CGFloat, touchY: CGFloat) {
        guard !isSettling, bounds.width > 0, bounds.height > 0 else { return }
        let p = min(max(progress, 0), 1)
        currentProgress = p
        lastTouchY = min(max(touchY, 0), bounds.height)
        let width = bounds.width
        let height = bounds.height
        let foldX = direction == .forward ? width * (1 - p) : width * p
        let curlWidth = max(1, width * min(0.52, p * 0.72))
        let curlStart = direction == .forward ? foldX : foldX - curlWidth
        let curlEnd = direction == .forward ? min(width, foldX + curlWidth) : foldX
        let top = max(0, lastTouchY - height * (0.15 + 0.12 * p))
        let bottom = min(height, lastTouchY + height * (0.15 + 0.12 * p))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        oldMask.path = oldPagePath(foldX: foldX, top: top, bottom: bottom).cgPath
        backMask.path = backPagePath(start: curlStart, end: curlEnd, top: top, bottom: bottom).cgPath
        backLayer.frame = bounds
        backLayer.opacity = Float(0.04 + p * 0.16)

        let shadowWidth = max(16, width * 0.13)
        seamShadow.frame = CGRect(x: foldX - shadowWidth / 2, y: 0, width: shadowWidth, height: height)
        seamShadow.startPoint = CGPoint(x: direction == .forward ? 0 : 1, y: 0.5)
        seamShadow.endPoint = CGPoint(x: direction == .forward ? 1 : 0, y: 0.5)
        seamShadow.opacity = Float(p)

        let perspective = CATransform3D.makePerspective(-1 / 700)
        let unit = curlWidth / CGFloat(stripCount)
        for index in 0..<stripCount {
            let fraction = (CGFloat(index) + 0.5) / CGFloat(stripCount)
            let bend = sin(fraction * .pi) * p
            let strip = strips[index]
            let sourceIndex = direction == .forward ? CGFloat(stripCount - 1 - index) : CGFloat(index)
            strip.contentsRect = CGRect(x: sourceIndex / CGFloat(stripCount), y: 0, width: 1 / CGFloat(stripCount), height: 1)
            let x = direction == .forward ? foldX + CGFloat(index) * unit : foldX - CGFloat(index + 1) * unit
            strip.frame = CGRect(x: x, y: 0, width: unit + 1, height: height)
            let angle: CGFloat = (direction == .forward ? -1 : 1) * (.pi * 0.72 * bend)
            var transform = perspective
            transform = CATransform3DRotate(transform, angle, 0, 1, 0)
            transform = CATransform3DTranslate(transform, 0, (lastTouchY - height / 2) * 0.08 * bend, 0)
            strip.transform = transform
            strip.opacity = Float(p)
        }
        CATransaction.commit()
    }

    /// Completes the curl or springs it back, then removes this view.
    func settle(committed: Bool, velocity: CGFloat, completion: @escaping @MainActor () -> Void) {
        guard !isSettling else { return }
        isSettling = true
        let start = currentProgress
        let target: CGFloat = committed ? 1 : 0
        let distance = abs(target - start)
        let speed = min(max(abs(velocity), 0), 2_000)
        let duration = max(0.12, min(0.28, 0.16 + distance * 0.18 - speed / 20_000))
        UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.applySettledProgress(target)
        } completion: { _ in
            self.removeFromSuperview()
            completion()
        }
    }

    private func applySettledProgress(_ progress: CGFloat) {
        isSettling = false
        update(progress: progress, touchY: lastTouchY)
        isSettling = true
    }

    private func oldPagePath(foldX: CGFloat, top: CGFloat, bottom: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        if direction == .forward {
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: foldX, y: 0))
            path.addQuadCurve(to: CGPoint(x: foldX, y: height), controlPoint: CGPoint(x: foldX + (top - bottom) * 0.08, y: (top + bottom) / 2))
            path.addLine(to: CGPoint(x: 0, y: height))
        } else {
            path.move(to: CGPoint(x: foldX, y: 0))
            path.addLine(to: CGPoint(x: bounds.width, y: 0))
            path.addLine(to: CGPoint(x: bounds.width, y: height))
            path.addQuadCurve(to: CGPoint(x: foldX, y: 0), controlPoint: CGPoint(x: foldX + (bottom - top) * 0.08, y: (top + bottom) / 2))
        }
        path.close()
        return path
    }

    private func backPagePath(start: CGFloat, end: CGFloat, top: CGFloat, bottom: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: start, y: 0))
        path.addLine(to: CGPoint(x: end, y: 0))
        path.addQuadCurve(to: CGPoint(x: end, y: height), controlPoint: CGPoint(x: end + (top - bottom) * 0.12, y: (top + bottom) / 2))
        path.addLine(to: CGPoint(x: start, y: height))
        path.close()
        return path
    }
}

private extension CATransform3D {
    static func makePerspective(_ m34: CGFloat) -> CATransform3D {
        var transform = CATransform3DIdentity
        transform.m34 = m34
        return transform
    }
}
#endif
