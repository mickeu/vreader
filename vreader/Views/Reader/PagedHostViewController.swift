// Purpose: the shared paged host. It owns the system page controller, the two
// gestures every format agrees on (double tap opens the bottom bar, long press
// selects a word), and the page-index bookkeeping. What a page LOOKS like is
// delegated to the format.
//
// Why the system controller: `UIPageViewController(.pageCurl)` is the only
// component on the platform that produces a real curl that follows the finger,
// and it also turns on a single tap by itself — which is why TXT paging works
// on a tap with no tap code of ours anywhere.
//
// @coordinates-with: PagedSurface.swift, CurlPagedTextView.swift,
//   CoreTextPageView.swift

#if canImport(UIKit)
import UIKit

/// One page on the sheet. Draws its content and nothing else.
final class PagedPageViewController: UIViewController {
    let index: Int
    /// File-internal, not `private`: the host reads it to reach the concrete
    /// page view for selection and for returning the chapter lease.
    let page: PagedPageView

    init(index: Int, page: PagedPageView) {
        self.index = index
        self.page = page
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.addSubview(page)
    }

    /// The paper covers the whole window; the text sits in the reading band.
    ///
    /// The frame is in SCREEN coordinates, because the page controller hands
    /// each page a frame that may already be inset — measuring from
    /// `view.bounds` is what once put the first line 175pt down instead of 120.
    ///
    /// Both edges the reader actually sees are FULL-BLEED by design: the page
    /// runs to the bottom of the screen and the left/right edges, exactly as
    /// the TXT paged surface does. Only the TOP is a distance (the first line
    /// sits below the glass); the bottom reserve and the side margin belong to
    /// each page's own content, not to this frame — insetting the frame here
    /// would shrink the paper and paint a visible band around the page.
    func layoutSheet(insets: UIEdgeInsets) {
        let window: UIView = view.window ?? view
        let origin = view.convert(CGPoint.zero, to: window)
        let screen = window.bounds.size
        let text = CGRect(
            x: insets.left - origin.x,
            y: insets.top - origin.y,
            width: max(screen.width - insets.left - insets.right, 1),
            height: max(screen.height - insets.top - insets.bottom, 1)
        )
        // Two different rectangles, exactly as build 115 had them:
        //   - the PAGE runs full-bleed, top at `insets.top` from the screen;
        //   - the TEXT is that paper inset by all four insets, so the frame the
        //     Core Text view lays out in is already the reading band and the
        //     view itself needs no insets.
        // Collapsing the two (page = text rect, insets handed to the view) is
        // what produced a white page: the Core Text rect ended up smaller than
        // a line and `draw` bailed out.
        page.frame = text
        page.applyPageInsets(.zero)
    }
}

