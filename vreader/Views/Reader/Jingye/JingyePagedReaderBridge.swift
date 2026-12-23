// Purpose: 把 JingyeTextPagedView（Core Text 手绘页 + 系统卷曲）接到 SwiftUI 阅读器上。
//
// 为什么另起一个桥而不复用已删除的旧桥：旧桥的宿主会把 navigator 的页列表
// 和页面缓存各管一遍，两套索引在换章时错位，白屏就是从那里出来的。新桥只做
// 三件事：按阅读带切页、把当前页交给系统卷、把翻页结果写回 uiState。
//
// 分页几何：首行固定 ReaderTextMetrics.firstLineTop，底部用
// ReaderBottomChrome.textBottomReserve，左右取 config.pageMargin —— 与
// 反汇编规格 4.1 的 textFrame / canvasSize / baseOffset 一致。
//
// @coordinates-with: JingyeTextPagedView.swift, JingyePagedHost.swift,
//   TXTReaderContainerView+Paged.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

struct JingyePagedTextView: UIViewControllerRepresentable {
    /// Kept in the signature so the call site reads the same as the old bridge;
    /// paging is driven by `JingyeTextPagedView`'s own Core Text cut, which is
    /// the reference's model, so the navigator's page list is not consulted.
    let navigator: NativeTextPageNavigator?
    let fullAttributedText: NSAttributedString?
    let config: TXTViewConfig
    let currentPage: Int
    let isCurl: Bool
    let onPageChanged: (Int) -> Void
    /// How many pages the surface cut the chapter into.
    var onPageCount: ((Int) -> Void)? = nil
    /// First UTF-16 offset of the page now on screen, in document coordinates.
    var onOffsetChanged: ((Int) -> Void)? = nil
    /// Temporary search/navigation highlight, in whole-document UTF-16 offsets.
    var highlightRange: NSRange? = nil
    /// A document offset the pager must land on (chapter landing, TOC, search),
    /// and the token that request carries. The request is consumed only when
    /// the pager actually lands, so an ordinary page turn reporting its own
    /// offset cannot swallow a jump that has not run yet.
    var jumpOffset: Int? = nil
    var jumpToken: Int = 0
    /// Fires once the host knows its real reading band.
    let onReadingBand: (CGSize) -> Void
    /// Fires when the jump request with this token has actually landed. The
    /// container clears its pending jump ONLY on this, so an offset report
    /// from a previous page turn cannot wipe a request that has not run yet.
    var onJumpLanded: ((Int) -> Void)? = nil

    func makeUIViewController(context: Context) -> JingyePagedReaderController {
        let controller = JingyePagedReaderController()
        controller.onPageChanged = onPageChanged
        controller.onReadingBand = onReadingBand
        controller.onPageCount = onPageCount
        controller.onOffsetChanged = onOffsetChanged
        controller.onJumpLanded = onJumpLanded
        // A jump has to be parked before layout: a chapter swap creates a
        // fresh page source inside apply, and without the pending jump it
        // would first seat the stale page and only then snap (the jump on
        // every chapter switch).
        if let offset = jumpOffset {
            controller.seedJump(offset: offset, token: jumpToken)
        }
        controller.apply(
            attributed: fullAttributedText,
            config: config,
            page: currentPage,
            isCurl: isCurl,
            highlightRange: highlightRange
        )
        return controller
    }

    func updateUIViewController(_ controller: JingyePagedReaderController, context: Context) {
        controller.onPageChanged = onPageChanged
        controller.onReadingBand = onReadingBand
        controller.onPageCount = onPageCount
        controller.onOffsetChanged = onOffsetChanged
        controller.onJumpLanded = onJumpLanded
        if let offset = jumpOffset {
            controller.seedJump(offset: offset, token: jumpToken)
        }
        controller.apply(
            attributed: fullAttributedText,
            config: config,
            page: currentPage,
            isCurl: isCurl,
            highlightRange: highlightRange
        )
        // A re-layout inside apply already resolved the parked jump. Only
        // jump immediately when the page source already holds this text:
        // a chapter swap delivers the new jump before the new chapter text
        // is rendered, and seating it on the old source would land a page in
        // the old chapter and clear the pending jump.
        if controller.hasPendingJump, controller.holdsText(fullAttributedText) {
            controller.requestJump(offset: jumpOffset, token: jumpToken)
        }
    }

    static func dismantleUIViewController(
        _ controller: JingyePagedReaderController,
        coordinator: ()
    ) {
        controller.tearDown()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {}
}

/// Hosts either the system curl pager or the scroll pager, and switches between
/// them on the spot — turning the setting must not need a reopen.
@MainActor
final class JingyePagedReaderController: UIViewController {

