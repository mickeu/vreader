// Purpose: the "仿真" page turn, done with the system's own curl.
//
// UIKit's `UIPageViewController` page-curl style is the exact animation Apple
// Books uses — real corner curl, real shadow, real paper fold. Reproducing it
// by hand with masks always reads as "a strip being wiped", so the transition
// is handed to the system: snapshot the outgoing page, commit the new content,
// snapshot the incoming page, then let `UIPageViewController` animate between
// those two images.
//
// The curl covers the reading area only, up to the chrome line. The top bar is
// a separate surface layered above it, so it never moves and never gets folded
// into the sheet — the curl layer is a child of the reading container, sized to
// it, and the chrome stays where it is.
//
// Three details decide whether a curl happens at all:
//
// 1. The data source must agree with the direction. `setViewControllers` only
//    curls when the entering page has a neighbour on the side it comes from.
//    With the neighbour missing UIKit silently cross-fades — the page changes
//    with no curl, which reads as "仿真翻页不生效".
// 2. A single-sided page controller must use `spineLocation: .min`. `.mid` is
//    the two-page spread, and with `isDoubleSided == false` UIKit overrides it,
//    flattening the fold.
// 3. The hosting controller has to be opaque. The overlay owns both page
//    images; letting the view behind show through turns the curled underside
//    into the already-committed new page instead of the old one.

#if canImport(UIKit)
import UIKit

