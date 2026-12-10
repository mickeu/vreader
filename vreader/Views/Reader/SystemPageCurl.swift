// Purpose: the "仿真" page turn, done with the system's own curl.
//
// UIKit's `UIPageViewController` page-curl style is the exact animation Apple
// Books uses — real corner curl, real shadow, real paper fold. Reproducing it
// by hand with masks always reads as "a strip being wiped", so we hand the
// transition to the system instead: snapshot the outgoing page, commit the new
// content, snapshot the incoming page, then let `UIPageViewController` animate
// between those two images. The real content underneath is already the new
// page, so dismissing the overlay completes the turn with no flicker.

#if canImport(UIKit)
import UIKit

/// Hosts the system curl between two page images.
final class SystemPageCurlPresenter: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    private struct Page: Equatable {
        let image: UIImage
    }

    private let pages: [Page]
    private let forward: Bool
    private let completion: () -> Void
    private var pageController: UIPageViewController?
    private weak var presenterHost: UIViewController?
    private var finished = false
    /// Keeps the presenter alive for the duration of the animation; UIKit does
    /// not retain a page controller's delegate chain beyond its own lifetime.
    private static var active: [SystemPageCurlPresenter] = []

    private init(pages: [Page], forward: Bool, completion: @escaping () -> Void) {
        self.pages = pages
        self.forward = forward
        self.completion = completion
    }

    /// Runs the curl from `from` to `to` inside `container`'s window.
    /// - Returns: false when snapshots are unavailable and the caller should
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
            pages: [Page(image: oldImage), Page(image: newImage)],
            forward: forward,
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
            options: [UIPageViewController.OptionsKey.spineLocation: UIPageViewController.SpineLocation.min.rawValue]
        )
        controller.dataSource = self
        controller.delegate = self
        controller.isDoubleSided = false
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = true
        controller.modalPresentationStyle = .overFullScreen
        controller.modalTransitionStyle = .crossDissolve
        pageController = controller

        let first = makePageViewController(for: pages[0])
        controller.setViewControllers([first], direction: .forward, animated: false) { [weak self] _ in
            guard let self, let host = self.presenterHost, let controller = self.pageController else { return }
            host.present(controller, animated: false) {
                self.animate()
            }
        }
    }

    private func animate() {
        guard let controller = pageController, pages.count > 1 else { return finish() }
        let target = makePageViewController(for: pages[1])
        let direction: UIPageViewController.NavigationDirection = forward ? .forward : .reverse
        controller.setViewControllers([target], direction: direction, animated: true) { [weak self] _ in
            self?.finish()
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

    // MARK: Images

    private func makePageViewController(for page: Page) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        let imageView = UIImageView(image: page.image)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: controller.view.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
        ])
        return controller
    }

    // MARK: Data source

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        forward ? makePageViewController(for: pages[0]) : nil
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        forward ? nil : makePageViewController(for: pages[0])
    }

    // MARK: Delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        if finished { finish() }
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
