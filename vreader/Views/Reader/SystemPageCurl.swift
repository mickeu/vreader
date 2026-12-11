// Purpose: the "仿真" page turn, done with the system's own curl.
//
// UIKit's `UIPageViewController` page-curl style is the exact animation Apple
// Books uses — real corner curl, real shadow, real paper fold. Reproducing it
// by hand with masks always reads as "a strip being wiped", so we hand the
// transition to the system instead: snapshot the outgoing page, commit the new
// content, snapshot the incoming page, then let `UIPageViewController` animate
// between those two images. The real content underneath is already the new
// page, so dismissing the overlay completes the turn with no flicker.
//
// Three details decide whether a curl happens at all, and all three were wrong
// before this file was rewritten:
//
// 1. The data source must agree with the direction. `setViewControllers` only
//    curls when the entering page has a neighbour on the side it comes from.
//    With the neighbour missing UIKit silently cross-fades — the page changes
//    with no curl, which reads as "仿真翻页不生效".
// 2. A single-sided page controller must use `spineLocation: .min`. `.mid` is
//    the two-page spread, and with `isDoubleSided == false` UIKit overrides it,
//    flattening the fold.
// 3. The presenting controller has to be opaque. The overlay owns both page
//    images; letting the window show through turns the curled underside into
//    the already-committed new page instead of the old one.

#if canImport(UIKit)
import UIKit

/// Hosts the system curl between two page images.
///
/// Main-actor isolated as a type, not just where it happens to be called from:
/// the deadline closures capture `self` weakly into a `@Sendable` block, and a
/// plain `NSObject` subclass is not sendable — under strict concurrency that is
/// a compile error, and every member here touches UIKit anyway.
@MainActor
final class SystemPageCurlPresenter: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    private final class Page: UIViewController {
        let image: UIImage