    var onPageChanged: ((Int) -> Void)?
    var onReadingBand: ((CGSize) -> Void)?
    var onPageCount: ((Int) -> Void)?
    var onOffsetChanged: ((Int) -> Void)?
    var onJumpLanded: ((Int) -> Void)?

    private let curlHost = JingyePagedHost()
    private var scrollPager: UIPageViewController?
    private var scrollTap: ReaderPagingTapGestureRecognizer?
    /// A slide-pager transition is running; a tap must not swap its controllers.
    private var scrollTransitionActive = false
    private lazy var scrollGestureDelegate = SimultaneousGestureDelegate()
    /// 手指是否在平移 pager 上的被动观察（判据同宿主）。
    private var scrollTouchProbe: ReaderTouchProbeRecognizer?
    /// 最近一次落座/结算时刻：此前按下的触摸不算新的章界手势。
    private var scrollSeatAt: CFAbsoluteTime = 0
    /// 章界邻居查询的换章意图：等平移手势方向确认朝外才上报（章首页
    /// 往章内拖也会被问 before，不能直接换章）。
    private var pendingBoundaryDelta = 0
    private var pendingBoundaryIndex = -1
    private var pendingBoundaryToken = 0

    private func cancelPendingBoundary() {
        pendingBoundaryDelta = 0
        pendingBoundaryIndex = -1
        pendingBoundaryToken &+= 1
    }

    private func noteScrollBoundaryQuery(_ delta: Int, index: Int) {
        pendingBoundaryDelta = delta
        pendingBoundaryIndex = index
        pendingBoundaryToken &+= 1
        pollScrollBoundaryDirection(token: pendingBoundaryToken, ticks: 0)
    }

    private func pollScrollBoundaryDirection(token: Int, ticks: Int) {
        guard pendingBoundaryToken == token, pendingBoundaryDelta != 0 else { return }
        guard pageSource?.pageCount ?? 0 > 0, livePageIndex() == pendingBoundaryIndex else {
            if pendingBoundaryToken == token { cancelPendingBoundary() }
            return
        }
        let delta = pendingBoundaryDelta
        let dx = scrollTouchProbe?.dragTranslationX ?? 0
        let threshold: CGFloat = 10
        let outward = delta > 0 ? dx <= -threshold : dx >= threshold
        let inward = delta > 0 ? dx >= threshold : dx <= -threshold
        if outward {
            DiagLog.write("DIAG brDir delta=\(delta) dx=\(Int(dx)) tracks=\(scrollTouchProbe?.trackCount ?? -1) touching=\(scrollTouchProbe?.isTouching ?? false) ticks=\(ticks)")
            cancelPendingBoundary()
            reportScrollBoundary(delta)
            return
        }
        if inward || ticks >= 300 || !scrollTouchInFlight {
            if ticks <= 2 {
                DiagLog.write("DIAG brCancel delta=\(delta) dx=\(Int(dx)) tracks=\(scrollTouchProbe?.trackCount ?? -1) inFlight=\(scrollTouchInFlight) ticks=\(ticks)")
            }
            cancelPendingBoundary()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            self?.pollScrollBoundaryDirection(token: token, ticks: ticks + 1)
        }
    }

    private var pageSource: JingyeTextPagedView?
    private var config: TXTViewConfig?
    private var attributed: NSAttributedString?
    private var isCurl = true
    private var pendingPage = 0
    /// A jump request that arrived before the page list existed.
    private var pendingJumpOffset: Int?
    private var pendingJumpToken: Int?
    private var lastBand: CGSize = .zero
    /// Only a band change re-cuts the pages; a theme change repaints them.
    private var reflowSignature = ""
    /// Last page count handed to the container, so an unchanged cut does not
    /// republish inside `updateUIViewController` (an observed write there
    /// re-enters SwiftUI and can spin).
    private var lastPublishedPageCount = -1

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        curlHost.onPageChanged = { [weak self] page in
            guard let self else { return }
            self.confirmLandedJump(at: page)
            self.onPageChanged?(page)
            // 不再用 pendingJumpToken 拦截 offset 上报：一旦某个 jump 令牌
            // 没被清掉，之后所有翻页的进度都不会保存。上报本身只更新位置，
            // 不会清掉待落地 jump。
            if let offset = self.currentDocumentOffset() {
                self.onOffsetChanged?(offset)
            }
        }
        // A turn past the last page of a chapter is the reader asking for the
        // next one. Posted as the same notification the container already
        // answers for side taps and auto-turn, so chapter loading has one path.
        curlHost.onBoundary = { [weak self] delta in
            guard let self else { return }
            let name: Notification.Name = delta > 0 ? .readerNextPage : .readerPreviousPage
            // Posted on the next runloop turn, like the EPUB controller: this
            // runs inside the pager's own data-source callback, and a receiver
            // that starts a chapter load synchronously would be doing it while
            // UIKit is still asking for a neighbour. The generation check drops
            // it when the pager was swapped or torn down in between.
            let generation = self.scrollBoundaryGeneration
            DispatchQueue.main.async { [weak self] in
                guard let self, self.scrollBoundaryGeneration == generation else { return }
                NotificationCenter.default.post(name: name, object: nil)
            }
        }
        // 长按选字：原工程长按屏幕任意位置会选中文字并弹出卡片（颜色/笔记/
        // 翻译/问 AI/阅读）。卷曲页的病由宿主那只长按在 pan 之前取词（它本来就
        // 认得 Core Text 页），这里只把结果发成通知；平移页没有宿主在场，另装
        // 一只（见 `installScrollPager`），与卷曲页同一套 `postSelection`。
        curlHost.onSelectWord = { [weak self] word, offset, text in
            self?.postSelection(word: word, offset: offset, text: text)
        }
        addChild(curlHost)
        curlHost.view.frame = view.bounds
        curlHost.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(curlHost.view)
        curlHost.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let band = view.bounds.size
        guard band.width > 1, band.height > 1, band != lastBand else { return }
        lastBand = band
        onReadingBand?(band)
        relayout(band: band)
    }

