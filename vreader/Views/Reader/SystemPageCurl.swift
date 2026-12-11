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
        host.present(controller, animated: false) {
            guard self.pageController != nil else { return }
            // Re-applied here: presenting can reset the controller's view
            // background on first layout.
            controller.view.backgroundColor = self.gutterColor
            controller.setViewControllers([target], direction: direction, animated: true) { [weak self] _ in
                self?.finish()
            }
        }
    }

    /// Completes logical ownership exactly once. It deliberately does not
    /// depend on UIKit dismissal callbacks, which can be skipped while a host
    /// is transitioning.
    private func complete() {
        guard !finished else { return }
        finished = true
        Self.active.removeAll { $0 === self }
        completion()
    }

    /// Clean up first, then ask UIKit to dismiss best-effort. This guarantees
    /// a failed dismissal cannot strand the snapshot or retain this presenter.
    ///
    /// The caller's completion runs only after the overlay is gone: it releases
    /// the cover snapshot and may start the next queued turn, and that turn
    /// presents a new controller — which fails while this one is still on
    /// screen, degrading it to an unanimated swap.
    private func finish() {
        guard !finished else { return }
        finished = true
        Self.active.removeAll { $0 === self }
        let controller = pageController
        pageController = nil
        guard let controller, controller.presentingViewController != nil else {
            completion()
            return
        }
        controller.dismiss(animated: false) { [self] in
            completion()
        }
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