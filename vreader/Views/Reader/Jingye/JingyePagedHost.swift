// Purpose: 照抄静页阅读的「系统 UIPageViewController(.pageCurl) + 真实页面视图」
// 容器：每页是一个真页面控制器，拖动跟手来自系统内建手势，不截图、不自绘。
//
// 为什么自己写而不是复用 Readium 的导航器：Readium 的 EPUBNavigatorViewController
// 自带横向平移和它自己的分页几何，和「系统卷曲每页一个真页面」抢同一套布局，
// 白屏、收缩、跳动都出在那次冲突里。这里系统控件就是阅读器本身。
//
// 字段名逐字取自 ReaderCurlContainerController 的字段区（__TEXT 0x1009b3040..）：
// parent / host / lastTurnID / pages / reusedPageCount / safeArea / pending /
// transitioning / turnQueue / inputGeneration / turnRevision / dragOrigin / tempo /
// programmaticAnimating / programmaticTarget / inPlaceTurnPending / queuedPreloads /
// ramp / rampStart / rampFrom / rampTo / lastDirection / nativeGeneration /
// waitingTurn / displayed / pendingCurlTarget / resources
//
// @coordinates-with: JingyeTextPagedView.swift

#if canImport(UIKit)
import UIKit

/// One page of a book. A page is a plain view the page controller can hold —
/// the system curls the real thing, never a screenshot.
@MainActor
protocol JingyePageProviding: AnyObject {
    /// Total pages. Growing this is how a book appends a chapter.
    var pageCount: Int { get }
    /// Builds the page at `index`, or nil when it does not exist yet.
    func makePage(at index: Int) -> UIViewController?
    /// Page background, so a curl's underside is paper rather than a hole.
    var pageBackground: UIColor { get }
}

/// Which way a turn goes. One value per gesture kind, as in the reference:
/// a tap, a drag, a programmatic jump and a queued replay all arrive here.
enum JingyeTurnDirection {
    case forward
    case reverse
}