    // MARK: - Input

    func apply(
        attributed: NSAttributedString?,
        config: TXTViewConfig,
        page: Int,
        isCurl: Bool,
        highlightRange: NSRange?
    ) {
        self.pageSource?.highlightRange = highlightRange
        let pageChanged = page != pendingPage
        self.attributed = attributed
        self.config = config
        pendingPage = page
        // A style switch already picked the page the reader was on and seated
        // it. The binding that brought the switch in can still name the page
        // from before a TOC jump (a jump does not write it back), and the
        // trailing seat below would move the reader to that stale number —
        // undoing the whole point of the anchor read.
        let switched = self.isCurl != isCurl
        if switched {
            // Read the anchor while `isCurl` still names the pager on screen.
            // After the flip `livePageIndex` would ask the other one — which
            // has been frozen since the last switch.
            let anchor = livePageIndex()
            self.isCurl = isCurl
            installPager(anchor: anchor)
        }
        let signature = reflowSignature(of: config, page: page)
        let textChanged = !textIsCurrent(attributed)
        let sourceChanged = signature != reflowSignature || textChanged
        DiagLog.write(
            "jingye apply sig=(\(signature)) old=(\(reflowSignature)) text=(\(textChanged)) "
                + "src=(\(sourceChanged)) page=(\(page)) band=\(Int(view.bounds.width))x\(Int(view.bounds.height))"
        )
        if sourceChanged {
            reflowSignature = signature
            // A page number does not survive a re-cut: a larger typeface makes
            // fewer, longer pages, so page 40 could land on the chapter's last
            // line or run past its end. The character offset does survive.
            let anchor = textChanged ? nil : currentDocumentOffset()
            // A new chapter is a new string: reusing the cached page source
            // would keep the OLD text cut into pages and only move the index,
            // so the reader saw the previous chapter's paper.
            if textChanged {
                pageSource?.removeFromSuperview()
                pageSource = nil
            }
            relayout(band: view.bounds.size, inputsChanged: true, anchor: anchor)
            return
        }
        // A theme or colour change re-paints only. It used to fall through
        // this guard and do nothing: the pages on screen kept the old paper
        // until the next layout pass rebuilt them.
        pageSource?.applyColors(config)
        // Two chapters can carry byte-identical text (consecutive empty
        // chapters): nothing gets re-cut, so `relayout` never reports a count
        // and the container stays at the zero the chapter turn wrote — which
        // gates every later turn out. Republish the live count.
        if let count = pageSource?.pageCount, count != lastPublishedPageCount {
            lastPublishedPageCount = count
            onPageCount?(count)
        }
        // The reader turned a page: move the pager there. Binding again would
        // re-seat the anchor and kill the curl that is mid-flight — every turn
        // looked like "nothing happened", and at a chapter's last page the
        // turn that should have loaded the next chapter was swallowed.
        guard pageChanged, !switched else { return }
        // 尚有未落地的跳转：旧 page 绑定值晚到会把跳转目标顶掉（重开/换章闪回页 0）。
        guard pendingJumpOffset == nil else { return }
        if isCurl {
            curlHost.seat(page)
        } else {
            seatScrollPager(at: page)
        }
    }

    /// Everything that changes how many pages the text cuts into. A colour or
    /// font-weight change is NOT in here: those repaint, they do not re-flow.
    private func reflowSignature(of config: TXTViewConfig, page: Int) -> String {
        "\(config.fontSize)|\(config.lineSpacing)|\(config.fontName ?? "system")"
            + "|\(config.pageMargin)|\(Int(view.bounds.width))x\(Int(view.bounds.height))"
            // Paragraph spacing, letter spacing and the first-line indent all
            // change where Core Text breaks lines. Left out, changing them
            // re-painted nothing: the signature said "unchanged".
            + "|\(config.paragraphSpacing)|\(config.letterSpacing)|\(config.firstLineIndentCharacters)"
    }

