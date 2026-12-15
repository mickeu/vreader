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
import QuartzCore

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
    /// The reading band in WINDOW coordinates, kept so a later layout pass can
    /// re-derive the text insets against the page's REAL position.
    /// Set by the host while a page turn is running. Re-framing or re-insetting
    /// a page mid-curl competes with UIKit's own snapshot of it, which is how a
    /// page came back blank after a few turns.
    var isTurnInFlight = false
    /// Last applied (page size, band). Deliberately NOT the origin: during a
    /// turn UIKit moves the page on every frame, and re-applying insets there
    /// repaints Core Text under the curl — which is how the page being peeled
    /// away ended up showing the NEXT page's text.
    private var lastAppliedInsets: (size: CGSize, insets: UIEdgeInsets)?
    /// The band every page lays its text against, in WINDOW coordinates. The
    /// host owns the value and hands it down; a page never derives its own —
    /// derived per page, the moving origin of a curl produced different insets
    /// on every frame, which is what re-laid the text and made pages shrink and
    /// jump between turns.
    var anchoredBandInWindow: CGRect?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        // Both fill this controller's view and FOLLOW it. The page controller
        // moves this view itself — in the slide style it lives in a paging
        // scroll view — so fighting that by re-framing the children is what
        // made the first line jump. A subview that resizes with its parent
        // needs no help from us.
        paper.isUserInteractionEnabled = false
        paper.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        paper.frame = view.bounds
        view.addSubview(paper)
        page.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        page.frame = view.bounds
        view.addSubview(page)
    }

    var pageBackgroundColor: UIColor? {
        get { paper.backgroundColor }
        set { paper.backgroundColor = newValue }
    }

    /// Lays this page's text out against the host's frozen band.
    ///
    /// The page is always the whole sheet, so the band in use is the only input
    /// that matters. No band is passed in on purpose: the caller's rectangle is
    /// the host's, which is the same screen rectangle the frozen copy already
    /// holds — taking it per page is what re-derived the insets while the page
    /// controller was moving the page.
    func layoutSheet() {
        applyBandInsets()
    }

    private func applyBandInsets(force: Bool = false) {
        guard let anchored = anchoredBandInWindow else { return }
        // Mid-turn the page's geometry belongs to UIKit; re-insetting repaints
        // Core Text under the curl. The turn's end re-runs this at rest.
        guard !isTurnInFlight else { return }
        let size = page.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        // No window means no frame of reference: writing the window band as if
        // it were the page's own would poison the cache with a value that is
        // never recomputed (the page would be laid out for a position it never
        // had). A page that is not mounted gets its insets when it is.
        guard page.window != nil else { return }
        if !force, let last = lastAppliedInsets, last.size == size {
            return
        }
        // The page's POSITION inside the page controller moves during a turn —
        // in the slide style it rides a paging scroll view, in the curl style
        // UIKit folds it — but its `bounds` never does: a view's bounds origin
        // is its own coordinate space, which is why reading `bounds` here gives
        // the same rectangle on every frame. Converting the band through the
        // moving `frame` is what used to re-lay the text mid-turn.
        let bounds = page.bounds
        let insets = UIEdgeInsets(
            top: max(0, anchored.minY - bounds.minY),
            left: max(0, anchored.minX - bounds.minX),
            bottom: max(0, bounds.maxY - anchored.maxY),
            right: max(0, bounds.maxX - anchored.maxX)
        )
        let textWidth = size.width - insets.left - insets.right
        let textHeight = size.height - insets.top - insets.bottom
        // A box smaller than a glyph draws nothing, so a bad band must never be
        // written: keeping the previous insets is always better than a blank page.
        guard textWidth > 1, textHeight > 1 else {
            DiagLog.write(
                "layout: refused insets w=\(Int(textWidth)) h=\(Int(textHeight)) "
                    + "size=\(Int(size.width))x\(Int(size.height)) band=\(anchored)"
            )
            return
        }
        // A recompute that lands on the same numbers must NOT repaint: Core
        // Text re-laying out between two frames is exactly the flicker the
        // reader complains about after a turn.
        if let last = lastAppliedInsets, !Self.materiallyDifferent(last.insets, insets) {
            lastAppliedInsets = (size, insets)
            return
        }
        lastAppliedInsets = (size, insets)
        page.applyPageInsets(insets)
    }

    private static func materiallyDifferent(_ a: UIEdgeInsets, _ b: UIEdgeInsets) -> Bool {
        abs(a.top - b.top) > 0.5 || abs(a.left - b.left) > 0.5
            || abs(a.bottom - b.bottom) > 0.5 || abs(a.right - b.right) > 0.5
    }

    /// Re-checks the insets at rest, without forcing a repaint when nothing
    /// actually moved. The band belongs to the host; this only re-reads the
    /// value it was last handed.
    func refreshBandInsets() {
        applyBandInsets(force: true)
    }

    /// A page built before it was mounted had no window to measure against, so
    /// its insets were never written. Appearing is the first moment it can be
    /// laid out correctly — and `applyBandInsets` skips a turn in flight.
    /// (`UIViewController` has no `viewDidMoveToWindow`; that is a `UIView`
    /// method, so `viewDidAppear` is the hook here.)
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refreshBandInsets()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Nothing here touches `page.frame`: `autoresizingMask` already follows
        // this view, and re-asserting a frame mid-turn is what made a page
        // shrink or jump — UIKit owns the geometry of the page it is curling.
        applyBandInsets()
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
    /// The band every page lays its text against, in WINDOW coordinates, taken
    /// once while the reader is at rest and held until the screen or the
    /// margins change. Pages receive a copy; none of them derives its own.
    private var anchoredBandInWindow: CGRect?
    /// The band the paginator must cut against, in the page controller's
    /// coordinates. The host is the only view guaranteed to have a real size.
    var readingBand: CGRect {
        let top = textInsets.top
        let bottom = textInsets.bottom
        // The height is measured from the page's own origin: pages fill the
        // whole sheet, so `bounds` (not the window) is the frame that decides
        // how many lines fit — and the paginator has to cut for exactly that.
        return CGRect(
            x: textInsets.left,
            y: top,
            width: max(view.bounds.width - textInsets.left - textInsets.right, 1),
            height: max(view.bounds.height - top - bottom, 1)
        )
    }
    /// The band, in WINDOW coordinates, every page lays its text out against.
    ///
    /// Frozen on the first pass that has a window and only recomputed when the
    /// screen size or the format's insets actually change — a rotation or a
    /// margin change. Holding it is what keeps the first line at a fixed
    /// distance from the screen edge: the page controller moves a page's origin
    /// on every frame of a turn, and a band derived from that moving origin put
    /// the first line somewhere else on every page.
    var readingBandInWindow: CGRect {
        anchoredBandInWindow ?? computedBandInWindow
    }

    /// The band the screen implies right now, ignoring the frozen copy.
    ///
    /// Separate from `readingBandInWindow` on purpose: the anchoring pass has
    /// to be able to ask "what does the screen say today" — reading the frozen
    /// value there made the anchor compare itself with itself and nothing
    /// (rotation, margin change) ever refreshed it.
    private var computedBandInWindow: CGRect {
        guard let window = view.window else { return readingBand }
        // Built from the WINDOW's own size and the absolute insets, not by
        // converting `readingBand`: converting would add wherever this host
        // happens to sit, and the requirement is 120pt from the SCREEN edge.
        let size = window.bounds.size
        return CGRect(
            x: textInsets.left,
            y: textInsets.top,
            width: max(size.width - textInsets.left - textInsets.right, 1),
            height: max(size.height - textInsets.top - textInsets.bottom, 1)
        )
    }

    /// Re-reads the screen-sized band. Called when the host is at rest and
    /// whenever what the band depends on changes (window size, insets); never
    /// during a turn, where the answer is the one already in use.
    private func anchorReadingBand(force: Bool = false) {
        guard view.window != nil else { return }
        guard force || anchoredBandInWindow == nil else { return }
        let fresh = computedBandInWindow
        guard fresh.width > 1, fresh.height > 1 else { return }
        if let anchored = anchoredBandInWindow,
           abs(anchored.minY - fresh.minY) < 0.5,
           abs(anchored.width - fresh.width) < 0.5,
           abs(anchored.height - fresh.height) < 0.5 {
            return
        }
        anchoredBandInWindow = fresh
        // Pages measure against the host's copy, so a rebase has to reach every
        // page the controller is showing before the ones in the cache.
        for live in controller?.viewControllers ?? [] {
            (live as? PagedPageViewController)?.anchoredBandInWindow = fresh
        }
        for cached in pageCache.values {
            cached.anchoredBandInWindow = fresh
        }
        // A page already on screen has to move to the new band; nothing else in
        // the cache does, they are re-framed when they are shown.
        applyBandInsets(force: true)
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
    /// True while a page turn is running, whether we started it (a side tap)
    /// or the system did (a drag on the page controller). `UIPageViewController`
    /// rejects a `setViewControllers` issued mid-transition — it throws
    /// "Invalid parameter not satisfying: viewController" from
    /// `_flushViewController` and the process aborts. A theme change or a
    /// re-measure arriving during a turn is deflected here and replayed when
    /// the turn finishes.
    private var isTurningPage = false
    /// The last `apply` request that arrived mid-turn, replayed once it settles.
    /// Only the newest one matters: it is an absolute page index, not a delta.
    private var deferredApply: (source: PagedPageSource?, textInsets: UIEdgeInsets, page: Int)?
    /// Invalidates a pending transition watchdog.
    private var turnToken = 0
    /// Invalidates a pending style-switch cover removal.
    private var styleToken = 0
    /// The index to report once the running turn has landed. Bound to the
    /// generation that queued it, so a turn cancelled by teardown or replaced
    /// by a newer one can never report a stale page.
    private var pendingReport: (generation: Int, index: Int)?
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
        // The old controller is about to be destroyed mid-flight; nothing it
        // queued may land on the new one.
        syncGeneration += 1
        turnToken += 1
        isSyncingIndex = false
        isTurningPage = false
        setTurnInFlight(false)
        deferredApply = nil
        pendingReport = nil
        let previous = controller
        // Cover FIRST, then tear anything down: the snapshot has to be of the
        // page as the reader sees it, and releasing a chapter (or removing the
        // controller) before the photograph leaves the cover blank — the very
        // flash it exists to hide.
        styleToken += 1
        let token = styleToken
        let cover = view.snapshotView(afterScreenUpdates: false)
        if let cover {
            cover.frame = view.bounds
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.isUserInteractionEnabled = false
            view.addSubview(cover)
        }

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
        guard let target = makePage(visible) else {
            // Nothing to show. Lifting the cover would expose an empty host, so
            // it stays up and the reader sees the last good page while the log
            // records the failure.
            DiagLog.write("style switch: no page for index=\(visible), cover kept")
            return
        }
        firstPage = target
        currentIndex = visible
        controller?.setViewControllers([target], direction: .forward, animated: false)
        target.view.setNeedsLayout()
        target.view.layoutIfNeeded()
        target.view.setNeedsDisplay()
        // A REAL layer change inside the transaction: an empty transaction's
        // completion fires before anything is committed, which lifted the cover
        // on a page that had not painted yet.
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak cover] in
            guard let self, self.styleToken == token else { return }
            DispatchQueue.main.async { cover?.removeFromSuperview() }
        }
        target.view.layer.setNeedsDisplay()
        target.view.layer.displayIfNeeded()
        CATransaction.commit()
        // Backstop for a completion that never fires.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, weak cover] in
            guard let self, self.styleToken == token else { return }
            cover?.removeFromSuperview()
        }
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
        // `setViewControllers` mid-transition throws "Invalid parameter not
        // satisfying: viewController" from `_flushViewController` and kills
        // the app — a tap while a drag (or the previous tap) is still turning
        // must be dropped, not queued.
        guard let source, !isSyncingIndex, !isTurningPage else { return }
        let total = max(source.pageCount, 1)
        let target = min(max(currentIndex + delta, 0), total - 1)
        guard target != currentIndex, let page = makePage(target) else { return }
        let direction: UIPageViewController.NavigationDirection = delta > 0 ? .forward : .reverse
        currentIndex = target
        isSyncingIndex = true
        syncGeneration += 1
        let syncToken = syncGeneration
        firstPage = page
        isTurningPage = true
        // A programmatic turn owns the page geometry exactly like a drag: a
        // re-inset mid-animation is what made the page flicker.
        setTurnInFlight(true)
        // Report AFTER the turn lands. Reporting first let SwiftUI write the
        // new index back while the controller was still animating, and the
        // `apply` that followed re-seated the page the reader had just left —
        // the "it bounces back one page" report.
        pendingReport = (syncToken, target)
        controller?.setViewControllers([page], direction: direction, animated: true) { [weak self] _ in
            self?.endTurn(generation: syncToken)
        }
        // UIKit does not guarantee the completion runs when a transition is
        // interrupted. Without a backstop a single interrupted turn would hold
        // `isSyncingIndex` forever and every later side tap would be dropped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.endTurn(generation: syncToken)
        }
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
        // Rotation and margin changes land here; a turn in flight does not get
        // its band re-derived (the page controller is the one moving it).
        if !isTurningPage { anchorReadingBand() }
        for page in controller?.viewControllers?.compactMap({ $0 as? PagedPageViewController }) ?? [] {
            page.anchoredBandInWindow = anchoredBandInWindow
            page.layoutSheet()
        }
        // A host that has not been laid out yet has no band. Reporting the 1x1
        // floor would make every paginator cut a whole chapter against a single
        // pixel and then throw that work away on the next pass.
        // The paginator must cut against what the pages will draw in, so it is
        // given the frozen band's inner rectangle — never the host's own size,
        // which is one coordinate system away from it.
        let visibleBand = readingBandInWindow
        let band = CGSize(
            width: max(visibleBand.width, 1),
            height: max(visibleBand.height, 1)
        )
        if band.width > 1, band.height > 1, band != reportedReadingBand {
            reportedReadingBand = band
            onReadingBand?(band)
        }
    }

    /// SwiftUI is taking the reader down.
    func tearDown() {
        // A torn-down host must not answer for a turn it queued: bumping the
        // generation makes every pending completion and backstop a no-op, and
        // the deferred payload goes with them.
        syncGeneration += 1
        turnToken += 1
        deferredApply = nil
        pendingReport = nil
        isTurningPage = false
        isSyncingIndex = false
        setTurnInFlight(false)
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
        // A turn is in flight: either we started an animated swap, or the
        // reader is dragging the page controller's own scroll view. Touching
        // the controller in either case aborts inside UIKit, so remember the
        // request; `endTurn` replays it once the transition settles.
        if isTurningPage {
            deferredApply = (source, textInsets, page)
            DiagLog.write("apply deferred: turn in flight page=\(page)")
            return
        }
        applyNow(source: source, textInsets: textInsets, page: page)
    }

    // MARK: - Data source / delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? PagedPageViewController else { return nil }
        freezeForCurl(current)
        let previous = makePage(current.index - 1)
        return previous
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? PagedPageViewController else { return nil }
        freezeForCurl(current)
        let next = makePage(current.index + 1)
        return next
    }

    /// A drag has started.
    ///
    /// `UIPageViewController` tells us this and nothing else before a turn
    /// completes, and touching the controller in that window aborts inside
    /// UIKit. The lock goes up here rather than in a poll of a private scroll
    /// view, which UIKit is free to change.
    func pageViewController(
        _ pageViewController: UIPageViewController,
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        isTurningPage = true
        setTurnInFlight(true)
        // The incoming page may not be in the cache or the visible list yet.
        for case let page as PagedPageViewController in pendingViewControllers {
            page.isTurnInFlight = true
        }
        // UIKit is not obliged to call `didFinishAnimating` — a transition torn
        // down mid-flight leaves the lock up, and every later `apply` would be
        // deferred forever. The watchdog releases it; `didFinishAnimating`
        // invalidates it by bumping the token.
        turnToken += 1
        let token = turnToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.turnToken == token, self.isTurningPage else { return }
            DiagLog.write("turn watchdog: releasing a stuck transition")
            self.isTurningPage = false
            self.setTurnInFlight(false)
            for child in self.controller?.viewControllers ?? [] {
                (child as? PagedPageViewController)?.refreshBandInsets()
            }
            self.replayDeferredApply()
        }
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        let visible = pageViewController.viewControllers?.first as? PagedPageViewController

        if completed, let visible, !isSyncingIndex, visible.index != currentIndex {
            // The index has to move BEFORE the lock comes down. A deferred
            // `apply` carries the page SwiftUI believed was current, and
            // `endTurn`'s stale-page guard compares against `currentIndex`;
            // releasing the lock first replayed that apply and yanked the
            // reader back to the page they had just left.
            DiagLog.write("page turned: \(currentIndex) -> \(visible.index)")
            (visible.page as? NativeEPUBPageView)?.unfreezeAfterCurl()
            currentIndex = visible.index
            firstPage = visible
            evictPages(keeping: visible.index)
            onPageChanged?(visible.index)
        } else if !completed {
            // The page never left, so nothing on it should stay frozen.
            for page in pageViewController.viewControllers ?? [] {
                guard let content = (page as? PagedPageViewController)?.page else { continue }
                (content as? NativeEPUBPageView)?.unfreezeAfterCurl()
            }
        }
        turnToken += 1
        isTurningPage = false
        // The pages the turn came FROM are not in `viewControllers` any more,
        // and a cancelled one may have been evicted from the cache: unlock them
        // explicitly or they stay frozen for good.
        for previous in previousViewControllers {
            (previous as? PagedPageViewController)?.isTurnInFlight = false
        }
        setTurnInFlight(false)
        // The page is at rest now; recompute against where it really landed.
        for child in pageViewController.viewControllers ?? [] {
            (child as? PagedPageViewController)?.refreshBandInsets()
        }
        replayDeferredApply()
    }

    private func applyNow(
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
        // The band is screen-sized and only the insets feed it, so a margin
        // change has to invalidate the frozen copy before the pages re-frame.
        if !isTurningPage { anchorReadingBand(force: true) }

        for visible in controller?.viewControllers ?? [] {
            guard let sheet = visible as? PagedPageViewController else { continue }
            sheet.anchoredBandInWindow = anchoredBandInWindow
            sheet.layoutSheet()
        }

        let total = max(source?.pageCount ?? 1, 1)
        let clamped = min(max(page, 0), total - 1)
        // A new page source invalidates whatever the controller is showing.
        let needsJump = countChanged || sourceChanged || layoutChanged
            || clamped != currentIndex
        guard needsJump else { return }

        DiagLog.write(
            "apply jump: page=\(clamped) current=\(currentIndex) count=\(countChanged) "
                + "src=\(sourceChanged) layout=\(layoutChanged) turn=\(isTurningPage) curl=\(isCurl)"
        )
        guard let target = makePage(clamped) else { return }
        // Direction must be decided BEFORE the index moves.
        let direction: UIPageViewController.NavigationDirection = clamped >= currentIndex
            ? .forward
            : .reverse
        currentIndex = clamped
        isSyncingIndex = true
        isTurningPage = true
        setTurnInFlight(true)
        firstPage = target

        // Generation, not a bare boolean: UIKit can skip the completion for a
        // non-animated swap, and an old backstop must not clear a newer sync.
        syncGeneration += 1
        let syncToken = syncGeneration
        controller?.setViewControllers([target], direction: direction, animated: false) { [weak self] _ in
            self?.endTurn(generation: syncToken)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.endTurn(generation: syncToken)
        }
    }

    /// One exit from "a turn is running". Clears the flag once per generation
    /// — a stale completion or a fired backstop must not release a newer turn —
    /// then replays whatever `apply` was deflected meanwhile.
    private func endTurn(generation: Int) {
        guard syncGeneration == generation else { return }
        isSyncingIndex = false
        isTurningPage = false
        setTurnInFlight(false)
        // The turn is over: recompute once, against where the page actually
        // came to rest (the frozen pass never saw that).
        for child in controller?.viewControllers ?? [] {
            (child as? PagedPageViewController)?.refreshBandInsets()
        }
        if let report = pendingReport, report.generation == generation {
            pendingReport = nil
            onPageChanged?(report.index)
        }
        // A request captured mid-turn carries the page SwiftUI believed was
        // current — the one the reader has just left. Replaying it would jump
        // back, which is the "it bounces one page" report. Only the content /
        // layout part of such a request still matters; the page index does not.
        if var deferred = deferredApply, deferred.page != currentIndex {
            DiagLog.write("apply dropped stale page=\(deferred.page) current=\(currentIndex)")
            deferred.page = currentIndex
            deferredApply = deferred
        }
        replayDeferredApply()
    }

    /// Runs the `apply` a live turn deflected. One main-queue hop: UIKit
    /// finishes its own bookkeeping (flush, content insets) after the
    /// transition completion returns, and that is when the controller is
    /// safe to talk to again.

    private func replayDeferredApply() {
        guard let deferred = deferredApply else { return }
        deferredApply = nil
        DiagLog.write("apply replayed: page=\(deferred.page)")
        let source = deferred.source
        let insets = deferred.textInsets
        let page = deferred.page
        DispatchQueue.main.async { [weak self] in
            self?.apply(source: source, textInsets: insets, page: page)
        }
    }

    /// Marks every page this host is holding, so none of them re-frames or
    /// re-insets itself while UIKit owns the transition.
    ///
    /// The cache as well as the controller's own list: a page built for the
    /// next turn is not in `viewControllers` yet, and one left at `true` would
    /// never apply its insets again (text glued to the top of the sheet).
    private func setTurnInFlight(_ value: Bool) {
        for child in controller?.viewControllers ?? [] {
            (child as? PagedPageViewController)?.isTurnInFlight = value
        }
        for cached in pageCache.values {
            cached.isTurnInFlight = value
        }
    }

    /// Mounts the content a container host shows behind every page (Readium's
    /// navigator is one view for the whole book).
    /// Idempotent: the representable can rebuild and call this again.
    func setContent(_ content: UIView) {
        guard content.superview !== view else { return }
        // The page controller is built in `viewDidLoad`, and a caller that
        // mounts content before the host has ever laid out would put it IN
        // FRONT of the curl — a live column that never moves, over a page
        // that folds away. Force the load first.
        loadViewIfNeeded()
        content.removeFromSuperview()
        content.frame = view.bounds
        content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if let controllerView = controller?.view, controllerView.superview === view {
            // Under the page controller: the curl folds the page views, so the
            // content they sit on has to be beneath them.
            view.insertSubview(content, belowSubview: controllerView)
        } else {
            view.addSubview(content)
        }
    }

    /// Called when the chrome state changes while a page is alive.
    func updateTextInsets(_ insets: UIEdgeInsets) {
        textInsets = insets
        // The band is a function of the insets, so a new margin has to rebase
        // it here — `viewDidLayoutSubviews` only re-anchors when no anchor
        // exists yet, and an old anchor would keep every page on the previous
        // margin forever.
        if !isTurningPage {
            anchorReadingBand(force: true)
        }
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
            cached.layoutSheet()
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
        pageController.anchoredBandInWindow = anchoredBandInWindow
        pageController.view.setNeedsLayout()
        pageController.view.layoutIfNeeded()
        pageController.layoutSheet()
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
            if let dropped = pageCache.removeValue(forKey: key) {
                // A page dropped while frozen would never thaw: it keeps
                // `isTurnInFlight` and skips its insets forever.
                dropped.isTurnInFlight = false
                guard let page = dropped.page as? NativeEPUBPageView else { continue }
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
            cached.isTurnInFlight = false
            releaseChapter(of: cached)
        }
        pageCache.removeAll()
    }

    /// Pages backed by an out-of-process renderer are frozen to a still before
    /// the system curls them: a live `WKWebView` (or Readium's shared
    /// navigator, which is one view for the whole book) cannot supply a
    /// texture on every frame of a curl. Text and PDF pages draw in-process,
    /// so they are left alone.
    ///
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

}

#endif
