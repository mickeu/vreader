// Purpose: the shared paged host. It owns the system page controller, the
// gestures every format agrees on (a centre tap toggles the chrome, a long
// press selects a word), and the page-index bookkeeping. What a page LOOKS
// like is delegated to the format.
//
// Why the system controller: `UIPageViewController(.pageCurl)` is the only
// component on the platform that produces a real curl that follows the finger,
// and it also turns side taps into page turns by itself — which is why the
// host's own tap recogniser only claims the centre region.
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

    /// The sheet. A page only covers the reading band, so without this the
    /// strip under the glass and the side margins showed whatever was behind
    /// the page controller.
    private let paper = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        paper.isUserInteractionEnabled = false
        view.addSubview(paper)
        view.addSubview(page)
    }

    var pageBackgroundColor: UIColor? {
        get { paper.backgroundColor }
        set { paper.backgroundColor = newValue }
    }

    /// The SHEET spans the whole window; only the text sits in the band.
    ///
    /// A page controller hands its child an inset frame and curls exactly that.
    /// Sizing the page to the band therefore curled a rectangle that started
    /// 120 points down — the paper never reached the top of the display and the
    /// curl peeled from under the chrome instead of off the screen edge. The
    /// sheet is the screen; the band is applied to the text inside it.
    ///
    /// The SIZE comes from the host, never from this view's own `window` — a
    /// page that has not been installed yet has none, and measuring it produced
    /// a 1x1 sheet that Core Text refused to draw at all.
    func layoutSheet(in band: CGRect) {
        let window: UIView = view.window ?? view
        let origin = view.convert(CGPoint.zero, to: window)
        let screen = window.bounds.size
        // The turned sheet is the whole screen: a full-screen curl starts at the
        // display edge, not under the chrome. The reading band is then expressed
        // as insets inside that sheet, so the first line still lands at 120pt.
        let sheet = CGRect(x: -origin.x, y: -origin.y, width: screen.width, height: screen.height)
        if page.frame != sheet { page.frame = sheet }
        if paper.frame != sheet { paper.frame = sheet }
        page.applyPageInsets(UIEdgeInsets(
            top: band.minY - origin.y,
            left: band.minX - origin.x,
            bottom: screen.height - band.maxY,
            right: screen.width - band.maxX
        ))
    }
}