    /// True when the page source already holds exactly this text. Chapter text
    /// arrives as a different string that renders identically (same font, same
    /// size), so the reflow signature alone cannot see a chapter change.
    func holdsText(_ attributed: NSAttributedString?) -> Bool {
        textIsCurrent(attributed)
    }

    private func textIsCurrent(_ attributed: NSAttributedString?) -> Bool {
        guard let source = pageSource else { return attributed == nil }
        guard let attributed else { return false }
        return source.holdsSameText(attributed)
    }

    // MARK: - Layout

    private func relayout(band: CGSize, inputsChanged: Bool = false, anchor: Int? = nil) {
        guard let attributed, let config, band.width > 1, band.height > 1 else { return }
        let source = pageSource ?? JingyeTextPagedView(attributed: attributed, config: config)
        pageSource = source
        // Typeface, size, spacing and margins live INSIDE the page source; the
        // signature only says "something changed", so the new inputs have to be
        // handed over or the pages keep being cut with the old ones.
        if inputsChanged {
            source.apply(text: attributed, config: config)
        }
        if source.superview == nil {
            source.frame = CGRect(origin: .zero, size: band)
            // The page controllers draw the paper themselves; the source is a
            // layout and pagination owner only, so it must not paint over them.
            source.isHidden = true
            view.addSubview(source)
        }
        source.frame = CGRect(origin: .zero, size: band)
        source.relayout(size: band)
        DiagLog.write("jingye relayout band=\(Int(band.width))x\(Int(band.height)) pages=\(source.pageCount) inputs=(\(inputsChanged))")
        // Land on the page that now holds the character the reader was on.
        if let anchor {
            pendingPage = source.pageIndex(forDocumentOffset: anchor)
        }
        // The container gates chapter turns on this count. Publishing it here
        // as well as from `relayout` means a re-cut that skipped (same box,
        // new chapter) cannot leave the reader stuck at "0 pages".
        lastPublishedPageCount = source.pageCount
        onPageCount?(source.pageCount)
        // Resolve a waiting jump BEFORE the one seat below: jumping and then
        // seating again showed page 0 for a frame and then snapped to the
        // target — the bounce a reader saw when a chapter opened on its
        // last page.
        var landedToken: Int?
        if let offset = pendingJumpOffset {
            // The offset always lands the page. Only a request that carries a
            // token reports back — the token is what the container matches on
            // to clear its pending request.
            pendingPage = source.pageIndex(forDocumentOffset: offset)
            landedToken = pendingJumpToken
            pendingJumpOffset = nil
            pendingJumpToken = nil
        }
        if isCurl {
            curlHost.bind(source: source, index: pendingPage)
        } else {
            installPagerIfNeeded()
            seatScrollPager(at: pendingPage)
        }
        if let landedToken { onJumpLanded?(landedToken) }
    }

    // MARK: - Pager swap

    private func installPager(anchor: Int) {
        // The pager being replaced may have queued a boundary report; dropping
        // it here keeps it from arriving as a chapter change in the new mode.
        scrollBoundaryGeneration &+= 1
        scrollBoundaryFired = false
        lastPublishedPageCount = -1
        scrollBoundaryGestureSpent = false
        scrollBoundaryGestureClearToken &+= 1
        // Keep the page the reader is actually on. SwiftUI's binding can still
        // hold the previous index when a style switch arrives, and re-seating
        // from it threw the reader back a page ("it bounces after switching").
        pendingPage = anchor
        if isCurl {
            scrollPager?.view.removeFromSuperview()
            scrollPager?.removeFromParent()
            scrollPager = nil
            scrollTouchProbe = nil
            scrollSeatAt = 0
            cancelPendingBoundary()
            // 旧的平移座位队列作废（同 EPUB）：否则切回卷曲后旧 index 的
            // 座位回调会覆盖 pendingPage/上报屏上不存在的页号。
            pendingScrollSeat = nil
            scrollFlushing = false
            scrollTransitionActive = false
            scrollPress?.isEnabled = false
            if let source = pageSource {
                curlHost.rebind(source: source, index: anchor)
            }
        } else {
            installPagerIfNeeded()
            scrollPress?.isEnabled = true
            seatScrollPager(at: anchor)
        }
    }

    /// Which page holds this document offset, as the pages on screen are cut.
    /// The container asks this instead of converting between two paginators.
    func pageIndex(forDocumentOffset offset: Int) -> Int? {
        pageSource?.pageIndex(forDocumentOffset: offset)
    }