/// Hosts the system curl between two full-window page images.
///
/// Main-actor isolated as a type, not just where it happens to be called from:
/// the deadline closures capture `self` weakly into a `@Sendable` block, and a
/// plain `NSObject` subclass is not sendable — under strict concurrency that is
/// a compile error, and every member here touches UIKit anyway.
@MainActor
final class SystemPageCurlPresenter: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    /// One face of the sheet. It carries a LIVE view, not a bitmap: the paper
    /// the curl folds is the real, crisply rendered page, which is what makes
    /// the fold read as paper instead of as an image being wiped. (The reading
    /// app Apple ships does the same — its curl pages are real content views.)
    private final class Page: UIViewController {
        private let content: UIView

        init(content: UIView) {
            self.content = content
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

        override func viewDidLoad() {
            super.viewDidLoad()
            // Opaque: this controller IS the sheet, so both faces must be fully
            // painted — a translucent page would show the committed page
            // through the curled underside.
            view.backgroundColor = content.backgroundColor ?? .systemBackground
            view.clipsToBounds = true
            content.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(content)
            // Keep the sheet's own coordinate space intact: the caller hands
            // over a screen-sized sheet that already has its content placed
            // at the right spot, so stretching it to `view.bounds` would scale
            // the text and drop the placement entirely.
            NSLayoutConstraint.activate([
                content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                content.topAnchor.constraint(equalTo: view.topAnchor),
                content.widthAnchor.constraint(equalTo: view.widthAnchor),
                content.heightAnchor.constraint(equalTo: view.heightAnchor),
            ])
        }

        /// Y offset this page has been given relative to UIKit's curl host.
        /// The system moves the page inside the sheet while folding; without
        /// measuring it the text drifts against the fold and the first line
        /// appears to jump at the start of every turn.
        private var reportedShift: CGFloat = -1

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            guard let host = curlHostView() else {
                content.transform = .identity
                return
            }
            let shift = view.convert(.zero, to: host).y
            // Recompute every layout, including the return to zero, otherwise
            // a page that was displaced once keeps the offset after UIKit
            // puts it back.
            if shift <= 0.5 {
                content.transform = .identity
                reportedShift = -1
                return
            }
            guard abs(shift - reportedShift) > 0.5 else { return }
            reportedShift = shift
            DiagLog.write("curl shift measured: \(shift) pt")
            // Cancel the drift: the page keeps the exact position it had
            // before the fold moved it.
            content.transform = CGAffineTransform(translationX: 0, y: -shift)
        }

        /// Walks up to the view the curl is actually laid out in. Matched by
        /// class name on purpose — the concrete types are UIKit's and not part
        /// of any public contract, so anything stricter would break on an OS
        /// update.
        private func curlHostView() -> UIView? {
            var candidate = view.superview
            while let current = candidate {
                let name = NSStringFromClass(type(of: current))
                if name.contains("Curl") || name.contains("Page") {
                    return current
                }
                candidate = current.superview
            }
            return nil
        }
    }

    private let oldPage: Page
    private let newPage: Page
    private let forward: Bool
    private let completion: () -> Void
    private var pageController: UIPageViewController?
    private weak var presenterHost: UIViewController?
    /// The reading area the curl is confined to. The top bar sits above it and
    /// is never part of the sheet.
    private weak var presenterContainer: UIView?
    private var finished = false
    private var isTearingDown = false
    /// Backdrop behind the fold — the page's own paper colour, so the fold's
    /// underside does not read as a hole through the sheet.
    private let paperColor: UIColor
    /// Pending timeout for whichever UIKit callback is awaited, so a skipped
    /// callback cannot strand this presenter.
    private var deadline: DispatchWorkItem?
    /// Keeps the presenter alive for the duration of the animation; UIKit does
    /// not retain a page controller's delegate chain beyond its own lifetime.
    private static var active: [SystemPageCurlPresenter] = []

    private init(old: Page, new: Page, forward: Bool, paperColor: UIColor, completion: @escaping () -> Void) {
        self.oldPage = old
        self.newPage = new
        self.forward = forward
        self.paperColor = paperColor
        self.completion = completion
    }

    /// Runs the curl from `from` to `to` over `container`'s window.
    /// - Returns: false when no presenter is available and the caller should
    ///   just switch pages without animation.
    @MainActor
    @discardableResult
    static func presentCurl(
        from oldView: UIView,
        to newView: UIView,
        forward: Bool,
        in container: UIView,
        paperColor: UIColor,
        completion: @escaping () -> Void
    ) -> Bool {
        guard let host = container.viewControllerForEmbedding else { return false }

        let presenter = SystemPageCurlPresenter(
            old: Page(content: oldView),
            new: Page(content: newView),
            forward: forward,
            paperColor: paperColor,
            completion: completion
        )
        presenter.presenterHost = host
        presenter.presenterContainer = container
        active.append(presenter)
        presenter.start()
        return true
    }

    private func start() {
        guard let host = presenterHost, let container = presenterContainer else {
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
        // Opaque: the overlay, not the page behind it, must supply both faces
        // of the sheet the curl folds.
        controller.view.backgroundColor = paperColor
        // Full screen, not just the text box. The sheet is the whole page: it
        // has to reach the very top of the display and start folding there,
        // because a curl that begins at the chrome line looks like it was cut
        // off. The top bar is drawn above this layer, so it stays put while the
        // paper peels away underneath it.
        // Containment must stay honest: the child's view goes into the view of
        // the controller that parents it. Parenting to one controller while
        // mounting the view on the window leaves appearance/trait/rotation with
        // no tree to walk, and lets the sheet outlive its reader.
        //
        // Sized to the reading surface itself, which is also what the page
        // views are built from — one coordinate system for the sheet and its
        // content, so nothing gets rescaled into place.
        controller.view.frame = container.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.view.clipsToBounds = true
        pageController = controller

        // Open on the page that has a neighbour in the turn's direction, so
        // the animated step that follows is the one UIKit will actually curl.
        let first = forward ? oldPage : newPage
        let target = forward ? newPage : oldPage
        let direction: UIPageViewController.NavigationDirection = forward ? .forward : .reverse

        // The page has to be stashed BEFORE the view joins a window.
        // `addSubview` is what sends `viewWillAppear`, and that call derives the
        // pending spine from the stashed controllers: with none, UIKit raises
        // "missing content controller", an uncatchable abort. This is the crash
        // build 129 and build 133 both took on every paged turn — the stack
        // starts at `_addSubview` → `viewWillMoveToWindow` → `viewWillAppear` →
        // `_viewControllersForPendingSpineLocation`, i.e. before the first
        // `setViewControllers` had run.
        controller.setViewControllers([first], direction: direction, animated: false)

        // Mounted on the window so the sheet can paint above the reading
        // container's own bounds; the chrome is a later SwiftUI layer and still
        // rides on top of anything added here.
        host.addChild(controller)
        container.addSubview(controller.view)
        controller.didMove(toParent: host)
        // Armed before animating: UIKit is not obliged to call the animation
        // completion when the turn is interrupted. Without this backstop the
        // presenter would stay in `Self.active` forever and the caller would
        // never get its page back.
        armDeadline(Self.animationTimeout) { [weak self] in self?.beginTeardown() }
        controller.setViewControllers([target], direction: direction, animated: true) { [weak self] _ in
            self?.beginTeardown()
        }
    }

    /// Upper bound for one curl. The system's own page-curl runs well under
    /// this; overshooting only means the overlay is dismissed a moment after
    /// it was already invisible.
    private static let animationTimeout: TimeInterval = 1.2

    /// Runs `work` after `delay`. An older deadline is cancelled first: two
    /// live timers would let the stale one fire into a teardown already under
    /// way. `cancel()` only stops an item that has not started; one already
    /// dequeued still runs, which `isTearingDown` and `finished` absorb.
    private func armDeadline(_ delay: TimeInterval, then work: @escaping @MainActor @Sendable () -> Void) {
        deadline?.cancel()
        let item = DispatchWorkItem { Task { @MainActor in work() } }
        deadline = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Ends every curl still on screen, right now.
    ///
    /// Called when the app leaves the foreground. The 1.2s deadline is a main
    /// queue timer, and the main queue is suspended while the app is in the
    /// background: without this the sheet would still be covering the reading
    /// area when the user comes back, until the timer finally fires.
    @MainActor static func endActiveCurls() {
        let running = active
        for presenter in running {
            // Tear the sheet down, not just complete it: finishing alone left
            // the page controller's view on screen after the app went to the
            // background, so the next turn started behind a stale page.
            presenter.beginTeardown()
        }
        active.removeAll()
    }

    /// Single entry point for "the animation is over". Takes the sheet down and
    /// only then tells the caller, so the next queued turn starts against a
    /// settled reading area instead of stacking a second sheet on the first.
    private func beginTeardown() {
        // The animation completion and its backstop can both land; the second
        // must not finish the turn while the sheet is still being taken down,
        // or the caller would start the next page against a busy presenter.
        guard !isTearingDown else { return }
        isTearingDown = true
        guard pageController != nil else { return finish() }
        deadline?.cancel()
        deadline = nil
        let controller = pageController
        pageController = nil
        guard let controller else { return finish() }
        // Child containment: removal is synchronous, so the page behind the
        // sheet is already settled by the time the caller turns the next one.
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        finish()
    }

    /// Completes exactly once: releases the strong reference that keeps this
    /// presenter alive and hands control back to the page turn queue.
    fileprivate func finish() {
        guard !finished else { return }
        finished = true
        isTearingDown = true
        deadline?.cancel()
        deadline = nil
        Self.active.removeAll { $0 === self }
        completion()
    }

    // MARK: Data source

    /// Which side of the sheet this turn asks about. A forward turn mounts the
    /// page the reader was on and curls toward the next one, so the answer they
    /// need is the trailing neighbour; a reverse turn mounts the previous page
    /// and curls back, so it needs the leading one.
    enum AnsweredSide: Equatable {
        case leading
        case trailing
    }

    /// The whole decision, kept pure so the crash shape is testable without a
    /// live `UIPageViewController`.
    static func answeredSide(forward: Bool) -> AnsweredSide {
        forward ? .trailing : .leading
    }

    /// UIKit asks the data source for neighbours while it animates between the
    /// two `setViewControllers` calls, and it re-wraps children
    /// (`_UIQueuingScrollView`), so the controller it hands in is not
    /// necessarily the instance we passed — which is why the old identity
    /// comparison (`viewController === oldPage`) answered `nil` and UIKit
    /// aborted with "missing content controller" (build 129, five crashes).
    ///
    /// So the argument is ignored: the direction alone decides, and the side
    /// this turn asks about always gets a page. The other side returns `nil`
    /// on purpose — a turn has exactly two faces and a curl never folds a page
    /// on the side it is not moving toward. Handing the same page back on both
    /// sides would make it its own neighbour.
    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        Self.answeredSide(forward: forward) == .leading ? oldPage : nil
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        Self.answeredSide(forward: forward) == .trailing ? newPage : nil
    }

    // MARK: Delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        spineLocationFor orientation: UIInterfaceOrientation
    ) -> UIPageViewController.SpineLocation {
        .min
    }
}

private extension UIView {
    /// Nearest enclosing controller, used as the parent for the curl child.
    ///
    /// Unlike a modal presenter this does not walk down an already-presented
    /// stack: the curl is added *inside* the reader, so the reader itself is
    /// always the right parent.
    var viewControllerForEmbedding: UIViewController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return window?.rootViewController
    }
}

#endif