/// Owns the page controller and the shared gestures.
final class PagedHostViewController: UIViewController,
    UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    var onPageChanged: ((Int) -> Void)?
    /// Reports the reading band whenever it changes. The paginator cuts pages
    /// with exactly this rectangle, so the page count and the drawn text can
    /// never be cut for different sizes.
    var onReadingBand: ((CGSize) -> Void)?
    /// Long press found a word. The host reports it with the page's first
    /// character offset, so the reader can map it to a book position.
    var onSelectWord: ((_ word: NSRange, _ pageOffset: Int, _ pageText: String) -> Void)?

    private(set) var source: PagedPageSource?
    private var textInsets: UIEdgeInsets = .zero
    /// The band the paginator must cut against, in the page controller's
    /// coordinates. The host is the only view guaranteed to have a real size.
    var readingBand: CGRect {
        let top = textInsets.top
        let bottom = textInsets.bottom
        return CGRect(
            x: textInsets.left,
            y: top,
            width: max(view.bounds.width - textInsets.left - textInsets.right, 1),
            height: max(view.bounds.height - top - bottom, 1)
        )
    }
    /// The band insets the host was most recently given. A format that keeps
    /// its own margins (EPUB's column width) needs them back.
    var textInsetsForPages: UIEdgeInsets { textInsets }
    /// Last band handed to `onReadingBand`, so a layout pass that changed
    /// nothing does not re-paginate the whole chapter.
    private var reportedReadingBand: CGSize = .zero
    private var currentIndex = 0
    private(set) var isCurl: Bool
    private var controller: UIPageViewController?
    private var isSyncingIndex = false
    private var syncGeneration = 0
    /// Held so a freshly installed page controller can be told its pan must
    /// wait for this recogniser.
    private weak var longPress: UILongPressGestureRecognizer?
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

        installPageController()

        // The target app owns taps with a custom recogniser: a horizontal
        // drag cancels its tap path before it can turn a page twice.
        let pagingTap = ReaderPagingTapGestureRecognizer(target: self, action: #selector(handlePagingTap(_:)))
        pagingTap.delegate = gestureDelegate
        view.addGestureRecognizer(pagingTap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.5
        longPress.delegate = gestureDelegate
        view.addGestureRecognizer(longPress)
        self.longPress = longPress
        makePagePanWaitForLongPress()
    }

    /// The page pan must wait for a deliberate press so word selection is not
    /// lost to the page controller before the long press can begin.
    ///
    /// Runs again on every controller install: swapping slide ↔ curl builds a
    /// brand-new `UIPageViewController`, and its pan is a new object that the
    /// `viewDidLoad` pass never saw. Without this the failure relation — and
    /// with it reliable word selection — only survived the first style.
    private func makePagePanWaitForLongPress() {
        guard let longPress, let controller else { return }
        for recognizer in controller.view.gestureRecognizers ?? [] where recognizer is UIPanGestureRecognizer {
            recognizer.require(toFail: longPress)
        }
    }

    /// Slide and curl are the SAME reader: one paged model, one page
    /// controller, only the transition style differs. The style is fixed at
    /// init, so this runs again whenever the reader swaps it.
    private func installPageController() {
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
        // Under the gestures the host installed once in `viewDidLoad`.
        view.insertSubview(controller.view, at: 0)
        addChild(controller)
        controller.didMove(toParent: self)
        self.controller = controller
        makePagePanWaitForLongPress()
    }

    /// Swaps 平移 ↔ 仿真 without losing the page source.
    ///
    /// `UIPageViewController.transitionStyle` is fixed at init, so the only way
    /// to change it is a new controller — but rebuilding the whole reader (what
    /// `.id(...)` did) also threw away every measured column count, so a style
    /// switch re-measured the entire book. The source here is untouched: it is
    /// re-seated on the page the reader was looking at.
    func setPageTurnStyle(isCurl: Bool) {
        guard isCurl != self.isCurl else { return }
        self.isCurl = isCurl
        let previous = controller
        // The old controller still owns its visible page and the neighbour a
        // live turn was heading for; neither is guaranteed to still be in the
        // cache, so they are released here rather than left to deallocation.
        for child in previous?.viewControllers ?? [] {
            (child as? PagedPageViewController).map(releaseChapter(of:))
        }
        previous?.dataSource = nil
        previous?.delegate = nil
        previous?.willMove(toParent: nil)
        previous?.view.removeFromSuperview()
        previous?.removeFromParent()

        let visible = currentIndex
        clearPageCache()
        installPageController()
        guard let target = makePage(visible) else { return }
        firstPage = target
        currentIndex = visible
        controller?.setViewControllers([target], direction: .forward, animated: false)
    }

    // MARK: - Gestures

    @objc private func handlePagingTap(_ gesture: ReaderPagingTapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let point = gesture.location(in: view)
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }

        // `UIPageViewController(.pageCurl)` already turns a side tap into a
        // page turn by itself. Posting our own turn for a side tap as well
        // would advance twice, so in curl the host only claims the centre —
        // the one region the system leaves alone. `(.scroll)` does no such
        // thing: it turns on a drag only, so a side tap there is ours to
        // answer or paging stops responding to a tap entirely.
        let region = readerTapRegion(at: point, in: bounds)
        if isCurl, region != .toggleChrome { return }
        switch region {
        case .previous: turnPage(by: -1)
        case .next: turnPage(by: 1)
        case .toggleChrome: postReaderTapRegion(at: point, in: bounds)
        case nil: break
        }
    }

    /// Moves one page from a tap. The paged surfaces used to rely on the outer
    /// container hearing a notification and re-applying a page index, but the
    /// host owns the live controller: driving it here keeps a side tap
    /// instant, and leaves `onPageChanged` as the only report path.
    func turnPage(by delta: Int) {
        guard let source, !isSyncingIndex else { return }
        let total = max(source.pageCount, 1)
        let target = min(max(currentIndex + delta, 0), total - 1)
        guard target != currentIndex, let page = makePage(target) else { return }
        let direction: UIPageViewController.NavigationDirection = delta > 0 ? .forward : .reverse
        currentIndex = target
        isSyncingIndex = true
        syncGeneration += 1
        let syncToken = syncGeneration
        firstPage = page
        controller?.setViewControllers([page], direction: direction, animated: true) { [weak self] _ in
            guard let self, self.syncGeneration == syncToken else { return }
            self.isSyncingIndex = false
        }
        // UIKit does not guarantee the completion runs when a transition is
        // interrupted. Without a backstop a single interrupted turn would hold
        // `isSyncingIndex` forever and every later side tap would be dropped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.syncGeneration == syncToken else { return }
            self.isSyncingIndex = false
        }
        onPageChanged?(target)
    }

    /// A word is only ever selected by a long press: taps turn pages and
    /// toggle the bar, both of which the platform used to answer by selecting
    /// text.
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
            page.layoutSheet(in: readingBand)
        }
        // A host that has not been laid out yet has no band. Reporting the 1x1
        // floor would make every paginator cut a whole chapter against a single
        // pixel and then throw that work away on the next pass.
        let band = readingBand.size
        if band.width > 1, band.height > 1, band != reportedReadingBand {
            reportedReadingBand = band
            onReadingBand?(band)
        }
    }

    /// SwiftUI is taking the reader down.
    func tearDown() {
        releaseControllerPages()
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
            (visible as? PagedPageViewController)?.layoutSheet(in: readingBand)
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

    // MARK: - Pages

    private func makePage(_ index: Int) -> PagedPageViewController? {
        guard let source, source.pageCount > 0 else { return nil }
        let clamped = min(max(index, 0), source.pageCount - 1)
        if let cached = pageCache[clamped] {
            // The theme can change under a cached page: a colour-only switch
            // keeps the same source and font, so nothing else rebuilds it.
            cached.pageBackgroundColor = source.pageBackground
            cached.page.backgroundColor = source.pageBackground
            cached.layoutSheet(in: readingBand)
            return cached
        }
        guard let page = source.pageView(at: clamped) else { return nil }
        page.backgroundColor = source.pageBackground
        let paperColor = source.pageBackground
        let pageController = PagedPageViewController(index: clamped, page: page)
        pageController.loadViewIfNeeded()
        pageController.pageBackgroundColor = paperColor
        pageController.loadViewIfNeeded()
        // Force the sheet geometry before Core Text lays out: `loadViewIfNeeded`
        // alone runs the layout with an empty frame, and the text stayed
        // invisible until something forced a second pass.
        pageController.view.setNeedsLayout()
        pageController.view.layoutIfNeeded()
        pageController.layoutSheet(in: readingBand)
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
            releaseChapter(of: cached)
        }
        pageCache.removeAll()
    }

    /// PNG-style pages (EPUB) are frozen to a still before the system curls
    /// them: a live `WKWebView` renders out of process and cannot supply a
    /// texture on every frame of a curl. Text and PDF pages draw in-process,
    /// so they are left alone.
    private func freezeForCurl(_ page: PagedPageViewController) {
        guard isCurl else { return }
        (page.page as? NativeEPUBPageView)?.freezeForCurl()
    }

    /// Hands an EPUB page's chapter lease back. A page the page controller is
    /// still showing may no longer be in `pageCache` — the cache evicts by
    /// distance and the controller keeps its own — so every release path sweeps
    /// the controller's own list as well.
    private func releaseChapter(of page: PagedPageViewController) {
        (page.page as? NativeEPUBPageView)?.releaseChapterIfNeeded()
    }

    /// Releases the pages the page controller is holding right now. Run before
    /// the controller goes away: `NativeEPUBPageView` has no `deinit` fallback
    /// (a `@MainActor` one may not touch isolated state), so anything not
    /// released here keeps its chapter and its WebContent process alive.
    private func releaseControllerPages() {
        guard let live = controller else { return }
        for child in live.viewControllers ?? [] {
            (child as? PagedPageViewController).map(releaseChapter(of:))
        }
    }

    // MARK: - Data source / delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? PagedPageViewController else { return nil }
        freezeForCurl(current)
        return makePage(current.index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? PagedPageViewController else { return nil }
        freezeForCurl(current)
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
            // The page never left, so nothing on it should stay frozen.
            for visible in pageViewController.viewControllers ?? [] {
                guard let page = (visible as? PagedPageViewController)?.page else { continue }
                (page as? NativeEPUBPageView)?.unfreezeAfterCurl()
            }
            return
        }
        guard !isSyncingIndex,
              let visible = pageViewController.viewControllers?.first as? PagedPageViewController,
              visible.index != currentIndex
        else {
            return
        }
        DiagLog.write("page turned: \(currentIndex) -> \(visible.index)")
        // The turn is over: the new page shows its live column again.
        (visible.page as? NativeEPUBPageView)?.unfreezeAfterCurl()
        currentIndex = visible.index
        firstPage = visible
        evictPages(keeping: visible.index)
        onPageChanged?(visible.index)
    }
}

#endif
