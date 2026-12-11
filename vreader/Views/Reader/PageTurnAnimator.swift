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
        let ticker = FrameTicker(frames: max(frames, 1), ceiling: ceiling, done: done)
        ticker.start()
    }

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
    /// The outgoing state is snapshotted before `change` commits the incoming
    /// page. A second request while that snapshot is present is ignored, which
    /// prevents stacked overlays and out-of-order WebView turns.
    @MainActor static func perform(
        container: UIView,
        animation: PageTurnAnimation,
        direction: Direction,
        waitForRender: @escaping (@escaping () -> Void) -> Void = { $0() },
        change: @escaping () -> Void
    ) {
        liveContainers.add(container)
        let snapshotActive = container.subviews.contains {
            $0.accessibilityIdentifier == "pageTurnSnapshot"
        }
        if snapshotActive {
            // Queue, do not overwrite: a fast tap-tap-tap has to play through
            // every page it asked for. Replacing the pending entry would show
            // page 1 then page 4, skipping the ones in between.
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

        // Reduce Motion collapses every style to an instant swap, curl
        // included. The curl path used to run before this check and animate
        // anyway.
        let animationDuration = duration(for: animation)
        guard animationDuration > 0 else {
            change()
            queueOrRunPending(for: container)
            return
        }

        guard container.bounds.width > 0, container.bounds.height > 0,
              container.subviews.contains(where: { $0.accessibilityIdentifier == "pageTurnSnapshot" }) == false
        else {
            change()
            queueOrRunPending(for: container)
            return
        }
        guard let snapshot = container.snapshotView(afterScreenUpdates: false) else {
            change()
            queueOrRunPending(for: container)
            return
        }
        snapshot.accessibilityIdentifier = "pageTurnSnapshot"
        snapshot.frame = container.bounds
        container.addSubview(snapshot)

        let finish = { @Sendable in
            Task { @MainActor in
                snapshot.removeFromSuperview()
                queueOrRunPending(for: container)
            }
        }

        switch animation {
        case .slide:
            change()
            let width = container.bounds.width
            let sign: CGFloat = direction == .forward ? 1 : -1
            UIView.animate(withDuration: animationDuration, delay: 0, options: .curveEaseInOut) {
                snapshot.transform = CGAffineTransform(translationX: -sign * width, y: 0)
            } completion: { _ in
                snapshot.transform = .identity
                finish()
            }

        case .curl:
            // The system's own curl, applied to the reading container only.
            // Handing the transition to `UIView` this way keeps the top and
            // bottom chrome out of the animation and needs one snapshot, not
            // the two full-screen images the modal page controller required.
            UIView.transition(
                with: container,
                duration: animationDuration,
                // `.beginFromCurrentState` lets a turn that is still running be
                // settled rather than queued a second time; `.allowAnimatedContent`
                // lets UIKit animate the incoming content itself.
                options: [direction == .forward ? .transitionCurlUp : .transitionCurlDown,
                          .beginFromCurrentState, .allowAnimatedContent],
                animations: { change() },
                completion: { _ in finish() }
            )
        }
    }

}
/// Counts display frames for `PageTurnAnimator.waitForFrames` and fires once.
/// Main-actor isolated: it is only ever driven by a main-run-loop display link.
@MainActor
private final class FrameTicker: NSObject {
    private var remaining: Int
    private let ceiling: TimeInterval
    private let done: () -> Void
    private var link: CADisplayLink?
    private var finished = false

    init(frames: Int, ceiling: TimeInterval, done: @escaping () -> Void) {
        self.remaining = frames
        self.ceiling = ceiling
        self.done = done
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
        done()
    }
}
#endif
