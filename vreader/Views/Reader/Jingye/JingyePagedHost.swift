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

    // 卷曲四项协同（依据：A 栏〈卷曲状态机·补证51〉「见证表全解 / dismantleUIView
    // 自定义 teardown 全序列」与〈卷曲状态机·补证5〉EPUBPageController 字段簇）：
    // `curlSnapshot`（正页栅格）/ `frontPreview`（未就绪时的纸色替身）/
    // `onSnapshotReady`（到达回调）三项挂在每页的快照状态上，第 4 项是
    // `JingyeBackPageController` 的镜像背页（front / mirror）。
    private var pageSnapshots: [Int: JingyePageSnapshot] = [:]
    private let curlBackside = JingyeCurlBacksideCoordinator()
    /// 当前卷曲在飞的背页；nil = 没有卷曲。
    private var activeBackPage: JingyeBackPageController?
    /// 一次会话令牌：dismantleUIView teardown 第 ⑨ 步会把 coordinator 的 UUID
    /// 字段重写成新的随机 UUID（依据：A 栏 teardown 全序列 ⑨），teardown 照做。
    private var curlSessionID = UUID()
    /// 卷曲背页暗度。夜间值（nightCurlDimmingAlpha）由容器按主题传，日间 0。
    /// 依据：JingyeBackPageController 注释里的 day/night 双值。
    var curlDimming: CGFloat = 0

    // 参考卷曲协调器的状态别名（依据：清单项 4/6，规格 §2.4 / A 栏
    // 〈卷曲状态机〉字段 displayedPageID / pendingLogicalDirection /
    // pendingGestureTarget / transitionID / isInteracting / isTapLocked）。
    var displayedPageID: Int { displayed }
    var pendingLogicalDirection: JingyeTurnDirection? {
        guard let target = pendingCurlTarget else { return nil }
        return target >= displayed ? .forward : .reverse
    }
    var pendingGestureTarget: Int? { pendingCurlTarget }
    var isTurningPage: Bool { isTapLocked || transitioning }
    var isInteracting: Bool { transitioning || userDragging || pending }
    /// 旋转/改尺寸时保留的当前页画面（依据：规格 §2.3 / A 栏 rotationSnapshot）。
    private(set) var rotationSnapshot: UIImage?
    /// 就地翻页在飞（依据：清单项 4 / 字段 inPlaceTurnPending）。
    private(set) var inPlaceTurnPending = false
    /// 卷曲前页预备请求队列（依据：规格 §2.3 / 字段 queuedPreloads）。
    private var queuedPreloads: [Int] = []
    private var lastLayoutSize: CGSize = .zero

    var onPageChanged: ((Int) -> Void)?
    /// Detaches everything the pager owns. Called when the reader leaves: a
    /// live UIPageViewController plus its queued callbacks outlive the view it
    /// was added to, and a WKWebView page left mounted keeps its process.
    func tearDown() {
        waitingReplay = nil
        waitingTurn = nil
        idleWork.removeAll()
        userDragging = false
        // 状态全部复位，避免实例被复用时 isBusy/isInteracting 永久为真。
        transitioning = false
        pending = false
        isTapLocked = false
        flushing = false
        boundaryGestureClearToken &+= 1
        boundaryAwaitingGestureEnd = false
        boundaryReported = false
        probeSeatAt = 0
        pendingBoundaryDelta = 0
        pendingBoundaryIndex = -1
        pendingBoundaryToken &+= 1
        turnQueue.removeAll()
        _ = bumpGeneration()
        pager.dataSource = nil
        pager.delegate = nil
        // 卷曲 teardown：释放镜像背页 → 取消每页快照回调并失效 → 清空字典 →
        // 重写会话 UUID。对应 A 栏〈卷曲状态机·补证51〉dismantleUIView 自定义
        // teardown 的「清闭包 / 清回调 / 置空字典 / UUID() 重写 UUID 字段」。
        curlBackside.release()
        activeBackPage = nil
        for state in pageSnapshots.values {
            state.onSnapshotReady = nil
            state.invalidate()
        }
        pageSnapshots.removeAll()
        curlSessionID = UUID()
        rotationSnapshot = nil
        inPlaceTurnPending = false
        queuedPreloads.removeAll()
        lastLayoutSize = .zero
        if let pan = pagingTap { view.removeGestureRecognizer(pan) }
        if let press = longPress { view.removeGestureRecognizer(press) }
        if let probe = touchProbe { view.removeGestureRecognizer(probe) }
        pagingTap = nil
        longPress = nil
        touchProbe = nil
        preparedFronts.removeAll()
        preparedBacks.removeAll()
        source = nil
        onPageChanged = nil
        onBoundary = nil
        onSelectWord = nil
        onLongPressPoint = nil
    }

    /// A word was long-pressed on a page. Same contract as the reference host:
    /// the word range inside the page, the page's character offset and its
    /// text. Only formats that can name a character offset supply it.
    var onSelectWord: ((_ word: NSRange, _ pageOffset: Int, _ pageText: String) -> Void)?
    /// 长按了一个 WebKit 页面：它没法在 UICallback 里同步交出"这个词"，只能把
    /// 落点（host 坐标系）交回宿主，由它异步问页面。纯文本页仍走 onSelectWord。
    var onLongPressPoint: ((CGPoint) -> Void)?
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

    /// 旋转 / 改尺寸：先把当前页画面留成 `rotationSnapshot`，卷曲开始时背页可
    /// 用它兜底，不等 WebView 重绘（依据：清单项 5 / 规格 §2.3 rotationSnapshot）。
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        guard size.width >= 1, size.height >= 1 else { return }
        if lastLayoutSize != .zero, lastLayoutSize != size {
            captureRotationSnapshot()
        }
        lastLayoutSize = size
    }

    private func captureRotationSnapshot() {
        guard let visible = pager.viewControllers?.first,
              let visibleView = visible.view else { return }
        let bounds = visibleView.bounds
        guard bounds.width >= 1, bounds.height >= 1 else { return }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        rotationSnapshot = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            visibleView.layer.render(in: context.cgContext)
        }
    }

    // MARK: - Gestures

    private lazy var gestureDelegate = SimultaneousGestureDelegate()
    private var longPress: UILongPressGestureRecognizer?
    private var pagingTap: ReaderPagingTapGestureRecognizer?
    /// 手指是否在页上的被动观察，供边界判据识别「刚落下、系统 pan 还没 began」
    /// 的那一拍邻居查询。
    private var touchProbe: ReaderTouchProbeRecognizer?
    /// 最近一次落座/结算时刻：此前按下的手指不算新的章界手势。
    private var probeSeatAt: CFAbsoluteTime = 0
    /// 章界邻居查询给出的换章意图：等分页手势的平移方向确认朝外才上报。
    /// data-source 在边界页被问邻居并不代表读者要换章——在章首页往章内
    /// 拖（去下一页）UIKit 也会问 before，之前直接上报就会翻回上一章。
    private var pendingBoundaryDelta = 0
    private var pendingBoundaryIndex = -1
    private var pendingBoundaryToken = 0

    private func cancelPendingBoundary() {
        pendingBoundaryDelta = 0
        pendingBoundaryIndex = -1
        pendingBoundaryToken &+= 1
    }

    private func noteBoundaryQuery(_ delta: Int, index: Int) {
        pendingBoundaryDelta = delta
        pendingBoundaryIndex = index
        pendingBoundaryToken &+= 1
        pollBoundaryDirection(token: pendingBoundaryToken, ticks: 0)
    }

    private func pollBoundaryDirection(token: Int, ticks: Int) {
        guard pendingBoundaryToken == token, pendingBoundaryDelta != 0,
              source?.pageCount ?? 0 > 0, displayed == pendingBoundaryIndex else {
            if pendingBoundaryToken == token { cancelPendingBoundary() }
            return
        }
        let delta = pendingBoundaryDelta
        let dx = touchProbe?.dragTranslationX ?? 0
        let threshold: CGFloat = 10
        let outward = delta > 0 ? dx <= -threshold : dx >= threshold
        let inward = delta > 0 ? dx >= threshold : dx <= -threshold
        if outward {
            DiagLog.write("DIAG hostDir delta=\(delta) dx=\(Int(dx)) tracks=\(touchProbe?.trackCount ?? -1) touching=\(touchProbe?.isTouching ?? false) active=\(Self.hasActiveGesture(in: pager.view)) ticks=\(ticks) sx=\(Int(touchProbe?.newestTrackStartX ?? -1)) cx=\(Int(touchProbe?.newestTrackCurrentX ?? -1))")
            cancelPendingBoundary()
            reportBoundary(delta)
            return
        }
        if inward || ticks >= 300 || !readerTouchInFlight {
            if ticks <= 2 {
                DiagLog.write("DIAG hostCancel delta=\(delta) dx=\(Int(dx)) tracks=\(touchProbe?.trackCount ?? -1) inFlight=\(readerTouchInFlight) ticks=\(ticks)")
            }
            cancelPendingBoundary()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            self?.pollBoundaryDirection(token: token, ticks: ticks + 1)
        }
    }


    /// A side tap turns a page and a centre tap toggles the bar. In curl the
    /// page controller already turns a side tap by itself, so only the centre
    /// is claimed there — answering a side tap as well would advance twice.
    private func installGestures() {
        let tap = ReaderPagingTapGestureRecognizer(target: self, action: #selector(handlePagingTap(_:)))
        tap.delegate = gestureDelegate
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        pagingTap = tap
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        press.minimumPressDuration = 0.5
        press.delegate = gestureDelegate
        view.addGestureRecognizer(press)
        longPress = press
        // 长按选词后抬手不得再被识别为单击（否则底栏被误开关）。
        tap.require(toFail: press)
        makePagePanWaitForLongPress()
        let probe = ReaderTouchProbeRecognizer.passive()
        view.addGestureRecognizer(probe)
        touchProbe = probe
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
        // 卷曲/拖动在飞时不当单击处理，避免轻扫误开关底栏。
        guard !transitioning, !pending, !userDragging, !Self.hasActivePan(in: pager.view) else { return }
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
        // WebKit 页面（EPUB/MD 之外的分页引擎）不能在 gesture 回调里同步取词：
        // 宿主自己装了一整页的 WKWebView，落点交回它，由它异步问页面。
        if let forward = onLongPressPoint {
            forward(gesture.location(in: view))
            return
        }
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
        // A boundary swipe can leave willTransitionTo's flag set without a
        // matching didFinishAnimating (no transition started). Clear it here
        // or `request`/`drainQueue` never run this bind and the new chapter
        // never gets its gesture-owning page controllers. Only once no
        // recogniser is mid-gesture, though: a reflow that lands during a
        // live curl must queue behind it instead of clearing the flag.
        clearStaleDragIfSafe(olderThan: 0)
        self.source = source
        preparedFronts.removeAll()
        preparedBacks.removeAll()
        // 新页表旧快照全部作废：索引已不对应同一页（依据：A 栏 teardown ⑩
        // 清字典语义，列表替换同理）。
        pageSnapshots.removeAll()
        curlBackside.release()
        activeBackPage = nil
        rotationSnapshot = nil
        inPlaceTurnPending = false
        queuedPreloads.removeAll()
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
            self.probeSeatAt = CFAbsoluteTimeGetCurrent()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            // 落页后取一次栅格（依据：A 栏 curlSnapshot / frontPreview /
            // onSnapshotReady 三项协同）。
            self.captureSnapshot(for: clamped, controller: page)
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            // 程序化换页结束后收起拖动标志：即便 setViewControllers 同步
            // 触发过 willTransitionTo，也不能让 userDragging 残留（会卡住
            // request/whenIdle 队列）。真正的拖动在 request 守卫处已入队，
            // 只有 didFinishAnimating 之后才会执行到这里。
            self.userDragging = false
            self.onPageChanged?(clamped)
        }
    }

    /// Moves to `index` without rebuilding the pager. Used when the reader
    /// turned a page (or a chapter landed on a given page): binding would
    /// re-seat the anchor and kill the curl mid-flight.
    func seat(_ index: Int) {
        clearStaleDragIfSafe()
        guard let source, source.pageCount > 0 else { return }
        let clamped = min(max(index, 0), source.pageCount - 1)
        guard clamped != displayed else { return }
        let generation = bumpGeneration()
        request(direction: clamped > displayed ? .forward : .reverse) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  let page = source.makePage(at: clamped) else { return }
            self.displayed = clamped
            self.markFlushing()
            self.probeSeatAt = CFAbsoluteTimeGetCurrent()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            self.captureSnapshot(for: clamped, controller: page)
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            // 程序化换页结束后收起拖动标志：即便 setViewControllers 同步
            // 触发过 willTransitionTo，也不能让 userDragging 残留（会卡住
            // request/whenIdle 队列）。真正的拖动在 request 守卫处已入队，
            // 只有 didFinishAnimating 之后才会执行到这里。
            self.userDragging = false
            self.onPageChanged?(clamped)
        }
    }

    /// Swaps the page list (a chapter measured itself, a stylesheet changed)
    /// while respecting an in-flight curl. `bind` is for the first mount; this
    /// is the one every later re-measure must use, or a measurement landing
    /// mid-turn yanks the pager out from under the reader's finger.
    func rebind(source: JingyePageProviding, index: Int) {
        // Same rule as bind: a reflow arriving mid-curl waits for the gesture
        // to end instead of wiping the drag flag and swapping pages under it.
        clearStaleDragIfSafe(olderThan: 0)
        self.source = source
        preparedFronts.removeAll()
        preparedBacks.removeAll()
        pageSnapshots.removeAll()
        curlBackside.release()
        activeBackPage = nil
        rotationSnapshot = nil
        inPlaceTurnPending = false
        queuedPreloads.removeAll()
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
            self.probeSeatAt = CFAbsoluteTimeGetCurrent()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            self.captureSnapshot(for: clamped, controller: page)
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            // 程序化换页结束后收起拖动标志：即便 setViewControllers 同步
            // 触发过 willTransitionTo，也不能让 userDragging 残留（会卡住
            // request/whenIdle 队列）。真正的拖动在 request 守卫处已入队，
            // 只有 didFinishAnimating 之后才会执行到这里。
            self.userDragging = false
            self.onPageChanged?(clamped)
        }
    }

    /// Re-seats the current page after a source changed its page list under us
    /// (a reflow, a font change): no animation, no reset to page zero.
    func reseat(index: Int) {
        clearStaleDragIfSafe()
        guard let source, source.pageCount > 0 else { return }
        let clamped = min(max(index, 0), source.pageCount - 1)
        guard clamped != displayed || pager.viewControllers?.isEmpty ?? true else { return }
        let generation = bumpGeneration()
        request(direction: clamped >= displayed ? .forward : .reverse) { [weak self] in
            guard let self, self.inputGeneration == generation,
                  let page = source.makePage(at: clamped) else { return }
            self.displayed = clamped
            self.markFlushing()
            self.probeSeatAt = CFAbsoluteTimeGetCurrent()
            self.pager.setViewControllers([page], direction: .forward, animated: false)
            self.scheduleFrontPreparation(around: clamped)
            self.commitSettle()
            self.captureSnapshot(for: clamped, controller: page)
            // A programmatic seat moves the reader just as a turn does. The
            // host used to report only on a user turn, so after opening at a
            // page, a table-of-contents jump or a chapter landing, the
            // container's idea of the current page stayed behind — and the
            // next boundary decision was made from it.
            // 程序化换页结束后收起拖动标志：即便 setViewControllers 同步
            // 触发过 willTransitionTo，也不能让 userDragging 残留（会卡住
            // request/whenIdle 队列）。真正的拖动在 request 守卫处已入队，
            // 只有 didFinishAnimating 之后才会执行到这里。
            self.userDragging = false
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
        cancelPendingBoundary()
        DiagLog.write("DIAG hostReport delta=\(delta) gesture=\(readerGestureUnderway) latch=\(boundaryAwaitingGestureEnd) pages=\(source?.pageCount ?? -1) shown=\(displayed)")
        // UIKit asks for a neighbour more than once per drag, and a chapter
        // load per ask would fire a stack of jumps. At most one report per
        // runloop turn covers both edges: the pager never legitimately crosses
        // two chapter edges in one turn.
        guard !boundaryReported else { return }
        boundaryReported = true
        // 一次手势只换一次章：手指还压在屏幕上时，换章后的新页邻居查询
        // 不能顺着同一次拖动再报边界（否则会来回弹章）。
        boundaryAwaitingGestureEnd = readerTouchInFlight
        if boundaryAwaitingGestureEnd { startBoundaryGestureEndPoll() }
        DispatchQueue.main.async { [weak self] in self?.boundaryReported = false }
        onBoundary?(delta)
    }

    /// True while this runloop turn has already asked for a chapter change.
    private var boundaryReported = false
    /// 同一次按下的手势已经触发过换章，抬手前不再报边界。
    private var boundaryAwaitingGestureEnd = false
    /// Bumped whenever the gesture-end poll is superseded (tearDown).
    private var boundaryGestureClearToken = 0

    /// Clears the per-gesture latch once the finger lifts. The data source is
    /// only asked again while a drag is live, so a latch that waited for the
    /// next boundary query stayed set after the chapter turn and swallowed
    /// every later boundary swipe until some idle query happened.
    private func startBoundaryGestureEndPoll() {
        boundaryGestureClearToken &+= 1
        pollBoundaryGestureEnd(token: boundaryGestureClearToken)
    }

    /// Poll ticks before giving up on the lift-off (150 × 20 ms ≈ 3 s). A
    /// recogniser left stuck in `.began` would otherwise keep a 20 ms timer
    /// alive for good.
    private static let boundaryGesturePollLimit = 150

    private func pollBoundaryGestureEnd(token: Int, ticks: Int = 0) {
        // 20 ms for the first 3 s, then 100 ms; the latch is never dropped
        // while a recogniser is still mid-gesture.
        let delay: TimeInterval = ticks < Self.boundaryGesturePollLimit ? 0.02 : 0.1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.boundaryGestureClearToken == token,
                  self.boundaryAwaitingGestureEnd else { return }
            if self.readerTouchInFlight {
                self.pollBoundaryGestureEnd(token: token, ticks: ticks + 1)
            } else {
                self.boundaryAwaitingGestureEnd = false
            }
        }
    }

    private func requestTurn(by delta: Int) {
        guard let source, source.pageCount > 0, delta != 0, !isTapLocked else { return }
        let direction: JingyeTurnDirection = delta > 0 ? .forward : .reverse
        // 先 bump：边界路径也要让此前排队的 turn 失效（最新输入胜出）。
        let generation = bumpGeneration()
        let raw = displayed + delta
        // Past either end of this resource there is no page to build. That is
        // a chapter boundary, and the owner is the only one that can act on it.
        guard raw >= 0, raw < source.pageCount else {
            waitingReplay = nil
            waitingTurn = nil
            reportBoundary(delta)
            return
        }
        request(direction: direction) { [weak self] in
            guard let self, self.inputGeneration == generation else { return }
            // 排队期间手势卷曲可能已提交到别的页：目标按当前 displayed 重算，
            // 不能用入队时算死的绝对页号（否则把读者拽回旧页/落点错页）。
            let target = self.displayed + delta
            guard target >= 0, target < source.pageCount else {
                self.reportBoundary(delta)
                return
            }
            guard let page = source.makePage(at: target) else { return }
            self.isTapLocked = true
            self.pending = true
            self.inPlaceTurnPending = true
            self.pendingCurlTarget = target
            self.lastTurnID = self.nextTurnID
            self.nextTurnID += 1
            self.transitionID += 1
            let nav: UIPageViewController.NavigationDirection = direction == .forward ? .forward : .reverse
            self.markFlushing()
            self.probeSeatAt = CFAbsoluteTimeGetCurrent()
            self.pager.setViewControllers([page], direction: nav, animated: false)
            self.pending = false
            self.commitTurn(index: target, direction: direction)
            self.captureSnapshot(for: target, controller: page)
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
        idleWork.append(work)
        drainIdle()
    }

    private var idleWork: [() -> Void] = []
    private var idleRetryScheduled = false

    private func drainIdle() {
        clearStaleDragIfSafe(olderThan: 1.5)
        guard !transitioning, !flushing, !userDragging,
              !Self.hasActivePan(in: pager.view), !idleWork.isEmpty else {
            if !idleWork.isEmpty { scheduleIdleRetry() }
            return
        }
        let work = idleWork
        idleWork = []
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // 取出到执行之间又开始了新的 flush/transition：放回队列并定时重试，
            // 避免拆页落在正在卷曲的页上，也避免手势取消不触发 settle 时饿死。
            guard !self.transitioning, !self.flushing, !self.userDragging,
                  !Self.hasActivePan(in: self.pager.view) else {
                self.idleWork.insert(contentsOf: work, at: 0)
                self.scheduleIdleRetry()
                return
            }
            work.forEach { $0() }
        }
    }

    private func scheduleIdleRetry() {
        guard !idleRetryScheduled else { return }
        idleRetryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.idleRetryScheduled = false
            guard !self.idleWork.isEmpty else { return }
            self.drainIdle()
            if !self.idleWork.isEmpty { self.scheduleIdleRetry() }
        }
    }

    private func commitTurn(index: Int, direction: JingyeTurnDirection) {
        displayed = index
        lastDirection = direction
        pendingCurlTarget = nil
        inPlaceTurnPending = false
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
        // 手指正在卷曲（userDragging / pan 在动）时也不能抽走页面：等手势
        // 结束（didFinishAnimating → commitSettle → drainQueue）再执行。
        guard !transitioning, !flushing, !userDragging,
              !Self.hasActivePan(in: pager.view) else {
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
        scheduleQueueRetry()
    }

    private var waitingReplay: (() -> Void)?
    private var queueRetryScheduled = false

    private func drainQueue() {
        // A swipe whose didFinishAnimating never arrives would hold the flag
        // for good and starve every queued turn, so the retried drain lets a
        // long-stale flag go once nothing is mid-gesture.
        clearStaleDragIfSafe(olderThan: 1.5)
        // settle/flush/拖动/手势未结束前不能重放：与 request 同一组安全判据。
        guard !transitioning, !flushing, !userDragging,
              !Self.hasActivePan(in: pager.view) else {
            if waitingReplay != nil { scheduleQueueRetry() }
            return
        }
        guard let work = waitingReplay else { return }
        waitingReplay = nil
        waitingTurn = nil
        work()
    }

    private func scheduleQueueRetry() {
        guard !queueRetryScheduled else { return }
        queueRetryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.queueRetryScheduled = false
            guard self.waitingReplay != nil else { return }
            self.drainQueue()
            if self.waitingReplay != nil { self.scheduleQueueRetry() }
        }
    }

    // MARK: - Neighbour preparation

    /// Keeps both neighbours materialised so a swipe has real views to curl —
    /// the reference primes front/back pages before the gesture, not during it.
    private func scheduleFrontPreparation(around index: Int) {
        guard source != nil else { return }
        if queuedPreloads.last != index { queuedPreloads.append(index) }
        if queuedPreloads.count > 4 { queuedPreloads.removeFirst(queuedPreloads.count - 4) }
        guard !frontPreparationScheduled else { return }
        frontPreparationScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.frontPreparationScheduled = false
            guard let latest = self.queuedPreloads.last else { return }
            self.queuedPreloads.removeAll()
            self.prepareNeighbours(around: latest)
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

    // MARK: - Curl snapshot and mirrored back page

    /// 每页一份快照状态（`curlSnapshot` / `frontPreview` / `onSnapshotReady`）。
    /// 依据：A 栏〈卷曲状态机·补证51〉见证表全解 +〈卷曲状态机·补证5〉
    /// EPUBPageController 字段簇（idx 15 / 19 / 33）。
    private func snapshotState(for index: Int) -> JingyePageSnapshot {
        if let existing = pageSnapshots[index] { return existing }
        let state = JingyePageSnapshot()
        pageSnapshots[index] = state
        return state
    }

    /// 取正页栅格：`curlSnapshot` 给镜像背页，`frontPreview` 是快照未到时的
    /// 纸色替身，`onSnapshotReady` 在到达后把图补进正在卷的背页。
    /// 依据：A 栏〈卷曲状态机·补证51〉2.2 见证表（makeUIView / dismantleUIView）
    /// 与卷曲四项协同的接线。
    private func captureSnapshot(for index: Int, controller: UIViewController) {
        guard let view = controller.view,
              view.bounds.width >= 1, view.bounds.height >= 1 else { return }
        let state = snapshotState(for: index)
        guard !state.isCurlReady else { return }
        let background = source?.pageBackground ?? .systemBackground
        let session = curlSessionID
        state.beginAppearance()
        _ = state.makeFrontPreview(background: background, size: view.bounds.size)
        state.onSnapshotReady = { [weak self] image in
            guard let self, let image, self.curlSessionID == session else { return }
            // 只把图交给仍对着同一张正页的背页；卷到别页不能串图。
            guard let front = self.activeBackPage?.front,
                  self.index(of: front) == index else { return }
            self.curlBackside.attach(snapshot: image)
        }
        state.requestSnapshot(
            of: view,
            scale: view.window?.screen.scale ?? UIScreen.main.scale
        )
        state.endAppearance()
    }

    /// 卷曲开始：把当前正页做成镜像背页（`front` 弱引用 + `mirror` 翻转图）。
    /// 依据：A 栏〈卷曲状态机·补证51〉「EPUBBackPageController: front / mirror」。
    private func beginBackside(for front: UIViewController) {
        curlBackside.release()
        activeBackPage = nil
        let index = index(of: front) ?? displayed
        let state = snapshotState(for: index)
        if state.frontPreview == nil, let view = front.view,
           view.bounds.width >= 1, view.bounds.height >= 1 {
            _ = state.makeFrontPreview(
                background: source?.pageBackground ?? .systemBackground,
                size: view.bounds.size
            )
        }
        activeBackPage = curlBackside.prepare(
            front: front,
            snapshot: state,
            dimming: curlDimming
        )
        // 旋转后的首帧：用旋转前保留的画面先盖住背页（依据：清单项 5）。
        if !state.isCurlReady, let rotationSnapshot {
            activeBackPage?.apply(snapshot: rotationSnapshot)
        }
        // 手势开始时快照可能还没取过：先立纸色背页，图到了由 onSnapshotReady 补。
        captureSnapshot(for: index, controller: front)
    }

    private func endBackside(cancelled: Bool) {
        if cancelled {
            curlBackside.cancelCustomBackside()
        } else {
            curlBackside.release()
        }
        activeBackPage = nil
        inPlaceTurnPending = false
        rotationSnapshot = nil
        lastLayoutSize = view.bounds.size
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
            DiagLog.write("DIAG hostQ before idx=\(index) allows=\(boundaryIsReaderDriven) pages=\(source?.pageCount ?? -1) shown=\(displayed)")
            if boundaryIsReaderDriven { noteBoundaryQuery(-1, index: index) }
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
            DiagLog.write("DIAG hostQ after idx=\(index) allows=\(boundaryIsReaderDriven) pages=\(source.pageCount) shown=\(displayed)")
            if boundaryIsReaderDriven { noteBoundaryQuery(1, index: index) }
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
        dragStartedAt = CFAbsoluteTimeGetCurrent()
        // 被卷起的那一页（当前正页）就是镜像背页的 front（依据：A 栏
        //〈卷曲状态机·补证51〉「EPUBBackPageController: front / mirror」）。
        if let front = pageViewController.viewControllers?.first {
            beginBackside(for: front)
        }
    }

    /// True while a finger-driven curl is in flight. UIKit also asks the data
    /// source for neighbours when it settles a programmatic seat; at a chapter
    /// edge that query used to be read as a reader request to change chapter.
    private var userDragging = false

    /// When `willTransitionTo` last armed `userDragging`, so a flag whose
    /// `didFinishAnimating` never arrived can be told apart from a curl that
    /// is still settling under the reader's finger.
    private var dragStartedAt: CFAbsoluteTime = 0

    /// Drops a stale drag flag without cutting short a live curl: a seat that
    /// cleared `userDragging` outright could take the page out from under a
    /// finger that was still on it (`.began`/`.changed` pan or a settling
    /// transition). Only clear once no recogniser is mid-gesture and the
    /// transition is old enough that its callbacks are not coming.
    private func clearStaleDragIfSafe(olderThan: TimeInterval = 0.5) {
        guard userDragging, !Self.hasActiveGesture(in: pager.view) else { return }
        guard CFAbsoluteTimeGetCurrent() - dragStartedAt > olderThan else { return }
        userDragging = false
    }

    /// True if a pan recognizer in this subtree is mid-drag（只拦拖动，不拦
    /// 内部 tap 识别器，否则底栏单击会被误挡）。
    private static func hasActivePan(in view: UIView) -> Bool {
        for recognizer in view.gestureRecognizers ?? []
        where recognizer is UIPanGestureRecognizer {
            // 只认已真正移动的 pan；.began 在纯点击时也可能出现，会误拦单击。
            if recognizer.state == .changed { return true }
        }
        for sub in view.subviews where hasActivePan(in: sub) { return true }
        return false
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

    /// 章界换成/换回只认读者手势：手指在页上（或刚抬手且这次触摸始于
    /// 最近一次落座之前不算）或系统识别器已进入拖动。落座结算带出的空闲
    /// 邻居查询一律不算换章请求。
    private var boundaryIsReaderDriven: Bool {
        if boundaryAwaitingGestureEnd {
            // 闩锁只看手指/系统手势是否还在进行：新章落座后判据会被落座
            // 时刻压低，不能用它来解闩锁，否则同一根手指仍压着时闩锁被
            // 提前清掉，可以再报一次边界弹回上一章。
            if readerTouchInFlight { return false }
            boundaryAwaitingGestureEnd = false
        }
        // 只认读者手势：落页后 UIKit 的空闲邻居查询（没手指）不是换章请求。
        return readerGestureUnderway
    }

    /// 读者手势在场：系统识别器已进入拖动，或手指正压在这页上（邻居
    /// 查询常先于 `.began` 一拍到达）。落座/结算之前就按下的触摸不能当
    /// 新一轮章界手势，否则它带出来的落页邻居查询会被当成换章再弹回去。
    private var readerGestureUnderway: Bool {
        if Self.hasActiveGesture(in: pager.view) { return true }
        guard let probe = touchProbe, probe.isTouching else { return false }
        return probe.lastTouchBeganAt > probeSeatAt
    }

    /// 有手指在页上或系统分页手势活着（不含落座时刻判定，给闩锁用）。
    private var readerTouchInFlight: Bool {
        Self.hasActiveGesture(in: pager.view) || (touchProbe?.isTouching ?? false)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        pending = false
        userDragging = false
        // 手势刚结束，UIKit 会顺手问一次邻居：这不是读者又要换章。
        let visible = pageViewController.viewControllers?.first
        if completed, let index = visible.flatMap(index(of:)) {
            endBackside(cancelled: false)
            commitTurn(index: index, direction: index >= displayed ? .forward : .reverse)
            if let visible {
                captureSnapshot(for: index, controller: visible)
            }
            return
        }
        // Cancelled: the reader stays where they were, and the neighbour
        // caches are rebuilt around the page they are actually looking at.
        endBackside(cancelled: true)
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