    /// First document offset of the page now on screen, from whichever pager
    /// is actually mounted. Reading the curl host's index while the slide
    /// pager is showing would persist page 0 forever.
    func currentDocumentOffset() -> Int? {
        pageSource?.documentOffset(forPage: livePageIndex())
    }

    /// 还有未落地的跳转（布局阶段会自行消费）。
    var hasPendingJump: Bool { pendingJumpOffset != nil }

    /// Parks a jump for the next layout to consume (see `relayout`).
    func seedJump(offset: Int, token: Int) {
        // A fresh cross-chapter token means the container zeroed its count:
        // forget what was published so the next apply republishes.
        if token != pendingJumpToken { lastPublishedPageCount = -1 }
        pendingJumpOffset = offset
        pendingJumpToken = token
    }

    /// Jump to the page holding `offset`. One entry point for TOC, search,
    /// chapter landing and position restore, so all of them agree with what
    /// is actually drawn. The request is remembered until it lands.
    private func jump(toDocumentOffset offset: Int, token: Int) {
        guard let source = pageSource else {
            // No page list yet: keep the request for the first layout.
            pendingJumpOffset = offset
            pendingJumpToken = token
            return
        }
        let index = source.pageIndex(forDocumentOffset: offset)
        pendingPage = index
        pendingJumpOffset = nil
        pendingJumpToken = nil
        // The seat may be queued behind an in-flight curl (or behind the
        // slide pager's flush, which is latest-wins), so the jump is confirmed
        // when the page really lands — tracked here, not carried by the seat.
        awaitingLandedJump = (token: token, index: index)
        if isCurl {
            curlHost.seat(index)
            // A seat to the page already showing is skipped, and that page is
            // the answer — but only when the host is idle: mid-curl, what it
            // reports as current is the page being curled away from.
            if !curlHost.isBusy { confirmLandedJump(at: livePageIndex()) }
        } else {
            seatScrollPager(at: index)
            if !scrollFlushing { confirmLandedJump(at: livePageIndex()) }
        }
    }

    /// Token of the jump handed to a pager that has not landed yet. Owned
    /// here rather than passed as a seat completion: a queued seat can be
    /// superseded, and a closure riding it would be silently lost, leaving
    /// the container's pending jump uncleared.
    private var awaitingLandedJump: (token: Int, index: Int)?

    private func confirmLandedJump(at index: Int) {
        guard let awaiting = awaitingLandedJump, awaiting.index == index else { return }
        awaitingLandedJump = nil
        onJumpLanded?(awaiting.token)
    }

    /// Starts (or restarts) a jump request. Called from `update`, which is the
    /// only place SwiftUI can hand one over.
    func requestJump(offset: Int?, token: Int) {
        guard let offset else { return }
        // TTS republishes the same sentence offset every tick. Landing again
        // on the page already shown would fight the reader's own turns, so a
        // request for the current page is acknowledged and dropped.
        if let source = pageSource,
           source.pageIndex(forDocumentOffset: offset) == livePageIndex() {
            pendingJumpOffset = nil
            pendingJumpToken = nil
            onJumpLanded?(token)
            return
        }
        jump(toDocumentOffset: offset, token: token)
    }

    /// 平移页的长按。卷曲页的词由 `curlHost`（`JingyePagedHost`）自己那只长按
    /// 在 pan 之前取，经 `onSelectWord` 回来；平移页没有宿主在场，这只补上同一条
    /// 取词路径。
    private var scrollPress: UILongPressGestureRecognizer?