        init(image: UIImage) {
            self.image = image
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

        override func viewDidLoad() {
            super.viewDidLoad()
            let imageView = UIImageView(image: image)
            // The snapshot is taken at the container's own size, so it must
            // neither be cropped nor letterboxed inside the curl page.
            imageView.contentMode = .scaleToFill
            imageView.clipsToBounds = true
            imageView.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(imageView)
            NSLayoutConstraint.activate([
                imageView.topAnchor.constraint(equalTo: view.topAnchor),
                imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
        }
    }

    private let oldPage: Page
    private let newPage: Page
    private let forward: Bool
    private let completion: () -> Void
    private var pageController: UIPageViewController?
    private weak var presenterHost: UIViewController?
    private var finished = false
    /// Colour shown behind the fold. Clear paper is a hole in the page; the
    /// reader's own background keeps it looking like one sheet.
    private let gutterColor: UIColor
    /// Pending timeout for whichever UIKit callback is currently awaited, so
    /// a skipped callback cannot strand this presenter.
    private var deadline: DispatchWorkItem?
    /// Set by the first teardown request; later ones are duplicates.
    private var isTearingDown = false
    /// Keeps the presenter alive for the duration of the animation; UIKit does
    /// not retain a page controller's delegate chain beyond its own lifetime.
    private static var active: [SystemPageCurlPresenter] = []

    private init(old: Page, new: Page, forward: Bool, gutterColor: UIColor, completion: @escaping () -> Void) {
        self.oldPage = old
        self.newPage = new
        self.forward = forward
        self.gutterColor = gutterColor
        self.completion = completion
    }

    /// Runs the curl from `from` to `to` inside `container`'s window.
    /// - Returns: false when no presenter is available and the caller should
    ///   just switch pages without animation.
    @MainActor
    @discardableResult
    static func presentCurl(
        from oldImage: UIImage,
        to newImage: UIImage,
        forward: Bool,
        in container: UIView,
        completion: @escaping () -> Void
    ) -> Bool {
        guard let host = container.topMostViewController,
              !host.isBeingPresented,
              !host.isBeingDismissed,
              host.presentedViewController == nil else { return false }

        let presenter = SystemPageCurlPresenter(
            old: Page(image: oldImage),
            new: Page(image: newImage),
            forward: forward,
            gutterColor: container.backgroundColor ?? .clear,
            completion: completion
        )
        presenter.presenterHost = host
        active.append(presenter)
        presenter.start()
        return true
    }

    private func start() {
        guard let host = presenterHost else {
            finish()
            return
        }

        let controller = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            // Single page: the spine sits on the leading edge and cannot be
            // overridden to `.mid` the way a double-sided controller's can.
            options: [.spineLocation: UIPageViewController.SpineLocation.min.rawValue]
        )
        controller.dataSource = self
        controller.delegate = self
        controller.isDoubleSided = false
        // Opaque: the overlay, not the reader underneath, must supply both
        // faces of the sheet the curl folds.
        controller.view.backgroundColor = gutterColor
        controller.view.isUserInteractionEnabled = true
        controller.modalPresentationStyle = .overFullScreen
        pageController = controller

        // Open on the page that has a neighbour in the turn's direction, so
        // the animated step that follows is the one UIKit will actually curl.
        let first = forward ? oldPage : newPage
        let target = forward ? newPage : oldPage
        let direction: UIPageViewController.NavigationDirection = forward ? .forward : .reverse
        controller.setViewControllers([first], direction: direction, animated: false)
        // Presenting inside the non-animated `setViewControllers` completion is
        // not reliable — UIKit may skip it and strand the cover snapshot, which
        // would queue every later turn behind this one. The page is already
        // installed synchronously, so present straight away instead.
        // Armed before presenting: UIKit is not obliged to call either the
        // presentation completion or the animation completion when the turn is
        // interrupted (controller removed, scene change, a second request
        // landing mid-flight). Without this backstop the presenter would stay
        // in `Self.active` forever and the caller's cover snapshot would never
        // be released, queuing every later page turn behind it.
        armDeadline(Self.animationTimeout) { [weak self] in self?.beginTeardown() }
        host.present(controller, animated: false) {
            guard self.pageController != nil else { return }
            // Re-applied here: presenting can reset the controller's view
            // background on first layout.
            controller.view.backgroundColor = self.gutterColor
            controller.setViewControllers([target], direction: direction, animated: true) { [weak self] _ in
                self?.beginTeardown()
            }
        }
    }

    /// Upper bound for one curl. The system's own page-curl runs well under
    /// this; overshooting only means the overlay is dismissed a moment after
    /// it was already invisible.
    private static let animationTimeout: TimeInterval = 1.2
    /// Upper bound for the dismissal itself, which UIKit can also skip.
    private static let dismissalTimeout: TimeInterval = 0.4

    /// Runs `work` after `delay`, cancellable through `finish()`. An older
    /// deadline is cancelled first: two live timers would let the stale one
    /// fire into a teardown that is already under way.
    @MainActor
    private func armDeadline(_ delay: TimeInterval, then work: @escaping @MainActor @Sendable () -> Void) {
        deadline?.cancel()
        // `DispatchWorkItem` runs its block as a `@Sendable` one, so `work` is
        // declared `@Sendable` at the boundary rather than smuggled through a
        // `Task` — with strict concurrency a non-Sendable capture here is a
        // compile error, not a warning. `cancel()` only stops an item that has
        // not started; one already dequeued still runs, which `isTearingDown`
        // and `finished` absorb.
        let item = DispatchWorkItem { Task { @MainActor in work() } }
        deadline = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Single entry point for "the animation is over". Takes the overlay down
    /// and only then tells the caller, so the next queued turn presents into a
    /// free window instead of degrading to an unanimated swap.
    private func beginTeardown() {
        // The animation completion and its backstop can both land; the second
        // must not finish the turn while the overlay is still dismissing, or
        // the caller would start the next page against a busy presenter.
        guard !isTearingDown else { return }
        isTearingDown = true
        guard pageController != nil else { return finish() }
        deadline?.cancel()
        deadline = nil
        let controller = pageController
        pageController = nil
        guard let controller, controller.presentingViewController != nil else {
            return finish()
        }
        controller.dismiss(animated: false) { [weak self] in
            guard let self else { return }
            self.deadline?.cancel()
            self.deadline = nil
            self.finish()
        }
        // Dismissal completion is no more guaranteed than the animation one.
        armDeadline(Self.dismissalTimeout) { [weak self] in self?.finish() }
    }

    /// Completes exactly once: releases the strong reference that keeps this
    /// presenter alive and hands control back to the page turn queue.
    private func finish() {
        guard !finished else { return }
        finished = true
        isTearingDown = true
        deadline?.cancel()
        deadline = nil
        Self.active.removeAll { $0 === self }
        completion()
    }

    // MARK: Data source

    /// Forward: the old page has the new one after it. Reverse: the new page
    /// has the old one before it. Anything else returns nil so UIKit never
    /// tries to curl in a direction the turn did not ask for.
    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard !forward, viewController === newPage else { return nil }
        return oldPage
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard forward, viewController === oldPage else { return nil }
        return newPage
    }

    // MARK: Delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        spineLocationFor orientation: UIInterfaceOrientation
    ) -> UIPageViewController.SpineLocation {
        .min
    }
}
#endif