/// Owns the page controller and the shared gestures.
final class PagedHostViewController: UIViewController,
    UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    var onPageChanged: ((Int) -> Void)?
    /// Long press found a word. The host reports it with the page's first
    /// character offset, so the reader can map it to a book position.
    var onSelectWord: ((_ word: NSRange, _ pageOffset: Int, _ pageText: String) -> Void)?

    private(set) var source: PagedPageSource?
    private var textInsets: UIEdgeInsets = .zero
    private var currentIndex = 0
    private let isCurl: Bool
    private var controller: UIPageViewController?
    private var isSyncingIndex = false
    private var syncGeneration = 0
    /// The page list version last applied. A page source can rebuild itself
    /// (EPUB measures a chapter and every later flat index shifts), and the
    /// cached pages are keyed by that old flat index.
    private var appliedLayoutGeneration = -1
    /// Pages that have been built and handed to the controller, by index. The
    /// controller keeps the visible page and whichever neighbour it is
    /// transitioning from; without this cache every request built a new
    /// WKWebView (EPUB) or re-laid-out the whole page (TXT).
    private var pageCache: [Int: PagedPageViewController] = [:]
    /// Current page plus two on each side. Three (one each side) meant every
    /// turn back had already evicted the page it needed and rebuilt it.
    private static let pageCacheLimit = 5
    /// One clock for the whole reader: two pages can both see the same tap.
    private var lastDoubleTapAt: Date?

    /// Seen by the page under the finger. Weak, because the page controller
    /// owns pages and the host owns the controller.
    private weak var firstPage: PagedPageViewController?
    /// The page a live turn is heading to. Kept here, not published, so an
    /// asynchronous re-measure re-seats on the page the reader is reaching for.

    init(isCurl: Bool) {
        self.isCurl = isCurl
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        // The paper runs under the chrome; a page controller clips to its own
        // bounds, so the fold is still correct while the backdrop is not cut.
        view.clipsToBounds = false

        // Slide and curl are the SAME reader: one paged model, one page
        // controller, only the transition style differs.
        let controller = UIPageViewController(
            transitionStyle: isCurl ? .pageCurl : .scroll,
            navigationOrientation: .horizontal,
            options: isCurl ? [.spineLocation: UIPageViewController.SpineLocation.min.rawValue] : [:]
        )
        controller.dataSource = self
        controller.delegate = self
        controller.view.backgroundColor = .clear
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        addChild(controller)
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
        self.controller = controller

        // Exactly two recognisers, and a delegate that lets every gesture
        // coexist: page turning belongs to the page controller itself, which
        // is also what turns on a single tap.
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = gestureDelegate
        view.addGestureRecognizer(doubleTap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.5
        longPress.delegate = gestureDelegate
        view.addGestureRecognizer(longPress)
    }

    // MARK: - Gestures

    @objc private func handleDoubleTap() {
        reportDoubleTap()
    }

    /// A word is only ever selected by a long press: a tap turns the page and
    /// a double tap opens the bar, both of which the platform used to answer
    /// by selecting text.
    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        guard let page = firstPage,
              let selectable = page.page as? SelectablePageView,
              let source,
              let text = source.pageText(at: page.index)
        else { return }

        let point = gesture.location(in: selectable)
        guard let word = selectable.wordRange(at: point) else { return }

        selectable.highlight(word)
        onSelectWord?(word, source.characterOffset(at: page.index) ?? 0, text)
    }

    /// Owned explicitly: the host is already the page controller's delegate,
    /// and one object answering both protocols on the same selectors is how
    /// the two pages of a turn ended up disagreeing about who owned a gesture.
    private lazy var gestureDelegate = SimultaneousGestureDelegate()

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let live = controller, live.view.frame != view.bounds {
            live.view.frame = view.bounds
        }
        for page in controller?.viewControllers?.compactMap({ $0 as? PagedPageViewController }) ?? [] {
            page.layoutSheet(insets: textInsets)
        }
    }

    /// SwiftUI is taking the reader down.
    func tearDown() {
        controller?.dataSource = nil
        controller?.delegate = nil
        clearPageCache()
        source = nil
        onPageChanged = nil
    }

    // MARK: - Apply

    func apply(
        source: PagedPageSource?,
        textInsets: UIEdgeInsets,
        page: Int
    ) {
        let countChanged = (self.source?.pageCount ?? -1) != (source?.pageCount ?? -2)
        let sourceChanged = self.source !== source
        // Read the version BEFORE assigning: same source, but it may have
        // rebuilt its page list since the last apply.
        let generation = (source as? NativeEPUBPageSource)?.layoutGeneration ?? -1
        let layoutChanged = generation != appliedLayoutGeneration
        appliedLayoutGeneration = generation
        if sourceChanged || layoutChanged { clearPageCache() }
        self.source = source
        self.textInsets = textInsets

        for visible in controller?.viewControllers ?? [] {
            (visible as? PagedPageViewController)?.layoutSheet(insets: textInsets)
        }

        let total = max(source?.pageCount ?? 1, 1)
        let clamped = min(max(page, 0), total - 1)
        // A new page source invalidates whatever the controller is showing.
        let needsJump = countChanged || sourceChanged || layoutChanged
            || clamped != currentIndex
        guard needsJump else { return }

        guard let target = makePage(clamped) else { return }
        // Direction must be decided BEFORE the index moves.
        let direction: UIPageViewController.NavigationDirection = clamped >= currentIndex
            ? .forward
            : .reverse
        currentIndex = clamped
        isSyncingIndex = true
        firstPage = target

        // Generation, not a bare boolean: UIKit can skip the completion for a
        // non-animated swap, and an old backstop must not clear a newer sync.
        syncGeneration += 1
        let syncToken = syncGeneration
        controller?.setViewControllers([target], direction: direction, animated: false) { [weak self] _ in
            guard let self, self.syncGeneration == syncToken else { return }
            self.isSyncingIndex = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.syncGeneration == syncToken else { return }
            self.isSyncingIndex = false
        }
    }

    /// Called when the chrome state changes while a page is alive.
    func updateTextInsets(_ insets: UIEdgeInsets) {
        textInsets = insets
        view.setNeedsLayout()
    }

    func reportDoubleTap() {
        let now = Date()
        if let last = lastDoubleTapAt, now.timeIntervalSince(last) < 0.25 { return }
        lastDoubleTapAt = now
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    }

    // MARK: - Pages

    private func makePage(_ index: Int) -> PagedPageViewController? {
        guard let source, source.pageCount > 0 else { return nil }
        let clamped = min(max(index, 0), source.pageCount - 1)
        if let cached = pageCache[clamped] {
            cached.layoutSheet(insets: textInsets)
            return cached
        }
        guard let page = source.pageView(at: clamped) else { return nil }
        page.backgroundColor = source.pageBackground
        let pageController = PagedPageViewController(index: clamped, page: page)
        pageController.loadViewIfNeeded()
        // Force the sheet geometry before Core Text lays out: `loadViewIfNeeded`
        // alone runs the layout with an empty frame, and the text stayed
        // invisible until something forced a second pass.
        pageController.view.setNeedsLayout()
        pageController.view.layoutIfNeeded()
        pageController.layoutSheet(insets: textInsets)
        pageCache[clamped] = pageController
        evictPages(keeping: clamped)
        return pageController
    }

    /// Drops the pages furthest from `keep`, so a long reading session holds at
    /// most three views even though the controller asks for more during a turn.
    private func evictPages(keeping keep: Int) {
        guard pageCache.count > Self.pageCacheLimit else { return }
        let survivors = Set((keep - 2)...(keep + 2))
        for key in pageCache.keys where !survivors.contains(key) {
            if let dropped = pageCache.removeValue(forKey: key),
               let page = dropped.page as? NativeEPUBPageView {
                page.releaseChapterIfNeeded()
            }
        }
    }

    /// A new page source invalidates every cached view.
    private func clearPageCache() {
        // Release the leases the cache held: without it the source never learns
        // its chapter web view can be retired.
        //
        // The controller is deliberately NOT told `setViewControllers([])`:
        // UIPageViewController raises "The number of provided view controllers
        // (0) doesn't match the number required (1)" for a curl transition, and
        // that abort is what crashed the reader on the way out. Its pages still
        // hold their own leases, so they retire when it lets them go.
        for cached in pageCache.values {
            (cached.page as? NativeEPUBPageView)?.releaseChapterIfNeeded()
        }
        pageCache.removeAll()
    }

    // MARK: - Data source / delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? PagedPageViewController else { return nil }
        return makePage(current.index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? PagedPageViewController else { return nil }
        return makePage(current.index + 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        // A cancelled turn leaves the reader on the page they never left:
        // keeping its anchor would re-seat them there on the next re-measure.
        guard completed else {
                return
        }
        guard !isSyncingIndex,
              let visible = pageViewController.viewControllers?.first as? PagedPageViewController,
              visible.index != currentIndex
        else {
            return
        }
        DiagLog.write("page turned: \(currentIndex) -> \(visible.index)")
        currentIndex = visible.index
        firstPage = visible
        evictPages(keeping: visible.index)
        onPageChanged?(visible.index)
    }
}

/// Lets every recogniser run alongside every other one, so the page
/// controller's own pan is never cancelled by the two gestures above.
private final class SimultaneousGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer
    ) -> Bool { true }
}

#endif