    @objc private func handleScrollPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, !isCurl, !scrollTransitionActive else { return }
        guard let page = scrollPager?.viewControllers?.first as? JingyeTextPageController,
              let canvas = page.canvas else { return }
        let point = gesture.location(in: canvas)
        guard let word = canvas.wordRange(at: point) else { return }
        canvas.highlight(word)
        postSelection(
            word: word,
            offset: page.pageCharacterOffset ?? 0,
            text: page.pageTextForSelection ?? ""
        )
    }

    private func postSelection(word: NSRange, offset: Int, text: String) {
        let nsText = text as NSString
        guard nsText.length > 0 else { return }
        let clamped = NSRange(
            location: min(word.location, max(nsText.length - 1, 0)),
            length: min(word.length, max(nsText.length - word.location, 0))
        )
        TXTBridgeShared.postSelectionNotification(
            .readerSelectionPopoverRequested,
            selectedText: nsText.substring(with: clamped),
            sourceRange: NSRange(location: offset + clamped.location, length: clamped.length)
        )
    }

    /// The page on screen right now, from whichever pager is mounted.
    private func livePageIndex() -> Int {
        if isCurl { return curlHost.currentIndex }
        if let visible = scrollPager?.viewControllers?.first as? JingyeTextPageController {
            return visible.pageIndex
        }
        return pendingPage
    }

    private func installPagerIfNeeded() {
        guard scrollPager == nil else { return }
        let pager = UIPageViewController(
            transitionStyle: .scroll,
            navigationOrientation: .horizontal,
            options: nil
        )
        pager.dataSource = self
        pager.delegate = self
        pager.isDoubleSided = false
        addChild(pager)
        pager.view.frame = view.bounds
        pager.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pager.view)
        pager.didMove(toParent: self)
        scrollPager = pager
        let probe = ReaderTouchProbeRecognizer.passive()
        pager.view.addGestureRecognizer(probe)
        scrollTouchProbe = probe
        scrollSeatAt = CFAbsoluteTimeGetCurrent()
        // A slide pager answers drags only: without this a side tap does
        // nothing, while the curl pager answers it through the system.
        if scrollTap == nil {
            let tap = ReaderPagingTapGestureRecognizer(
                target: self, action: #selector(handleScrollTap(_:))
            )
            tap.delegate = scrollGestureDelegate
            tap.cancelsTouchesInView = false
            view.addGestureRecognizer(tap)
            scrollTap = tap
        }
        if scrollPress == nil {
            let press = UILongPressGestureRecognizer(
                target: self, action: #selector(handleScrollPress(_:))
            )
            press.minimumPressDuration = 0.5
            press.cancelsTouchesInView = false
            press.isEnabled = !isCurl
            view.addGestureRecognizer(press)
            scrollPress = press
            scrollTap?.require(toFail: press)
        }
    }

    /// The slide pager's drag recogniser. It lives on the pager's internal
    /// scroll view, not on `pager.view` itself — looking at the root found
    /// nothing and the guard never fired.
    private var scrollPanRecognizer: UIPanGestureRecognizer? {
        func find(_ view: UIView) -> UIPanGestureRecognizer? {
            if let scroll = view as? UIScrollView { return scroll.panGestureRecognizer }
            for sub in view.subviews {
                if let found = find(sub) { return found }
            }
            return nil
        }
        guard let pager = scrollPager else { return nil }
        return find(pager.view)
    }

    @objc private func handleScrollTap(_ gesture: ReaderPagingTapGestureRecognizer) {
        // A drag the pager is still animating owns the page: a tap landing on
        // top of it would swap the controller mid-transition and then let
        // `didFinishAnimating` report a different page straight after.
        guard gesture.state == .ended, !isCurl, !scrollTransitionActive else { return }
        if let pan = scrollPanRecognizer, pan.state == .changed {
            return
        }
        let point = gesture.location(in: view)
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        // 平移分页保留原项目的左右三分区单击翻页：到章边由 turnScrollPage
        // 上报边界通知换章；中间三分之一开关底栏。
        guard let region = slideTapRegion(at: point, in: bounds) else { return }
        switch region {
        case .previous:
            turnScrollPage(by: -1)
        case .next:
            turnScrollPage(by: 1)
        case .toggleChrome:
            postReaderTapRegion(at: point, in: bounds)
        }
    }

    /// One page from a tap on the slide layout. At a chapter's edge there is
    /// no page left to build, so the boundary goes up the same way the curl
    /// host reports it.
    private func turnScrollPage(by delta: Int) {
        guard let source = pageSource, source.pageCount > 0 else { return }
        let current = livePageIndex()
        let target = current + delta
        guard target >= 0, target < source.pageCount else {
            reportScrollBoundary(delta)
            return
        }
        // `seatScrollPager` reports the page it actually seats. Reporting the
        // requested one here claimed a page was on screen while the seat was
        // still queued for the next runloop — and the next tap could replace
        // it, leaving the saved offset pointing at a page never shown.
        seatScrollPager(at: target)
    }

    private func seatScrollPager(at page: Int) {
        guard !isCurl, scrollPager != nil else { return }
        guard let source = pageSource, source.pageCount > 0 else { return }
        let clamped = min(max(page, 0), source.pageCount - 1)
        // Same assertion as the curl pager: a second swap before UIKit has
        // finished flushing the first one trips `_flushViewController`. One
        // swap per runloop turn, latest request wins. Check before building
        // the page: makePage starts a real WKWebView load that a queued seat
        // would throw away (or lose the tap when it returns nil).
        guard !scrollFlushing else {
            pendingScrollSeat = clamped
            return
        }
        guard let target = source.makePage(at: clamped) else { return }
        scrollFlushing = true
        // A programmatic swap ends any drag it interrupted. Leaving the flag
        // up would swallow every side tap until a drag happened to end a
        // transition that no longer exists.
        scrollTransitionActive = false
        // The seat IS the new page. Leaving `pendingPage` on the old number
        // let the next `apply` — a theme change, a progress write, any
        // SwiftUI refresh still carrying the pre-seat binding — compare
        // against a stale value and seat the reader back.
        pendingPage = clamped
        cancelPendingBoundary()
        scrollSeatAt = CFAbsoluteTimeGetCurrent()
        scrollPager?.setViewControllers([target], direction: .forward, animated: false)
        // setViewControllers(animated: false) can still call willTransitionTo
        // synchronously, and didFinishAnimating never arrives for a programmatic
        // swap — left true, the flag kept every side tap off and made every
        // idle neighbour query count as a turn.
        scrollTransitionActive = false
        confirmLandedJump(at: clamped)
        // A programmatic seat (side tap, TOC jump, chapter landing) is not a
        // drag: `didFinishAnimating` never fires for it, so the reading
        // record has to be written back here or the saved position stays on
        // the page the reader was on before the tap. Same two reports the
        // curl host makes when it seats.
        onPageChanged?(clamped)
        if let offset = currentDocumentOffset() {
            onOffsetChanged?(offset)
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollFlushing = false
            self.scrollTransitionActive = false
            if let queued = self.pendingScrollSeat {
                self.pendingScrollSeat = nil
                self.seatScrollPager(at: queued)
            }
        }
    }

    /// Whether the reader is turning the page right now: a drag transition is
    /// under way, or the pager's own pan is live under a finger. A neighbour
    /// query that answers false is UIKit settling a seat, not a chapter turn.
    private var scrollIsTurning: Bool {
        if scrollTransitionActive { return true }
        return scrollPagerGestureActive
    }

    /// True if any recognizer in this subtree is mid-gesture — the pager keeps
    /// some of them on private subviews, and checking only the pan we know
    /// about missed the drag (and the boundary query that comes with it).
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

    /// Live gesture inside the slide pager only (the outer view also carries
    /// the curl host's recognisers).
    private var scrollPagerGestureActive: Bool {
        guard let pager = scrollPager else { return false }
        if Self.hasActiveGesture(in: pager.view) { return true }
        guard let probe = scrollTouchProbe, probe.isTouching else { return false }
        // 落座/结算之前就按下的触摸不能当新一轮章界手势：单击翻到章首/章末页
        // 或换章落页带出的邻居查询都源自这根旧手指，不算读者又要换章。
        return probe.lastTouchBeganAt > scrollSeatAt
    }

    /// 有手指在平移 pager 上或分页手势活着（不含落座时刻判定，给闩锁用）。
    private var scrollTouchInFlight: Bool {
        guard let pager = scrollPager else { return false }
        return Self.hasActiveGesture(in: pager.view) || (scrollTouchProbe?.isTouching ?? false)
    }

    /// A boundary counts only under a live reader gesture on the pager.
    private var scrollAllowsBoundary: Bool {
        if scrollBoundaryGestureSpent {
            // 闩锁只看手指/手势是否还在进行，不能用被落座时刻压低的判据来
            // 解闩锁（手指还压着时闩锁脱落会让同一手势再报一次边界）。
            if scrollTouchInFlight { return false }
            scrollBoundaryGestureSpent = false
        }
        // 只认当前读者手势：落页后 UIKit 的空闲邻居查询不是要换章。
        return scrollIsTurning
    }

    /// 同一次手势已换章标记。
    private var scrollBoundaryGestureSpent = false
    /// Bumped whenever the gesture-end poll is superseded (teardown/pager swap).
    private var scrollBoundaryGestureClearToken = 0

    /// Clears the per-gesture latch once the finger lifts. The pager only asks
    /// for neighbours while a drag is live, so a latch that waited for the
    /// next boundary query stayed set after the chapter turn and swallowed
    /// later boundary swipes until an idle query happened.
    private func startBoundaryGestureEndPoll() {
        scrollBoundaryGestureClearToken &+= 1
        pollBoundaryGestureEnd(token: scrollBoundaryGestureClearToken)
    }

    /// Poll ticks before giving up on the lift-off (150 × 20 ms ≈ 3 s).
    private static let boundaryGesturePollLimit = 150

    private func pollBoundaryGestureEnd(token: Int, ticks: Int = 0) {
        // 20 ms for the first 3 s, then 100 ms; the latch is never dropped
        // while a recogniser is still mid-gesture.
        let delay: TimeInterval = ticks < Self.boundaryGesturePollLimit ? 0.02 : 0.1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.scrollBoundaryGestureClearToken == token,
                  self.scrollBoundaryGestureSpent else { return }
            if self.scrollTouchInFlight {
                self.pollBoundaryGestureEnd(token: token, ticks: ticks + 1)
            } else {
                self.scrollBoundaryGestureSpent = false
            }
        }
    }

    /// True while the slide pager may still be flushing a controller swap.
    private var scrollFlushing = false
    /// The seat waiting for the next turn, if any.
    private var pendingScrollSeat: Int?

    func tearDown() {
        curlHost.tearDown()
        curlHost.view.removeFromSuperview()
        curlHost.removeFromParent()
        pageSource?.removeFromSuperview()
        pageSource = nil
        scrollPager?.dataSource = nil
        scrollPager?.delegate = nil
        if let probe = scrollTouchProbe { scrollPager?.view.removeGestureRecognizer(probe) }
        scrollTouchProbe = nil
        scrollSeatAt = 0
        pendingBoundaryDelta = 0
        pendingBoundaryIndex = -1
        pendingBoundaryToken &+= 1
        scrollPager?.view.removeFromSuperview()
        scrollPager?.removeFromParent()
        scrollPager = nil
        if let press = scrollPress { view.removeGestureRecognizer(press) }
        scrollPress = nil
        if let tap = scrollTap { view.removeGestureRecognizer(tap) }
        scrollTap = nil
        pendingScrollSeat = nil
        awaitingLandedJump = nil
        scrollFlushing = false
        scrollTransitionActive = false
        scrollBoundaryGeneration &+= 1
        scrollBoundaryFired = false
        lastPublishedPageCount = -1
        scrollBoundaryGestureSpent = false
        scrollBoundaryGestureClearToken &+= 1
    }

    /// One report per turn: `UIPageViewController` asks for the neighbour
    /// repeatedly while a finger sits at the edge.
    private var scrollBoundaryFired = false
    /// Bumped when the pager is swapped or torn down, so a queued boundary
    /// report from the pager that is going away never fires.
    private var scrollBoundaryGeneration = 0

    private func reportScrollBoundary(_ direction: Int) {
        cancelPendingBoundary()
        DiagLog.write("DIAG brReport dir=\(direction) inFlight=\(scrollTouchInFlight) allows=\(scrollPagerGestureActive) trans=\(scrollTransitionActive) spent=\(scrollBoundaryGestureSpent) fired=\(scrollBoundaryFired) live=\(livePageIndex()) pages=\(pageSource?.pageCount ?? -1)")
        guard !scrollBoundaryFired else { return }
        scrollBoundaryFired = true
        scrollBoundaryGestureSpent = scrollTouchInFlight
        if scrollBoundaryGestureSpent { startBoundaryGestureEndPoll() }
        let generation = scrollBoundaryGeneration
        // Posted on the next turn, like the EPUB controller: a listener that
        // swaps the pager's content synchronously would be doing it inside a
        // `UIPageViewController` data source callback.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.scrollBoundaryGeneration == generation else { return }
            NotificationCenter.default.post(
                name: direction > 0 ? .readerNextPage : .readerPreviousPage,
                object: nil
            )
            // Released only after the post returns. A listener that swaps the
            // chapter does it synchronously inside this call, and the old
            // pager can still ask for its neighbour while that happens — with
            // the flag already down it would post a second chapter change.
            self.scrollBoundaryFired = false
        }
    }
}