/// Walks a page source with the system curl.
///
/// The turn model follows the reference's four-state machine:
///   displayed → pending (gesture acknowledged) → transitioning (callback in
///   flight) → displayed, with `turnQueue` holding anything that arrived while
///   transitioning rather than dropping it.
@MainActor
final class JingyePagedHost: UIViewController,
    UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    // MARK: - Reference-shaped state

    private let pager: UIPageViewController
    private(set) weak var source: JingyePageProviding?
    /// The page the reader is looking at. Called `displayed` in the reference.
    private(set) var displayed: Int = 0
    /// The reader's current page, for a pager swap that must keep it.
    var currentIndex: Int { displayed }
    /// Incremented for every turn the reader starts or asks for. A queued
    /// replay carries the generation it was created under, and a stale one is
    /// dropped instead of executed against a page that already moved.
    private var inputGeneration: Int = 0
    /// Incremented whenever the settled page is committed.
    private var turnRevision: Int = 0
    /// Turns that arrived mid-transition, in arrival order.
    private var turnQueue: [JingyeTurnDirection] = []
    /// A `setViewControllers` is in flight; `_flushViewController` asserts if a
    /// second one lands before UIKit finishes with the first.
    private var transitioning = false
    /// True from the moment a gesture is acknowledged until it completes or is
    /// cancelled; the reference's `pending`.
    private var pending = false
    /// A request that arrived mid-turn; replayed once the pager settles.
    private var waitingTurn: JingyeTurnDirection?
    /// The page a queued turn is aiming at.
    private var pendingCurlTarget: Int?
    /// Moved once per interruptible turn — a completion carrying an older
    /// number belongs to a turn that has already been superseded.
    private var nativeGeneration: Int = 0
    /// Id of the turn currently animating.
    private var lastTurnID: Int = 0
    private var nextTurnID: Int = 1
    /// Incremented for every transition the pager starts (system gesture or
    /// our own swap). A completion that arrives with a newer id than the one it
    /// was armed under belongs to a transition UIKit already superseded, and
    /// acting on it is what yanks the page back mid-curl.
    private var transitionID: Int = 0
    /// Set for the length of a tap-driven turn. A second tap during that window
    /// is dropped, not queued: two taps are one intent, and the second one
    /// landing after the first completes turns two pages.
    private var isTapLocked = false
    /// Where the last successful turn went, so a backwards drag can reuse it.
    private var lastDirection: JingyeTurnDirection = .forward

    // The reference keeps its two neighbours materialised before the gesture,
    // not during it: `preparedFronts` / `preparedBacks` plus a scheduling flag
    // and a cold-page branch. Page identity is the index; a dictionary keeps
    // the lookup O(1) the same way the reference's page list does.
    private var preparedFronts: [Int: UIViewController] = [:]
    private var preparedBacks: [Int: UIViewController] = [:]
    private var frontPreparationScheduled = false

    var onPageChanged: ((Int) -> Void)?
    /// Detaches everything the pager owns. Called when the reader leaves: a
    /// live UIPageViewController plus its queued callbacks outlive the view it
    /// was added to, and a WKWebView page left mounted keeps its process.
    func tearDown() {
        waitingReplay = nil
        waitingTurn = nil
        idleWork.removeAll()
        userDragging = false
        _ = bumpGeneration()
        pager.dataSource = nil
        pager.delegate = nil
        if let pan = pagingTap { view.removeGestureRecognizer(pan) }
        if let press = longPress { view.removeGestureRecognizer(press) }
        pagingTap = nil
        longPress = nil
        preparedFronts.removeAll()
        preparedBacks.removeAll()
        source = nil
        onPageChanged = nil
        onBoundary = nil
        onSelectWord = nil
    }

    /// A word was long-pressed on a page. Same contract as the reference host:
    /// the word range inside the page, the page's character offset and its
    /// text. Only formats that can name a character offset supply it.
    var onSelectWord: ((_ word: NSRange, _ pageOffset: Int, _ pageText: String) -> Void)?
    /// Fires when a turn is asked for past the last page (or before the first).
    /// The page list only knows this resource's pages, so a boundary is where
    /// the reader means "next chapter", not "nothing".
    var onBoundary: ((Int) -> Void)?
    /// False while the source still has no pages (a chapter is loading).
    var isReady: Bool = true

    // MARK: - Init

    init() {
        pager = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: UIPageViewController.SpineLocation.min.rawValue]
        )
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        pager.dataSource = self
        pager.delegate = self
        pager.isDoubleSided = false
        pager.view.backgroundColor = .clear
        pager.view.frame = view.bounds
        pager.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addChild(pager)
        view.addSubview(pager.view)
        pager.didMove(toParent: self)
        installGestures()
    }

    // MARK: - Gestures

    private lazy var gestureDelegate = SimultaneousGestureDelegate()
    private var longPress: UILongPressGestureRecognizer?
    private var pagingTap: ReaderPagingTapGestureRecognizer?

    /// A side tap turns a page and a centre tap toggles the bar. In curl the
    /// page controller already turns a side tap by itself, so only the centre
    /// is claimed there — answering a side tap as well would advance twice.
    private func installGestures() {
        let tap = ReaderPagingTapGestureRecognizer(target: self, action: #selector(handlePagingTap(_:)))
        tap.delegate = gestureDelegate
        view.addGestureRecognizer(tap)
        pagingTap = tap
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        press.minimumPressDuration = 0.5
        press.delegate = gestureDelegate
        view.addGestureRecognizer(press)
        longPress = press
        makePagePanWaitForLongPress()
    }

    /// The page pan must wait for a deliberate press, or word selection is
    /// lost to the controller before the long press can begin. Re-applied on
    /// every install: a controller swap brings a brand-new pan.
    private func makePagePanWaitForLongPress() {
        guard let longPress else { return }
        for recognizer in pager.view.gestureRecognizers ?? []
        where recognizer is UIPanGestureRecognizer {
            recognizer.require(toFail: longPress)
        }
    }

    @objc private func handlePagingTap(_ gesture: ReaderPagingTapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let point = gesture.location(in: view)
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        // This host always drives the system curl pager: UIKit answers a side
        // tap itself, so only the centre region is ours to claim. Answering a
        // side tap as well would advance two pages.
        let region = readerTapRegion(at: point, in: bounds)
        guard region == .toggleChrome else {
            postReaderTapRegion(at: point, in: bounds)
            return
        }
        switch region {
        case .previous: turn(by: -1)
        case .next: turn(by: 1)
        case .toggleChrome: postReaderTapRegion(at: point, in: bounds)
        case nil: break
        }
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, !transitioning, !pending else { return }
        // Resolve the page through the containment chain: during a curl UIKit
        // can hand back a wrapper, and the touch belongs to whatever page is
        // actually on screen, not necessarily `viewControllers.first`'s own
        // type.
        guard let visible = pager.viewControllers?.first,
              var content = visible as? JingyeSelectablePageProviding
        else { return }
        if let index = index(of: visible), let source,
           let page = source.makePage(at: index) as? JingyeSelectablePageProviding {
            content = page
        }
        guard let selectable = content.selectableView else { return }
        let point = gesture.location(in: selectable)
        guard let word = selectable.wordRange(at: point) else { return }
        selectable.highlight(word)
        let text = content.pageTextForSelection ?? ""
        onSelectWord?(word, content.pageCharacterOffset ?? 0, text)
    }

    // MARK: - Binding

    /// Installs a source and shows `index`. Called on first open, on a chapter
    /// append and on a re-layout; the page controller itself is NOT rebuilt, so
    /// a reflow does not throw the reader back to the top of the book.
    func bind(source: JingyePageProviding?, index: Int) {
        settledAt = CFAbsoluteTimeGetCurrent()
        userDragging = false
        self.source = source
        preparedFronts.removeAll()
        preparedBacks.removeAll()
        // A fresh list invalidates anything queued against the old one; a
        // replay built from a stale page number must not survive the swap.
        let generation = bumpGeneration()
        waitingReplay = nil
        waitingTurn = nil
        guard let source, source.pageCount > 0 else { return }
        // A relayout that fires twice in one runloop (rotation + a type
        // change, say) would otherwise issue a second swap while UIKit is
        // still flushing the first — `_flushViewController` aborts on that.
        request(direction: .forward) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  source.pageCount > 0 else { return }
            // Clamp inside the queued work: a chapter measured itself while
            // this waited, so the count it would have used is already stale
            // and `makePage` on the old index comes back nil — a blank page
            // with nothing left to retry.
            let clamped = min(max(index, 0), source.pageCount - 1)
            guard let page = source.makePage(at: clamped) else { return }
            self.displayed = clamped
            self.pager.view.backgroundColor = source.pageBackground
            self.markFlushing()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            self.onPageChanged?(clamped)
        }
    }

    /// Moves to `index` without rebuilding the pager. Used when the reader
    /// turned a page (or a chapter landed on a given page): binding would
    /// re-seat the anchor and kill the curl mid-flight.
    func seat(_ index: Int) {
        // A programmatic seat supersedes any curl the reader had in flight:
        // UIKit will not call `didFinishAnimating` for it, so the drag flag
        // has to be cleared here or the next neighbour query at an edge
        // would be read as a request to change chapter.
        userDragging = false
        guard let source, source.pageCount > 0 else { return }
        let clamped = min(max(index, 0), source.pageCount - 1)
        guard clamped != displayed else { return }
        let generation = bumpGeneration()
        request(direction: clamped > displayed ? .forward : .reverse) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  let page = source.makePage(at: clamped) else { return }
            self.displayed = clamped
            self.markFlushing()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            self.onPageChanged?(clamped)
        }
    }

    /// Swaps the page list (a chapter measured itself, a stylesheet changed)
    /// while respecting an in-flight curl. `bind` is for the first mount; this
    /// is the one every later re-measure must use, or a measurement landing
    /// mid-turn yanks the pager out from under the reader's finger.
    func rebind(source: JingyePageProviding, index: Int) {
        settledAt = CFAbsoluteTimeGetCurrent()
        userDragging = false
        self.source = source
        preparedFronts.removeAll()
        preparedBacks.removeAll()
        // A new list invalidates anything queued against the old one; a replay
        // built from a stale page number must not survive the swap, and the
        // generation it captured is this very bump, so the guard alone would
        // let it through.
        waitingReplay = nil
        waitingTurn = nil
        let generation = bumpGeneration()
        request(direction: .forward) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  source.pageCount > 0 else { return }
            let clamped = min(max(index, 0), source.pageCount - 1)
            guard let page = source.makePage(at: clamped) else { return }
            self.displayed = clamped
            self.pager.view.backgroundColor = source.pageBackground
            self.markFlushing()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            self.onPageChanged?(clamped)
        }
    }

    /// Re-seats the current page after a source changed its page list under us
    /// (a reflow, a font change): no animation, no reset to page zero.
    func reseat(index: Int) {
        settledAt = CFAbsoluteTimeGetCurrent()
        userDragging = false
        guard let source, source.pageCount > 0 else { return }
        let clamped = min(max(index, 0), source.pageCount - 1)
        guard clamped != displayed || pager.viewControllers?.isEmpty ?? true else { return }
        let generation = bumpGeneration()
        request(direction: clamped >= displayed ? .forward : .reverse) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  let page = source.makePage(at: clamped) else { return }
            self.displayed = clamped
            self.markFlushing()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            self.onPageChanged?(clamped)
        }
    }

    /// One turn from a side tap. Swipes are handled by the system.
    func turn(by delta: Int) {
        requestTurn(by: delta)
    }

    /// The reader asked for the next/previous page and there is none inside
    /// this resource. Reported upward so a chapter can be loaded; the page
    /// list cannot do that itself.
    func reportBoundary(_ delta: Int) {
        // UIKit asks for a neighbour more than once per drag, and a chapter
        // load per ask would fire a stack of jumps. At most one report per
        // runloop turn covers both edges: the pager never legitimately crosses
        // two chapter edges in one turn.
        guard !boundaryReported else { return }
        boundaryReported = true
        DispatchQueue.main.async { [weak self] in self?.boundaryReported = false }
        onBoundary?(delta)
    }

    /// True while this runloop turn has already asked for a chapter change.
    private var boundaryReported = false

    private func requestTurn(by delta: Int) {
        guard let source, source.pageCount > 0, delta != 0, !isTapLocked else { return }
        let raw = displayed + delta
        // Past either end of this resource there is no page to build. That is
        // a chapter boundary, and the owner is the only one that can act on it.
        guard raw >= 0, raw < source.pageCount else {
            reportBoundary(delta)
            return
        }
        let target = raw
        let direction: JingyeTurnDirection = delta > 0 ? .forward : .reverse
        let generation = bumpGeneration()
        request(direction: direction) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  let page = source.makePage(at: target) else { return }
            self.isTapLocked = true
            self.pending = true
            self.pendingCurlTarget = target
            self.lastTurnID = self.nextTurnID
            self.nextTurnID += 1
            self.transitionID += 1
            let nav: UIPageViewController.NavigationDirection = direction == .forward ? .forward : .reverse
            self.markFlushing()
            self.pager.setViewControllers([page], direction: nav, animated: false)
            self.pending = false
            self.commitTurn(index: target, direction: direction)
        }
    }

    // MARK: - Turn bookkeeping

    private func bumpGeneration() -> Int {
        inputGeneration += 1
        return inputGeneration
    }

    /// One main-queue hop: UIKit finishes its own bookkeeping after the
    /// transition callback returns, and that is when the pager is safe to talk
    /// to again. Clearing both flags in the same hop is what stops the next
    /// `setViewControllers` from landing inside `_flushViewController`.
    private func commitSettle() {
        transitioning = true
        nativeGeneration += 1
        let token = nativeGeneration
        DispatchQueue.main.async { [weak self] in
            guard let self, self.nativeGeneration == token else { return }
            self.transitioning = false
            self.pending = false
            self.isTapLocked = false
            self.drainQueue()
            self.drainIdle()
        }
    }

    /// True while a turn or a flush is still settling: the page UIKit reports
    /// as current is then not necessarily the one the reader is on.
    var isBusy: Bool { transitioning || flushing }

    /// Runs `work` once no curl or flush is in flight. A rebuild used a bare
    /// `Task { @MainActor }` hop to tear down the old pages, which can run
    /// while UIKit still curls one of them — the page it renders goes white.
    func whenIdle(_ work: @escaping () -> Void) {
        guard !transitioning, !flushing else {
            idleWork.append(work)
            return
        }
        DispatchQueue.main.async(execute: work)
    }

    private var idleWork: [() -> Void] = []

    private func drainIdle() {
        guard !transitioning, !flushing, !idleWork.isEmpty else { return }
        let work = idleWork
        idleWork = []
        DispatchQueue.main.async {
            work.forEach { $0() }
        }
    }

    private func commitTurn(index: Int, direction: JingyeTurnDirection) {
        displayed = index
        lastDirection = direction
        pendingCurlTarget = nil
        turnRevision += 1
        onPageChanged?(index)
        scheduleFrontPreparation(around: index)
        commitSettle()
    }

    private func request(direction: JingyeTurnDirection, _ work: @escaping () -> Void) {
        // `setViewControllers` flushes synchronously inside UIKit's queuing
        // scroll view, and a second call before that flush returns trips
        // `_flushViewController`'s assertion — the crash the old host died of.
        // A turn therefore waits for the next runloop, which is also when a
        // SwiftUI-driven update can no longer land inside the flush.
        guard !transitioning, !flushing else {
            enqueue(direction, work)
            return
        }
        work()
    }

    /// True from the moment a controller swap is issued until the next
    /// runloop turn, i.e. while UIKit may still be flushing that swap.
    private var flushing = false

    /// Wraps every controller swap: the pager is off limits until the flush
    /// it triggers has returned, and a queued turn is replayed after it.
    private func markFlushing() {
        flushing = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.flushing = false
            // The swap brought a new page controller, and with it a new pan:
            // re-establish the long-press dependency or selection is lost.
            self.makePagePanWaitForLongPress()
            self.drainQueue()
            self.drainIdle()
        }
    }

    private func enqueue(_ direction: JingyeTurnDirection, _ work: @escaping () -> Void) {
        // One queued turn is kept, matching `waitingTurn`: only the last thing
        // the reader asked for is still wanted once the pager is free.
        waitingTurn = direction
        waitingReplay = work
    }

    private var waitingReplay: (() -> Void)?

    private func drainQueue() {
        guard let work = waitingReplay else { return }
        waitingReplay = nil
        waitingTurn = nil
        work()
    }

    // MARK: - Neighbour preparation

    /// Keeps both neighbours materialised so a swipe has real views to curl —
    /// the reference primes front/back pages before the gesture, not during it.
    private func scheduleFrontPreparation(around index: Int) {
        guard source != nil, !frontPreparationScheduled else { return }
        frontPreparationScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.frontPreparationScheduled = false
            self.prepareNeighbours(around: index)
        }
    }

    private func prepareNeighbours(around index: Int) {
        guard let source else { return }
        preparedFronts = preparedFronts.filter { $0.key == index - 1 }
        preparedBacks = preparedBacks.filter { $0.key == index + 1 }
        if index > 0, preparedFronts[index - 1] == nil,
           let page = source.makePage(at: index - 1) {
            preparedFronts[index - 1] = page
        }
        if index + 1 < source.pageCount, preparedBacks[index + 1] == nil,
           let page = source.makePage(at: index + 1) {
            preparedBacks[index + 1] = page
        }
    }

    // MARK: - Data source

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let index = index(of: viewController) else { return nil }
        guard index > 0 else {
            // Only a drag past the edge is a chapter change. UIKit also asks
            // for the neighbour while it settles a seat — reporting then made
            // landing on page 0 turn straight back to the previous chapter,
            // whose last page turned straight forward again: an endless flip.
            if boundaryIsReaderDriven { reportBoundary(-1) }
            return nil
        }
        if let prepared = preparedFronts[index - 1] { return prepared }
        return source?.makePage(at: index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let index = index(of: viewController), let source else { return nil }
        guard index + 1 < source.pageCount else {
            if boundaryIsReaderDriven { reportBoundary(1) }
            return nil
        }
        if let prepared = preparedBacks[index + 1] { return prepared }
        return source.makePage(at: index + 1)
    }

    /// UIKit hands the data source whatever controller it is wrapping, which
    /// during a curl is not always the instance we made — so the lookup walks
    /// the containment chain instead of trusting the concrete type.
    private func index(of controller: UIViewController) -> Int? {
        var candidate: UIViewController? = controller
        while let current = candidate {
            if let page = current as? JingyePageController { return page.pageIndex }
            candidate = current.parent
        }
        return nil
    }

    // MARK: - Delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        userDragging = true
    }

    /// True while a finger-driven curl is in flight. UIKit also asks the data
    /// source for neighbours when it settles a programmatic seat; at a chapter
    /// edge that query used to be read as a reader request to change chapter.
    private var userDragging = false

    /// Whether the reader themselves is turning the page right now: either a
    /// curl transition is under way, or the curl pan is live under a finger.
    /// A neighbour query that answers false is UIKit settling a seat.
    private var readerIsTurning: Bool {
        if userDragging { return true }
        return Self.hasActiveGesture(in: pager.view)
    }

    /// True if any recognizer in this subtree is mid-gesture. The curl pager
    /// keeps its recognisers on its own view and on private subviews; checking
    /// only `pager.view.gestureRecognizers` missed the drag and the boundary
    /// query that comes with it.
    private static func hasActiveGesture(in view: UIView) -> Bool {
        for recognizer in view.gestureRecognizers ?? []
        where recognizer.state == .began || recognizer.state == .changed {
            return true
        }
        for sub in view.subviews where hasActiveGesture(in: sub) {
            return true
        }
        return false
    }

    /// When the pager last settled a page change of its own. UIKit asks the
    /// data source for neighbours right after that; at a chapter edge such a
    /// query is the pager's bookkeeping, not the reader asking for a chapter.
    private var settledAt: CFAbsoluteTime = 0

    /// A boundary only counts if a finger is on the page or the pager has had
    /// time to finish its own housekeeping since the last page change.
    private var boundaryIsReaderDriven: Bool {
        readerIsTurning || CFAbsoluteTimeGetCurrent() - settledAt > 0.8
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        pending = false
        userDragging = false
        let visible = pageViewController.viewControllers?.first
        if completed, let index = visible.flatMap(index(of:)) {
            commitTurn(index: index, direction: index >= displayed ? .forward : .reverse)
            return
        }
        // Cancelled: the reader stays where they were, and the neighbour
        // caches are rebuilt around the page they are actually looking at.
        pendingCurlTarget = nil
        scheduleFrontPreparation(around: displayed)
        // Nothing may touch the pager until UIKit has finished flushing —
        // issuing `setViewControllers` inside this callback is exactly the
        // `_flushViewController` assertion that killed the app.
        commitSettle()
    }
}

/// A page that can name the word under a point and paint a selection highlight.
/// Only formats that draw their own text (TXT/MD via Core Text) can answer;
/// EPUB pages are WebKit-rendered and select through their own bridge.
@MainActor
protocol SelectablePageView: UIView {
    func wordRange(at point: CGPoint) -> NSRange?
    func highlight(_ range: NSRange)
}

/// What the paging host needs from a page to run a long-press selection.
@MainActor
protocol JingyeSelectablePageProviding {
    var selectableView: SelectablePageView? { get }
    /// The page's first character inside the whole document.
    var pageCharacterOffset: Int? { get }
    /// The page's text, for the selection card.
    var pageTextForSelection: String? { get }
}

/// One page the system curls. Holds a real content view, never a bitmap.
@MainActor
class JingyePageController: UIViewController {
    let pageIndex: Int

    init(index: Int) {
        pageIndex = index
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }
}

#endif
