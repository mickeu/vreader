// Purpose: Page turn animation types and transition logic.
// Supports slide (translate X) and curl (system page curl).
// Respects UIAccessibility.isReduceMotionEnabled.
//
// Key decisions:
// - Enum-based API — no instances, all static methods.
// - Reduce motion collapses every style to an instant swap.
//
// @coordinates-with ReaderContainerView.swift, AutoPageTurner.swift

#if canImport(UIKit)
import UIKit

/// Available page turn animation styles.
enum PageTurnAnimation: String, Codable, Sendable, CaseIterable {
    /// Both pages translate together ("平移").
    case slide
    /// System page curl about the spine ("仿真").
    case curl
}

/// Performs page turn transitions between views.
@MainActor
enum PageTurnAnimator {

    /// A second page request while a snapshot/curl is active must not mutate
    /// the backing renderer immediately. Keep only the latest request and run
    /// it after cleanup so the visual source and logical target stay aligned.
    /// The values are `@MainActor` closures: they call `perform`, which is
    /// main-actor isolated, so an untyped `() -> Void` would not compile under
    /// Swift 6 complete concurrency.
    private static var pendingChanges: [ObjectIdentifier: [@MainActor () -> Void]] = [:]
    /// Live containers, so a request cannot outlive the view it targets.
    private static var liveContainers = NSHashTable<UIView>.weakObjects()

    /// Drops a container's in-flight request. Call from the container's
    /// teardown so a torn-down reader never runs a stale page turn.
    static func discardPending(for container: UIView) {
        pendingChanges.removeValue(forKey: ObjectIdentifier(container))
        liveContainers.remove(container)
    }

    private static func queueOrRunPending(for container: UIView) {
        let key = ObjectIdentifier(container)
        guard var queue = pendingChanges[key], !queue.isEmpty else { return }
        guard liveContainers.contains(container) else {
            pendingChanges.removeValue(forKey: key)
            return
        }
        let next = queue.removeFirst()
        if queue.isEmpty {
            pendingChanges.removeValue(forKey: key)
        } else {
            pendingChanges[key] = queue
        }
        Task { @MainActor in next() }
    }

    // MARK: - Types

    enum Direction: Sendable, Equatable {
        case forward
        case backward
    }

    /// Calls `done` once the screen has drawn `frames` more frames, or after a
    /// short ceiling if the display never ticks (backgrounded, off-screen).
    ///
    /// Web hosts use this as a paint boundary. A fixed delay is a guess, and
    /// guessing short captures the outgoing page as the incoming one, so the
    /// turn appears to curl a page onto itself.
    @MainActor static func waitForFrames(
        _ frames: Int,
        ceiling: TimeInterval = 0.35,
        then done: @escaping () -> Void
    ) {
        // Held in a static dictionary until it fires: a ticker that only lives
        // in this scope is released the moment it returns, and the page turn
        // would wait forever for a callback that can never arrive.
        let id = UUID()
        let ticker = FrameTicker(
            frames: max(frames, 1),
            ceiling: ceiling,
            onDone: {
                PageTurnAnimator.liveTickers[id] = nil
                done()
            },
            onRelease: {
                PageTurnAnimator.liveTickers[id] = nil
            }
        )
        liveTickers[id] = ticker
        ticker.start()
    }

    /// Frame tickers currently counting, so they outlive the calling scope.
    private static var liveTickers: [UUID: FrameTicker] = [:]

    /// Renders a view into an image for the system curl.
    @MainActor private static func image(of view: UIView) -> UIImage? {
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let renderer = UIGraphicsImageRenderer(bounds: bounds)
        return renderer.image { _ in
            view.drawHierarchy(in: bounds, afterScreenUpdates: true)
        }
    }

    // MARK: - Duration

    /// Returns the animation duration for a given style.
    /// - Parameters:
    ///   - animation: The animation style.
    ///   - reduceMotion: Whether reduce-motion is active. Defaults to system setting.
    /// - Returns: Duration in seconds.
    static func duration(
        for animation: PageTurnAnimation,
        reduceMotion: Bool? = nil
    ) -> TimeInterval {
        let isReduced = reduceMotion ?? UIAccessibility.isReduceMotionEnabled
        if isReduced { return 0 }

        switch animation {
        case .slide: return 0.3
        case .curl: return 0.4
        }
    }

    // MARK: - Container entry point

