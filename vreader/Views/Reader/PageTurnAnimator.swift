// Purpose: Page turn animation types and transition logic.
// Supports none (instant), slide (translate X), and cover (3D transform).
// Respects UIAccessibility.isReduceMotionEnabled.
//
// Key decisions:
// - Enum-based API — no instances, all static methods.
// - Animations are UIView-based (UIView.animate).
// - Reduce motion collapses all animations to instant swap.
// - 300ms duration for slide and cover matches iOS conventions.
//
// @coordinates-with ReaderContainerView.swift, AutoPageTurner.swift

#if canImport(UIKit)
import UIKit

/// Available page turn animation styles.
enum PageTurnAnimation: String, Codable, Sendable, CaseIterable {
    /// Instant swap — no transition ("无动画").
    case none
    /// Both pages translate together ("平移").
    case slide
    /// New page slides over the old one (legacy "翻盖").
    case cover
    /// 3D page curl about the spine — the real book flip ("仿真").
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
        case .none: return 0
        case .slide: return 0.3
        case .cover: return 0.3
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

        // Curl is delegated to the system transition, which needs both pages as
        // images. It also has to capture them in the right order: the outgoing
        // image before the change, the incoming image after — with the covering
        // snapshot hidden so it does not get baked into the second capture.
        if animation == .curl,
           container.bounds.width > 0, container.bounds.height > 0,
           container.subviews.contains(where: { $0.accessibilityIdentifier == "pageTurnSnapshot" }) == false {
            guard let oldImage = image(of: container),
                  let cover = container.snapshotView(afterScreenUpdates: false) else {
                change()
                queueOrRunPending(for: container)
                return
            }
            cover.accessibilityIdentifier = "pageTurnSnapshot"
            cover.frame = container.bounds
            container.addSubview(cover)
            change()

            // Web hosts (EPUB / Foliate) commit their page through JavaScript,
            // so the new pixels do not exist yet when `change()` returns. Those
            // callers pass a `waitForRender` that resumes once the web view has
            // actually painted; the synchronous hosts get the default and are
            // captured immediately.
            let captureAndPresent = { @MainActor in
                cover.isHidden = true
                let newImage = image(of: container)
                cover.isHidden = false

                guard let newImage,
                      SystemPageCurlPresenter.presentCurl(
                          from: oldImage,
                          to: newImage,
                          forward: direction == .forward,
                          in: container,
                          completion: {
                              Task { @MainActor in
                                  cover.removeFromSuperview()
                                  queueOrRunPending(for: container)
                              }
                          }
                      ) else {
                    cover.removeFromSuperview()
                    queueOrRunPending(for: container)
                    return
                }
            }
            waitForRender { Task { @MainActor in captureAndPresent() } }
            return
        }

        guard animation != .none, duration(for: animation) > 0,
              container.bounds.width > 0, container.bounds.height > 0,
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
        change()

        let finish = { @Sendable in
            Task { @MainActor in
                snapshot.removeFromSuperview()
                queueOrRunPending(for: container)
            }
        }
        switch animation {
        case .slide:
            let width = container.bounds.width
            let sign: CGFloat = direction == .forward ? 1 : -1
            UIView.animate(withDuration: duration(for: animation), delay: 0, options: .curveEaseInOut) {
                snapshot.transform = CGAffineTransform(translationX: -sign * width, y: 0)
            } completion: { _ in
                snapshot.transform = .identity
                finish()
            }
        case .curl:
            // Handled at the top of this method.
            finish()
        case .cover:
            // Preserve legacy cover behavior as an outgoing-page reveal.
            let width = container.bounds.width
            let sign: CGFloat = direction == .forward ? 1 : -1
            UIView.animate(withDuration: duration(for: animation), delay: 0, options: .curveEaseInOut) {
                snapshot.transform = CGAffineTransform(translationX: -sign * width, y: 0)
            } completion: { _ in
                snapshot.transform = .identity
                finish()
            }
        case .none:
            change()
        }
    }

    // MARK: - Transition

    /// Perform a page turn transition from one view to another.
    ///
    /// - Parameters:
    ///   - from: The current (outgoing) view.
    ///   - to: The new (incoming) view.
    ///   - animation: The animation style.
    ///   - direction: Forward or backward.
    ///   - reduceMotion: Override for reduce-motion check. Defaults to system setting.
    ///   - completion: Called when the transition finishes.
    @MainActor static func transition(
        from: UIView,
        to: UIView,
        animation: PageTurnAnimation,
        direction: Direction,
        reduceMotion: Bool? = nil,
        completion: @escaping @Sendable () -> Void
    ) {
        let dur = duration(for: animation, reduceMotion: reduceMotion)

        guard dur > 0 else {
            // Instant swap
            from.isHidden = true
            to.isHidden = false
            completion()
            return
        }

        let containerWidth = from.superview?.bounds.width ?? from.bounds.width
        let sign: CGFloat = direction == .forward ? 1 : -1

        switch animation {
        case .none:
            from.isHidden = true
            to.isHidden = false
            completion()

        case .slide:
            // Incoming view starts off-screen
            to.transform = CGAffineTransform(translationX: sign * containerWidth, y: 0)
            to.isHidden = false

            UIView.animate(withDuration: dur, delay: 0, options: .curveEaseInOut) {
                from.transform = CGAffineTransform(translationX: -sign * containerWidth, y: 0)
                to.transform = .identity
            } completion: { _ in
                from.isHidden = true
                from.transform = .identity
                completion()
            }

        case .curl:
            curlTransition(from: from, to: to, direction: direction,
                           duration: dur, completion: completion)

        case .cover:
            // Incoming view slides over outgoing with shadow
            to.transform = CGAffineTransform(translationX: sign * containerWidth, y: 0)
            to.layer.shadowColor = UIColor.black.cgColor
            to.layer.shadowOpacity = 0.3
            to.layer.shadowOffset = CGSize(width: -sign * 4, height: 0)
            to.layer.shadowRadius = 8
            to.isHidden = false

            UIView.animate(withDuration: dur, delay: 0, options: .curveEaseInOut) {
                to.transform = .identity
            } completion: { _ in
                from.isHidden = true
                to.layer.shadowOpacity = 0
                completion()
            }
        }
    }
}
#endif
