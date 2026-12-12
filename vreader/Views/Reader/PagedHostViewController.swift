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
            x: -origin.x,
            y: insets.top - origin.y,
            width: screen.width,
            height: max(screen.height - insets.top, 1)
        )
        if page.frame != text {
            page.frame = text
            page.applyPageInsets(insets)
        }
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
    private var pendingAnchor: Int?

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
        let generation = syncGeneration
        controller?.setViewControllers([target], direction: direction, animated: false) { [weak self] _ in
            guard let self, self.syncGeneration == generation else { return }
            self.isSyncingIndex = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.syncGeneration == generation else { return }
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
        // Detach the controller's pages first: it holds the visible one and any
        // mid-turn neighbours, and those would keep a lease after the cache is
        // gone — a web view that can never be retired and never be shown.
        controller?.setViewControllers([], direction: .forward, animated: false)
        // Dropping the dictionary alone leaves each page holding a lease on its
        // chapter web view, so the source never learns it can retire it.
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
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        // Recorded INTERNALLY only. Publishing here fired `onPageChanged`,
        // which SwiftUI answered with an `apply` → `setViewControllers`
        // in the middle of the user's own turn and killed it. The anchor it
        // protects is read by the re-measure path, not by SwiftUI.
        guard !isSyncingIndex,
              let pending = pendingViewControllers.first as? PagedPageViewController
        else { return }
        pendingAnchor = pending.index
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
            pendingAnchor = nil
            return
        }
        guard !isSyncingIndex,
              let visible = pageViewController.viewControllers?.first as? PagedPageViewController,
              visible.index != currentIndex
        else {
            pendingAnchor = nil
            return
        }
        DiagLog.write("page turned: \(currentIndex) -> \(visible.index)")
        currentIndex = visible.index
        pendingAnchor = nil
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
