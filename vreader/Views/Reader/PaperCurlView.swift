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
    private var settleFrom: CGFloat = 0
    private var settleTo: CGFloat = 0
    private var settleStart: CFTimeInterval = 0
    private var settleDuration: CFTimeInterval = 0
    private var settleLink: CADisplayLink?
    private var settleCompletion: (@MainActor () -> Void)?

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
        // Mirrored: bleed-through would read as print showing through paper.
        backLayer.transform = CATransform3DMakeScale(-1, 1, 1)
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
            // Hinge on the edge nearest the fold line.
            strip.anchorPoint = CGPoint(x: direction == .forward ? 0 : 1, y: 0.5)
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
        guard !isSettling else { return }
        geometry(progress: progress, touchY: touchY)
    }

    private func geometry(progress: CGFloat, touchY: CGFloat) {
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
    func settle(
        committed: Bool,
        velocity: CGFloat,
        completion: @escaping @MainActor () -> Void
    ) {
        guard !isSettling else { return }
        isSettling = true

        let start = currentProgress
        let target: CGFloat = committed ? 1 : 0
        let distance = abs(target - start)
        let speed = min(max(abs(velocity), 0), 2_000)
        // A flick lands almost at once; a slow release gets a visible fold so
        // the paper is never seen snapping to its final shape.
        let duration = max(0.10, min(0.26, 0.14 + distance * 0.16 - speed / 24_000))

        settleFrom = start
        settleTo = target
        settleStart = CACurrentMediaTime()
        settleDuration = duration
        settleCompletion = completion

        // The geometry is written with implicit animations disabled, so the
        // settle has to be driven frame by frame: `UIView.animate` would run
        // its closure once and then interpolate nothing.
        let link = CADisplayLink(target: self, selector: #selector(stepSettle(_:)))
        link.add(to: .main, forMode: .common)
        settleLink = link
        PaperCurlView.ongoingSettles.insert(ObjectIdentifier(self))
    }

    @objc private func stepSettle(_ link: CADisplayLink) {
        let elapsed = CACurrentMediaTime() - settleStart
        let fraction = settleDuration > 0 ? min(1, elapsed / settleDuration) : 1
        let eased = 1 - pow(1 - CGFloat(fraction), 2.2)
        geometry(
            progress: settleFrom + (settleTo - settleFrom) * eased,
            touchY: lastTouchY
        )
        guard fraction >= 1 else { return }

        link.invalidate()
        settleLink = nil
        isSettling = false
        PaperCurlView.ongoingSettles.remove(ObjectIdentifier(self))
        let completion = settleCompletion
        settleCompletion = nil
        // Let the committed page hit the screen before the paper disappears:
        // one extra frame costs nothing and removes any chance of the old page
        // flashing through under a finished fold.
        DispatchQueue.main.async { @MainActor [weak self] in
            self?.removeFromSuperview()
            completion?()
        }
    }

    /// Tears down without completing: used when the reader is dismantled
    /// mid-turn, so the link never outlives the view.
    func cancelSettle() {
        settleLink?.invalidate()
        settleLink = nil
        settleCompletion = nil
        isSettling = false
        PaperCurlView.ongoingSettles.remove(ObjectIdentifier(self))
    }

    /// Keeps the view alive while a display link is running against it.
    private static var ongoingSettles = Set<ObjectIdentifier>()

    private func oldPagePath(foldX: CGFloat, top: CGFloat, bottom: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        if direction == .forward {
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: foldX, y: 0))
            path.addQuadCurve(to: CGPoint(x: foldX, y: bounds.height), controlPoint: CGPoint(x: foldX + (top - bottom) * 0.08, y: (top + bottom) / 2))
            path.addLine(to: CGPoint(x: 0, y: bounds.height))
        } else {
            path.move(to: CGPoint(x: foldX, y: 0))
            path.addLine(to: CGPoint(x: bounds.width, y: 0))
            path.addLine(to: CGPoint(x: bounds.width, y: bounds.height))
            path.addQuadCurve(to: CGPoint(x: foldX, y: 0), controlPoint: CGPoint(x: foldX + (bottom - top) * 0.08, y: (top + bottom) / 2))
        }
        path.close()
        return path
    }

    private func backPagePath(start: CGFloat, end: CGFloat, top: CGFloat, bottom: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: start, y: 0))
        path.addLine(to: CGPoint(x: end, y: 0))
        path.addQuadCurve(to: CGPoint(x: end, y: bounds.height), controlPoint: CGPoint(x: end + (top - bottom) * 0.12, y: (top + bottom) / 2))
        path.addLine(to: CGPoint(x: start, y: bounds.height))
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