extension JingyePagedReaderController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let source = pageSource, let index = index(of: viewController) else { return nil }
        guard index > 0 else {
            // Only a drag is a chapter change: UIKit asks for the neighbour
            // while it settles a seat too, and answering that as a boundary
            // made a chapter landing flip to the previous chapter and back.
            DiagLog.write("DIAG brQ before idx=\(index) allows=\(scrollAllowsBoundary) active=\(scrollPagerGestureActive) trans=\(scrollTransitionActive) pages=\(source.pageCount)")
            if scrollAllowsBoundary { noteScrollBoundaryQuery(-1, index: index) }
            return nil
        }
        return source.makePage(at: index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        // A reader dragging past the last page is asking for the next
        // chapter; a controller whose page cannot be resolved is not.
        guard let source = pageSource, let index = index(of: viewController) else { return nil }
        guard index + 1 < source.pageCount else {
            DiagLog.write("DIAG brQ after idx=\(index) allows=\(scrollAllowsBoundary) active=\(scrollPagerGestureActive) trans=\(scrollTransitionActive) pages=\(source.pageCount)")
            if scrollAllowsBoundary { noteScrollBoundaryQuery(1, index: index) }
            return nil
        }
        return source.makePage(at: index + 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        scrollTransitionActive = true
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        scrollTransitionActive = false
        guard completed,
              let visible = pageViewController.viewControllers?.first,
              let index = index(of: visible) else { return }
        pendingPage = index
        confirmLandedJump(at: index)
        onPageChanged?(index)
        // The curl path reports the offset from `curlHost`; the slide path
        // must report it too, or persistence and the navigator cursor never
        // move for a reader who turned pages with a swipe.
        if let offset = currentDocumentOffset() {
            onOffsetChanged?(offset)
        }
    }

    private func index(of controller: UIViewController) -> Int? {
        (controller as? JingyeTextPageController)?.pageIndex
    }
}

#endif
