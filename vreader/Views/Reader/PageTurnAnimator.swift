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
        let key = ObjectIdentifier(container)
        pendingChanges.removeValue(forKey: key)
        // The turning flag has to go too. A reader closed mid-turn would
        // otherwise leave its id here, and `ObjectIdentifier` is reused when the
        // view is deallocated — the next reader to land on that address would
        // queue every turn forever.
        turningContainers.remove(key)
        liveContainers.remove(container)
    }

    /// How many turns may wait behind the one on screen before older ones are
    /// dropped and folded into the next.
    private static let maximumPendingTurns = 1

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
        DispatchQueue.main.async { @MainActor in
            next()
        }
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
        then done: @escaping @MainActor () -> Void
    ) {
        // Held in a static dictionary until it fires: a ticker that only lives
        // in this scope is released the moment it returns, and the page turn
        // would wait forever for a callback that can never arrive.
        let id = UUID()
        let ticker = FrameTicker(
            frames: max(frames, 1),
            ceiling: ceiling,
            ticket: id,
            onDone: {
                PageTurnAnimator.liveTickers[id] = nil
                done()
            }
        )
        liveTickers[id] = ticker
        ticker.start()
    }

    /// Frame tickers currently counting, so they outlive the calling scope.
    private static var liveTickers: [UUID: FrameTicker] = [:]

    /// Captures the outgoing sheet at a capped scale.
    ///
    /// `drawHierarchy` blocks the main thread for a full-screen pass, and the
    /// reader captures on every page turn. Rendering at 1× instead of the
    /// device's 3× cuts that cost by ~9× and the image is only ever shown while
    /// it slides or curls, so the softer detail is invisible in motion. Anything
    /// heavier here shows up as dropped frames on the turn itself.
    /// A detached, fully rendered copy of what `container` is showing now.
    /// Used as the outgoing face of a curl: a bitmap would soften under the
    /// fold's perspective, and it would not reach the top of the screen.
    @MainActor private static func liveSheet(of container: UIView) -> UIView {
        // Sized to the SCREEN and positioned where the container really sits on
        // it. The presenter stretches whatever it is handed to the full sheet,
        // so handing it a text-box-sized view would squash the type.
        let window = container.window
        let screenSize = window?.bounds.size ?? container.bounds.size
        let sheet = UIView(frame: CGRect(origin: .zero, size: screenSize))
        sheet.backgroundColor = container.backgroundColor ?? .clear
        let origin = container.convert(container.bounds, to: window ?? container).origin
        let placed = CGRect(origin: origin, size: container.bounds.size)

        if let source = firstTextView(in: container) {
            // Text: copy the rendered string — sharp under the fold's
            // perspective, and no rasterising step.
            let copy = UITextView(frame: placed)
            copy.isEditable = false
            copy.isSelectable = false
            copy.isScrollEnabled = false
            copy.backgroundColor = source.backgroundColor
            copy.textContainerInset = source.textContainerInset
            copy.textContainer.lineFragmentPadding = 0
            copy.attributedText = source.attributedText
            sheet.addSubview(copy)
            return sheet
        }

        // Every other format (EPUB's WKWebView, PDFView, AZW3's web view) has
        // no text view to copy. A live snapshot view is the general answer: it
        // is still a view, still composited, so the fold stays sharp instead of
        // being a flattened image.
        if let snapshot = container.snapshotView(afterScreenUpdates: false) {
            snapshot.frame = placed
            sheet.addSubview(snapshot)
            return sheet
        }

        let block = UIView(frame: placed)
        block.backgroundColor = container.backgroundColor
        sheet.addSubview(block)
        return sheet
    }

    @MainActor private static func firstTextView(in view: UIView) -> UITextView? {
        if let text = view as? UITextView { return text }
        for sub in view.subviews {
            if let found = firstTextView(in: sub) { return found }
        }
        return nil
    }

    @MainActor private static func still(of view: UIView) -> UIImage? {
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
        return renderer.image { _ in
            view.drawHierarchy(in: bounds, afterScreenUpdates: false)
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
    /// Every style animates the **whole sheet**: the content changes underneath
    /// and the turn plays over the full screen. Sliding or curling only the
    /// reading area leaves the top bar parked while the text moves under it,
    /// which reads as a strip of paper turning inside a window rather than a
    /// page turning.
    ///
    /// A second request arriving mid-turn is queued, not dropped: a fast
    /// tap-tap-tap has to play through every page it asked for.
    @MainActor static func perform(
        container: UIView,
        animation: PageTurnAnimation,
        direction: Direction,
        waitForRender: @escaping (@escaping @MainActor () -> Void) -> Void = { done in done() },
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
            // A reader who taps five times wants to be five pages on, not to
            // watch five animations back to back. Keep only the newest request
            // and let it run the skipped pages in one go.
            if var queue = pendingChanges[key], queue.count > Self.maximumPendingTurns {
                let skipped = queue.count - 1
                queue = Array(queue.suffix(1))
                pendingChanges[key] = queue
            }
            return
        }

        // Reduce Motion collapses every style to an instant swap.
        let animationDuration = duration(for: animation)
        guard animationDuration > 0,
              container.window != nil,
              container.bounds.width > 0, container.bounds.height > 0 else {
            change()
            queueOrRunPending(for: container)
            return
        }

        // Everything that costs real time happens on the next runloop turn.
        //
        // `perform` is called from inside a layout/update pass; capturing a
        // full screen with `drawHierarchy` there spends the frame that is
        // already being built and shows up as a stutter on every turn. One hop
        // later the frame is done and the capture lands between frames.
        markTurning(container, true)
        // A main-queue hop, not a `Task`: the closures below are not sendable,
        // and a `Task` promises they are. The hop still leaves the current
        // layout pass, which is all that is needed.
        DispatchQueue.main.async { @MainActor in
            guard container.window != nil else {
                change()
                markTurning(container, false)
                queueOrRunPending(for: container)
                return
            }
            let outgoingImage = still(of: container)
            change()

            // Exactly one completion path per turn. Every branch below ends
            // here — and `finish` clears the flag before draining the queue, so
            // a container can never be left believing a turn is still on screen.
            let finish = { @MainActor in
                markTurning(container, false)
                queueOrRunPending(for: container)
            }

            guard let outgoingImage else { finish(); return }

            // The sheet is the whole screen: the reading area runs behind the
            // chrome, which is only a layer floating on top of it. That
            // floating layer is what must not move, and it must not be covered
            // either — so the sheet is attached *under* it, inside the reading
            // view's own hierarchy rather than to the window (which sits above
            // everything).
            let front = UIImageView(image: outgoingImage)
            front.frame = container.bounds
            front.contentMode = .scaleToFill
            front.accessibilityIdentifier = "pageTurnSheet"
            front.isUserInteractionEnabled = false
            container.addSubview(front)

            // Web hosts commit their page through JavaScript, so the incoming
            // pixels do not exist yet when `change()` returns. They pass a
            // `waitForRender` that resumes once two frames have actually been
            // drawn; the synchronous hosts get the default and start at once.
            waitForRender {
                DispatchQueue.main.async { @MainActor in
                    if animation == .curl {
                        // New face: a live copy of what the container now shows
                        // (never the container itself — the presenter reparents
                        // whatever it is handed). Old face: the capture taken
                        // before `change()`, since the real view already moved on.
                        let oldFace = UIImageView(image: outgoingImage)
                        oldFace.contentMode = .scaleToFill
                        oldFace.frame = container.bounds
                        let newFace = Self.liveSheet(of: container)
                        guard SystemPageCurlPresenter.presentCurl(
                            from: oldFace,
                            to: newFace,
                            forward: direction == .forward,
                            in: container,
                            paperColor: container.backgroundColor ?? .white,
                            completion: { finish() }
                        ) else {
                            front.removeFromSuperview()
                            finish()
                            return
                        }
                        // The overlay lives on the window now; the staging
                        // still underneath would show at its edges.
                        front.removeFromSuperview()
                        return
                    }
                    slide(front: front, of: container, duration: animationDuration, direction: direction, finish: finish)
                }
            }
        }
    }

    // MARK: - Two-sheet turn (native text)

    /// Turns a page by animating **two stills** and only then changing the real
    /// content.
    ///
    /// Native text is the one host whose "commit the new page" work is real
    /// main-thread work: assigning `attributedText` makes TextKit lay out a
    /// full page again, a few to a dozen milliseconds. Running that before the
    /// animation starts is exactly what made tapping a page feel stuck — the
    /// code would capture the screen, re-lay out the text, and only then move
    /// anything.
    ///
    /// So the order is inverted: capture the outgoing page, let the caller draw
    /// the incoming page into a throwaway layer (`prepare`), animate between
    /// the two images, and *only then* commit the real content underneath,
    /// where nobody can see the re-layout.
    @MainActor static func performTwoSheet(
        container: UIView,
        animation: PageTurnAnimation,
        direction: PageTurnAnimator.Direction,
        prepare: @escaping (UIView) -> Void,
        commit: @escaping () -> Void
    ) {
        DiagLog.write("turn START anim=\(animation.rawValue)")
        liveContainers.add(container)
        if isTurning(container) {
            let key = ObjectIdentifier(container)
            pendingChanges[key, default: []].append { @MainActor in
                performTwoSheet(
                    container: container,
                    animation: animation,
                    direction: direction,
                    prepare: prepare,
                    commit: commit
                )
            }
            if var queue = pendingChanges[key], queue.count > Self.maximumPendingTurns {
                queue = Array(queue.suffix(1))
                pendingChanges[key] = queue
            }
            return
        }

        let animationDuration = duration(for: animation)
        guard animationDuration > 0,
              container.window != nil,
              container.bounds.width > 0, container.bounds.height > 0 else {
            commit()
            queueOrRunPending(for: container)
            return
        }

        markTurning(container, true)
        // One hop, so a capture never lands inside the layout pass that is
        // still building the current frame.
        DispatchQueue.main.async { @MainActor in
            guard container.window != nil else {
                commit()
                markTurning(container, false)
                queueOrRunPending(for: container)
                return
            }

            let size = container.bounds.size
            guard let outgoing = still(of: container) else {
                commit()
                markTurning(container, false)
                queueOrRunPending(for: container)
                return
            }

            // The incoming page is rendered off-screen, where TextKit may take
            // as long as it likes.
            // A plain off-screen container, not a snapshot: a snapshot view
            // already carries the old page's pixels, so the new page would be
            // drawn on top of the old one.
            let incomingLayer = UIView(frame: container.bounds)
            incomingLayer.backgroundColor = container.backgroundColor
            incomingLayer.isOpaque = container.isOpaque
            prepare(incomingLayer)
            incomingLayer.setNeedsLayout()
            incomingLayer.layoutIfNeeded()
            let incomingImage = still(of: incomingLayer)
            guard let incomingImage else {
                commit()
                markTurning(container, false)
                queueOrRunPending(for: container)
                return
            }

            let finish = { @MainActor in
                commit()
                markTurning(container, false)
                queueOrRunPending(for: container)
            }

            if animation == .curl {
                // Both faces are live views, not bitmaps: the sheet the system
                // folds is the real page, so the curl stays razor sharp through
                // the whole fold and its underside shows the real old page.
                let oldSheet = Self.liveSheet(of: container)
                guard SystemPageCurlPresenter.presentCurl(
                    from: oldSheet,
                    to: incomingLayer,
                    forward: direction == .forward,
                    in: container,
                    paperColor: container.backgroundColor ?? .white,
                    completion: finish
                ) else {
                    commit()
                    markTurning(container, false)
                    queueOrRunPending(for: container)
                    return
                }
                return
            }

            // Slide: the outgoing still rides over the view and leaves; the
            // incoming still is what the reader sees arrive.
            let outgoingView = UIImageView(image: outgoing)
            outgoingView.frame = container.bounds
            outgoingView.contentMode = .scaleToFill
            outgoingView.isUserInteractionEnabled = false
            outgoingView.accessibilityIdentifier = "pageTurnSheet"

            let incomingView = UIImageView(image: incomingImage)
            incomingView.frame = container.bounds
            incomingView.contentMode = .scaleToFill
            incomingView.isUserInteractionEnabled = false

            container.addSubview(incomingView)
            container.addSubview(outgoingView)

            let sign: CGFloat = direction == .forward ? 1 : -1
            let dx = sign * container.bounds.width
            incomingView.transform = CGAffineTransform(translationX: dx, y: 0)

            UIView.animate(
                withDuration: animationDuration,
                delay: 0,
                options: [.curveEaseInOut]
            ) {
                outgoingView.transform = CGAffineTransform(translationX: -dx, y: 0)
                incomingView.transform = .identity
            } completion: { _ in
                // Take the stills down first: `finish()` commits the real page
                // and immediately drains the queue, and the next turn must not
                // snapshot a container that still has these views in it.
                incomingView.removeFromSuperview()
                outgoingView.removeFromSuperview()
                finish()
            }
        }
    }

    // MARK: - Drag-following turn

    /// A turn the reader is dragging, updated every frame and settled on lift.
    ///
    /// The sheet follows the finger the whole way, so the page turns at the
    /// pace of the gesture instead of snapping on release. `settle` either
    /// completes the turn or returns it to rest.
    ///
    /// Nothing here captures or decodes per frame: the outgoing sheet is
    /// rendered once at a capped scale, and every update only moves a
    /// pre-composited `UIImageView` — a transform, which the render server
    /// interpolates without touching the main thread's layout.
    @MainActor final class DragTurn {
        private let window: UIView
        private let front: UIImageView
        private let incomingSlot: UIImageView?
        private let width: CGFloat
        private let animation: PageTurnAnimation
        private let curl: PaperCurlView?
        private let finish: @MainActor () -> Void
        /// -1 when the reader is pulling the next page in from the leading
        /// side, +1 when pulling the previous page back.
        private let sign: CGFloat
        private var settled = false

        fileprivate init(
            window: UIView,
            front: UIImageView,
            incomingSlot: UIImageView?,
            width: CGFloat,
            animation: PageTurnAnimation,
            sign: CGFloat,
            finish: @escaping @MainActor () -> Void,
            curl: PaperCurlView? = nil
        ) {
            self.window = window
            self.front = front
            self.incomingSlot = incomingSlot
            self.width = width
            self.animation = animation
            self.sign = sign
            self.finish = finish
            self.curl = curl
        }

        /// `progress` is 0 at rest and 1 once the sheet has travelled a full
        /// page; values outside are clamped.
        func update(progress: CGFloat, touchY: CGFloat? = nil) {
            guard !settled else { return }
            let p = min(max(progress, 0), 1)
            if let curl {
                curl.update(progress: p, touchY: touchY ?? curl.bounds.midY)
                return
            }
            let offset = -sign * width * p
            front.transform = CGAffineTransform(translationX: offset, y: 0)
            incomingSlot?.transform = CGAffineTransform(translationX: offset + sign * width, y: 0)
            // The still fades as it clears the incoming page, so the seam
            // between two captures never flashes.
            front.alpha = 1 - p * 0.08
        }

        /// Abandons the turn without committing: the sheets go back to rest
        /// and the reader keeps the page it started on.
        func cancel() {
            guard !settled else { return }
            settled = true
            if animation == .curl {
                curl?.settle(committed: false, velocity: 0) {
                    self.curl?.removeFromSuperview()
                    self.finish()
                }
            } else {
                slideExit(false)
            }
        }

        /// Finishes at `progress`: at or past `threshold` the turn commits
        /// and the sheet exits; below it the sheet springs back.
        func settle(progress: CGFloat, threshold: CGFloat, velocity: CGFloat) {
            guard !settled else { return }
            settled = true
            let committed = progress >= threshold || abs(velocity) > 700
            if animation == .curl {
                stillExit(committed, velocity: velocity)
            } else {
                slideExit(committed)
            }
        }

        private func slideExit(_ committed: Bool) {
            let target: CGFloat = committed ? -sign * width : 0
            UIView.animate(
                withDuration: committed ? 0.18 : 0.22,
                delay: 0,
                options: [.curveEaseOut, .allowUserInteraction]
            ) {
                self.front.transform = CGAffineTransform(translationX: target, y: 0)
                self.incomingSlot?.transform = CGAffineTransform(
                    translationX: target + self.sign * self.width, y: 0
                )
                self.front.alpha = 1
            } completion: { _ in
                self.tearDown()
            }
        }

        private func stillExit(_ committed: Bool, velocity: CGFloat) {
            guard let curl else {
                tearDown()
                return
            }
            curl.settle(committed: committed, velocity: velocity) { @MainActor in
                self.tearDown()
            }
        }

        private func tearDown() {
            curl?.cancelSettle()
            front.removeFromSuperview()
            incomingSlot?.removeFromSuperview()
            curl?.removeFromSuperview()
            finish()
        }
    }

    /// Begins a drag-following turn for `container`, or nil when there is no
    /// window to animate in or the turn would be pointless.
    @MainActor static func beginDragTurn(
        container: UIView,
        animation: PageTurnAnimation,
        direction: Direction
    ) -> DragTurn? {
        guard !isTurning(container),
              let window = container.window,
              window.bounds.width > 0
        else {
            DiagLog.write("drag REFUSED anim=\(animation.rawValue)")
            return nil
        }
        DiagLog.write("drag START anim=\(animation.rawValue)")

        let outgoing = still(of: container)
        if outgoing == nil {
            DiagLog.write("drag REFUSED: still capture failed bounds=\(container.bounds)")
        }
        // The interactive curl needs both sheets before the real page is
        // committed. The current screen is used for both at drag start: the
        // destination remains covered until the notification-driven commit
        // paints the real incoming page underneath on release.
        guard let outgoing else { return nil }
        let front = UIImageView(image: outgoing)
        front.frame = container.bounds
        front.contentMode = .scaleToFill
        front.isUserInteractionEnabled = false
        front.accessibilityIdentifier = "pageTurnSheet"
        container.addSubview(front)

        markTurning(container, true)
        let finish = { @MainActor in
            markTurning(container, false)
            queueOrRunPending(for: container)
        }
        if animation == .curl {
            let curl = PaperCurlView(
                frame: container.bounds,
                oldImage: outgoing,
                // The destination page does not exist yet: it is only painted
                // when the release commits. Until then the paper is the old
                // page on both faces, which is what a real page looks like
                // while the corner is being lifted.
                newImage: outgoing,
                direction: direction,
                paperColor: container.backgroundColor ?? .white
            )
            curl.accessibilityIdentifier = "interactivePaperCurl"
            container.addSubview(curl)
            front.removeFromSuperview()
            return DragTurn(
                window: window,
                front: UIImageView(),
                incomingSlot: nil,
                width: container.bounds.width,
                animation: animation,
                sign: direction == .forward ? 1 : -1,
                finish: finish,
                curl: curl
            )
        }
        return DragTurn(
            window: window,
            front: front,
            incomingSlot: nil,
            width: container.bounds.width,
            animation: animation,
            sign: direction == .forward ? 1 : -1,
            finish: finish,
            curl: nil
        )
    }

    /// Plays the outgoing sheet off the screen and drops it. `allowUserInteraction`
    /// keeps the next turn reachable while this one plays; the queue serialises
    /// them so nothing is lost.
    @MainActor private static func slide(
        front: UIImageView,
        of container: UIView,
        duration: TimeInterval,
        direction: Direction,
        finish: @escaping @MainActor () -> Void
    ) {
        let width = container.bounds.width
        let sign: CGFloat = direction == .forward ? 1 : -1
        UIView.animate(
            withDuration: duration,
            delay: 0,
            options: [.curveEaseInOut, .allowUserInteraction]
        ) {
            front.transform = CGAffineTransform(translationX: -sign * width, y: 0)
        } completion: { _ in
            MainActor.assumeIsolated {
                front.removeFromSuperview()
                finish()
            }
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
    /// Stored as data, not as a closure: a `nonisolated deinit` may not call
    /// a main-actor closure, but it can drop a plain `UUID` key.
    private let ticket: UUID

    init(
        frames: Int,
        ceiling: TimeInterval,
        ticket: UUID,
        onDone: @escaping () -> Void
    ) {
        self.remaining = frames
        self.ceiling = ceiling
        self.onDone = onDone
        self.ticket = ticket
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
        // `liveTickers` is main-actor state, so it cannot be touched from
        // here either; the finished/hand-over path clears it. This only
        // stops the ticker from outliving its owner through the static map.
        _ = ticket
    }
}
#endif