    /// Changes a single page container using the selected transition.
    ///
    /// Every style animates the **whole sheet**: the window is captured once,
    /// the page content changes underneath, and the turn plays over the full
    /// screen. Sliding or curling only the reading area leaves the top bar
    /// parked while the text moves under it, which reads as a strip of paper
    /// turning inside a window rather than a page turning.
    ///
    /// A second request arriving mid-turn is queued, not dropped: a fast
    /// tap-tap-tap has to play through every page it asked for.
    @MainActor static func perform(
        container: UIView,
        animation: PageTurnAnimation,
        direction: Direction,
        waitForRender: @escaping (@escaping () -> Void) -> Void = { $0() },
        change: @escaping () -> Void
    ) {
        liveContainers.add(container)
        if isTurning(container) {
            let key = ObjectIdentifier(container)
            pendingChanges[key, default: []].append { @MainActor in
                perform(
                    container: container,
                    animation: animation,
                    direction: direction,
                    waitForRender: waitForRender,
                    change: change
                )
            }
            return
        }

        // Reduce Motion collapses every style to an instant swap.
        let animationDuration = duration(for: animation)
        guard animationDuration > 0,
              let window = container.window,
              window.bounds.width > 0, window.bounds.height > 0 else {
            change()
            queueOrRunPending(for: container)
            return
        }

        // Captured before `change()`: the outgoing sheet.
        let outgoing = window.snapshotView(afterScreenUpdates: false)
        let outgoingImage = animation == .curl ? image(of: window) : nil
        change()
        markTurning(container, true)

        let finish = { @Sendable in
            Task { @MainActor in
                outgoing?.removeFromSuperview()
                markTurning(container, false)
                queueOrRunPending(for: container)
            }
        }

        switch animation {
        case .slide:
            guard let outgoing else { finish(); return }
            // Two layers, both full-width sheets:
            //   back  — the *incoming* page composited under a stationary top
            //           bar, so the chrome never moves and the text arrives
            //           beneath it;
            //   front — the outgoing sheet, which travels away.
            // Sliding one layer alone would either carry the chrome off the
            // screen or leave the text crawling under a parked bar, and both
            // read as a window scrolling rather than a page turning.
            let back = UIView(frame: window.bounds)
            back.accessibilityIdentifier = "pageTurnSheetBack"
            back.isUserInteractionEnabled = false
            back.clipsToBounds = true
            if let incoming = window.snapshotView(afterScreenUpdates: true) {
                incoming.frame = window.bounds
                back.addSubview(incoming)
            }
            window.addSubview(back)

            let front = UIView(frame: window.bounds)
            front.accessibilityIdentifier = "pageTurnSheet"
            front.isUserInteractionEnabled = false
            outgoing.frame = window.bounds
            front.addSubview(outgoing)
            window.addSubview(front)

            let width = window.bounds.width
            let sign: CGFloat = direction == .forward ? 1 : -1
            UIView.animate(withDuration: animationDuration, delay: 0, options: .curveEaseInOut) {
                front.transform = CGAffineTransform(translationX: -sign * width, y: 0)
            } completion: { _ in
                front.removeFromSuperview()
                back.removeFromSuperview()
                finish()
            }

        case .curl:
            let capture = { @MainActor in
                guard let oldImage = outgoingImage,
                      let newImage = image(of: window),
                      SystemPageCurlPresenter.presentCurl(
                          from: oldImage,
                          to: newImage,
                          forward: direction == .forward,
                          in: container,
                          paperColor: container.backgroundColor ?? .white,
                          completion: { Task { @MainActor in finish() } }
                      ) else {
                    finish()
                    return
                }
            }
            // Web hosts commit their page through JavaScript, so the pixels do
            // not exist yet when `change()` returns. They pass a `waitForRender`
            // that resumes once two frames have actually been drawn; the
            // synchronous hosts get the default and are captured immediately.
            waitForRender { Task { @MainActor in capture() } }
        }
    }

    // MARK: - In-flight bookkeeping

    /// Containers with a turn on screen. A queued request waits for these; it
    /// is not keyed off "is there a snapshot subview", which stopped being true
    /// once the animation moved to the window.
    private static var turningContainers: Set<ObjectIdentifier> = []

    private static func markTurning(_ container: UIView, _ on: Bool) {
        let key = ObjectIdentifier(container)
        if on { turningContainers.insert(key) } else { turningContainers.remove(key) }
    }

    private static func isTurning(_ container: UIView) -> Bool {
        turningContainers.contains(ObjectIdentifier(container))
    }
}

/// Counts display frames for `PageTurnAnimator.waitForFrames` and fires once.
/// Main-actor isolated: it is only ever driven by a main-run-loop display link.
@MainActor
private final class FrameTicker: NSObject {
    private var remaining: Int
    private let ceiling: TimeInterval
    private var link: CADisplayLink?
    private var finished = false
    private let onDone: () -> Void
    private let onRelease: () -> Void

    init(
        frames: Int,
        ceiling: TimeInterval,
        onDone: @escaping () -> Void,
        onRelease: @escaping () -> Void
    ) {
        self.remaining = frames
        self.ceiling = ceiling
        self.onDone = onDone
        self.onRelease = onRelease
    }

    func start() {
        // A first hop lets the committed page reach the render tree; the link
        // then counts actual draws.
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        // Ceiling: never leave the caller waiting when the display never draws.
        DispatchQueue.main.asyncAfter(deadline: .now() + ceiling) { [weak self] in
            self?.finish()
        }
    }

    @objc private func tick() {
        remaining -= 1
        if remaining <= 0 { finish() }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        link?.invalidate()
        link = nil
        onDone()
    }

    deinit {
        onRelease()
    }
}
#endif
