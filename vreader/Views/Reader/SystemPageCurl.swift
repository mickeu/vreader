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
// Driving it correctly matters more than it looks. `setViewControllers(…)`
// only animates a curl when the direction agrees with the data source: a page
// that has a "before" neighbour must be entered going forward, and one with an
// "after" neighbour going reverse. Getting that backwards makes UIKit swap the
// images with a cross-fade — the page changes, but with no curl at all, which
// is exactly what "仿真翻页不生效" looks like.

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
            view.backgroundColor = .clear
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
    /// Colour flashed as the curl's gutter. Clear paper is a hole in the
    /// page; the reader's own background keeps it looking like one sheet.
    private let gutterColor: UIColor?
    /// Keeps the presenter alive for the duration of the animation; UIKit does
    /// not retain a page controller's delegate chain beyond its own lifetime.
    private static var active: [SystemPageCurlPresenter] = []

    private init(old: Page, new: Page, forward: Bool, gutterColor: UIColor?, completion: @escaping () -> Void) {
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
            gutterColor: container.backgroundColor,
            completion: completion
        )
        presenter.presenterHost = host
        active.append(presenter)
        presenter.start()
        return true
    }

    private func start() {
        guard presenterHost != nil else {
            finish()
            return
        }

        let controller = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: nil
        )
        controller.dataSource = self
        controller.delegate = self
        controller.isDoubleSided = false
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = true
        controller.modalPresentationStyle = .overFullScreen
        controller.modalTransitionStyle = .crossDissolve
        pageController = controller

        // Open on the page that has a neighbour in the turn's direction, so
        // the animated step that follows is the one UIKit will actually curl.
        let first = forward ? oldPage : newPage
        let target = forward ? newPage : oldPage
        let direction: UIPageViewController.NavigationDirection = forward ? .forward : .reverse
        controller.setViewControllers([first], direction: direction, animated: false) { [weak self] _ in
            guard let self, let host = self.presenterHost, let controller = self.pageController else { return }
            host.present(controller, animated: false) {
                // Repaint the controller's own background before the fold runs,
                // otherwise the first frames of the curl show the window under
                // the overlay.
                controller.view.backgroundColor = self.gutterColor ?? .clear
                controller.setViewControllers([target], direction: direction, animated: true) { [weak self] _ in
                    self?.finish()
                }
            }
        }
    }

    /// Completes logical ownership exactly once. It deliberately does not
    /// depend on UIKit dismissal callbacks, which can be skipped while a host
    /// is transitioning.
    private func complete() {
        guard !finished else { return }
        finished = true
        completion()
        Self.active.removeAll { $0 === self }
    }

    /// Clean up first, then ask UIKit to dismiss best-effort. This guarantees
    /// a failed dismissal cannot strand the snapshot or retain this presenter.
    private func finish() {
        let controller = pageController
        pageController = nil
        complete()
        if controller?.presentingViewController != nil {
            controller?.dismiss(animated: false)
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
        // A single spine down the middle is what gives the curled corner room
        // to travel. `min` pins the spine to the leading edge and flattens the
        // fold into a sliver on a full-screen page.
        .mid
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        if finished { finish() }
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        // The gutter showing through the fold is otherwise the presenting
        // window's background, a bright seam under a dark reading theme.
        pageViewController.view.backgroundColor = gutterColor ?? .clear
    }
}

private extension UIView {
    /// Nearest enclosing controller, so the overlay presents above the reader
    /// without needing a presenter reference threaded through every host.
    var topMostViewController: UIViewController? {
        var base: UIViewController?
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { base = controller; break }
            responder = current.next
        }
        var controller = base ?? window?.rootViewController
        // Walk down any already-presented stack: presenting on an ancestor of
        // the visible modal fails with "already presenting".
        while let presented = controller?.presentedViewController, !presented.isBeingDismissed {
            controller = presented
        }
        return controller
    }
}
#endif