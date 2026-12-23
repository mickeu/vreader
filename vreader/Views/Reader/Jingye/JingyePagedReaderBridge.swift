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
    /// 这一段属性串属于哪一章（`chapterAttrChapter`）。页源被邻章接管后，
    /// 这一帧可能还带着旧章文本：按章号拦下，不拿旧文本把新章重切掉。
    var chapterIndex: Int = -1
    /// 已排好版的邻章页表（章号 → 页表）。只临近章界才有，换章前就备好。
    var neighbourSources: [Int: JingyeTextPagedView] = [:]
    /// 各章正文在整本书里的 UTF-16 起点（下标 = 章号）。高亮是整书坐标，
    /// 页源切页是章内坐标，靠它换算。
    var chapterStarts: [Int] = []
    /// 系统那一笔翻进了邻章的真实页：目标章、落点页号、页首章内偏移。
    var onChapterLanded: ((_ chapterIndex: Int, _ pageIndex: Int, _ localOffset: Int) -> Void)?
    /// 跨章落地的结算（viewModel 是否真的换到了目标章）。同一次落地只结算
    /// 一次：确认了旧页表才撒手，失败则屏上退回旧章、新章页表收回邻章缓存。
    var chapterLandingSettlement: TXTChapterLandingSettlement? = nil

    func makeUIViewController(context: Context) -> JingyePagedReaderController {
        let controller = JingyePagedReaderController()
        controller.onPageChanged = onPageChanged
        controller.onReadingBand = onReadingBand
        controller.onPageCount = onPageCount
        controller.onOffsetChanged = onOffsetChanged
        controller.onJumpLanded = onJumpLanded
        controller.onChapterLanded = onChapterLanded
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
            highlightRange: highlightRange,
            chapterIndex: chapterIndex
        )
        controller.setNeighbourSources(neighbourSources)
        controller.setChapterStarts(chapterStarts)
        controller.applyLandingSettlement(chapterLandingSettlement)
        return controller
    }

    func updateUIViewController(_ controller: JingyePagedReaderController, context: Context) {
        controller.onPageChanged = onPageChanged
        controller.onReadingBand = onReadingBand
        controller.onPageCount = onPageCount
        controller.onOffsetChanged = onOffsetChanged
        controller.onJumpLanded = onJumpLanded
        controller.onChapterLanded = onChapterLanded
        if let offset = jumpOffset {
            controller.seedJump(offset: offset, token: jumpToken)
        }
        controller.apply(
            attributed: fullAttributedText,
            config: config,
            page: currentPage,
            isCurl: isCurl,
            highlightRange: highlightRange,
            chapterIndex: chapterIndex
        )
        controller.setNeighbourSources(neighbourSources)
        controller.setChapterStarts(chapterStarts)
        controller.applyLandingSettlement(chapterLandingSettlement)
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
final class JingyePagedReaderController: UIViewController, JingyeNeighbourChapterProviding {

    var onPageChanged: ((Int) -> Void)?
    var onReadingBand: ((CGSize) -> Void)?
    var onPageCount: ((Int) -> Void)?
    var onOffsetChanged: ((Int) -> Void)?
    var onJumpLanded: ((Int) -> Void)?
    var onChapterLanded: ((_ chapterIndex: Int, _ pageIndex: Int, _ localOffset: Int) -> Void)?
    /// 已结算的落地令牌：同一次结算只认一次。
    private var handledLandingSettlementToken = -1

    private let curlHost = JingyePagedHost()
    private var scrollPager: UIPageViewController?
    private var scrollTap: ReaderPagingTapGestureRecognizer?
    /// A slide-pager transition is running; a tap must not swap its controllers.
    private var scrollTransitionActive = false
    private lazy var scrollGestureDelegate = SimultaneousGestureDelegate()

    private var pageSource: JingyeTextPagedView?
    /// 已经排好版、等着章界那一笔手势来取页的邻章页表（章号 → 页表）。
    private var neighbours: [Int: JingyeTextPagedView] = [:]
    /// 当前页源是哪一章（`apply(chapterIndex:)` 报上来的章号）。
    private var currentChapterIndex = -1
    /// 各章正文的整书 UTF-16 起点；高亮换算用。
    private var chapterStarts: [Int] = []
    /// 最近一次 `apply` 送来的整书坐标高亮。邻章页表预排时先别的高亮都不认，
    /// 接管那一拍要把它补上，否则已经在屏上的高亮在换章那一页上不亮。
    private var currentHighlightRange: NSRange?
    /// 章节落地后等 viewModel 确认的那次换章：目标章、落点页、被换下的旧页表
    /// 与它的页号。viewModel 加载失败时靠它把屏上内容退回旧章——否则画面在
    /// 新章、状态在旧章，位置与翻页从此全错。
    private var pendingChapterCommit: (
        chapter: Int, page: Int, previous: JingyeTextPagedView?, previousPage: Int
    )?
    /// 页源已被邻章接管（系统那一笔翻进了邻章），正在等容器把新章文本交来。
    private var adoptedNeighbourChapter: Int?
    /// 被换下的那一章的章号：它迟到的文本更新要拦下。
    private var adoptedFromChapter: Int?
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
        // 卷曲那一笔翻进了邻章：宿主已经切好页表与页号，这里接管页表并报换章。
        curlHost.onNeighbourChapterLanded = { [weak self] owner, index in
            guard let self, let source = owner as? JingyeTextPagedView else { return }
            self.completeNeighbourLanding(source: source, pageIndex: index)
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
        relayoutNeighbours(band: band)
    }

    // MARK: - Input

    func apply(
        attributed: NSAttributedString?,
        config: TXTViewConfig,
        page: Int,
        isCurl: Bool,
        highlightRange: NSRange?,
        chapterIndex: Int
    ) {
        currentHighlightRange = highlightRange
        self.pageSource?.highlightRange = highlightRange
        for source in neighbours.values { source.highlightRange = highlightRange }
        // 页源已经被邻章接管：这一帧 SwiftUI 还带着旧章文本（章号还是换章前
        // 那一章），拿它比对会判定「文本变了」并把新章重切掉。等新章文本到了
        // 再继续。
        //
        // 守卫只跳过「拿旧文本重切页源」这件事，不能整帧返回：邻章预排、
        // 高亮、待落地跳转（TOC/搜索恰好在换章那一刻）都得照常同步，否则
        // 新章文本迟迟不到时它们会一起被饿死。
        if adoptedNeighbourChapter != nil {
            // 章属性串还没建成（章号 -1）：这一帧没有可用的新章文本，放过去
            // 只会把刚接管的邻章页源写成章号 -1、从此再也取不到邻章。
            if chapterIndex < 0 { return }
            if chapterIndex == adoptedFromChapter {
                // 判断依据是文本本身，不是章号：只有这一帧确实是被换下那章的
                // 文本（或与当前页源相同的文本）才停手。
                let staleChapter = pageSource?.chapterIndex == chapterIndex
                if staleChapter || (attributed != nil && !textIsCurrent(attributed)) {
                    return
                }
            }
        }
        adoptedNeighbourChapter = nil
        adoptedFromChapter = nil
        if chapterIndex != currentChapterIndex {
            currentChapterIndex = chapterIndex
            dropNeighbours()
        }
        self.attributed = attributed
        self.config = config
        // The page the container names only counts while the text on screen is
        // the text it is naming. A chapter turn publishes the new chapter's text
        // one update BEFORE the container's page readout catches up, and that
        // update carries the previous chapter's page number. Taking it moved the
        // freshly landed chapter straight back to page 0 (or its last page) —
        // the reader felt a hard tug and a snap back on every chapter turn.
        let textChanged = !textIsCurrent(attributed)
        let pageChanged = !textChanged && page != pendingPage
        if !textChanged { pendingPage = page }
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
                pageSource?.neighbourProvider = nil
                // 页控制器持有着它们的页表（`owner`）：不清掉就是把旧页表
                // 连同页缓存一起留在内存里。
                pageSource?.releasePageControllers()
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
        for source in neighbours.values { source.applyColors(config) }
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
        source.chapterIndex = currentChapterIndex
        // 高亮是整书坐标、页区间是章内坐标：章起点与章长随页源一起带上。
        source.chapterGlobalStartUTF16 = chapterStart(of: currentChapterIndex) ?? source.chapterGlobalStartUTF16
        source.chapterLengthUTF16 = attributed.length
        source.neighbourProvider = self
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

    /// 一章正文在整本书里的 UTF-16 起点。章索引还没建好（-1）时返回 nil，
    /// 调用方保留原值——那一帧本来也没有整书坐标的高亮可用。
    private func chapterStart(of chapter: Int) -> Int? {
        guard chapter >= 0, chapterStarts.indices.contains(chapter) else { return nil }
        return chapterStarts[chapter]
    }

    // MARK: - 邻章页表

    /// 容器备好/换下的邻章页表（章号 → 页表）。当前章的那张就是页源本身，
    /// 不成邻章；只收章号与页表自己贴的章号对得上的。
    func setNeighbourSources(_ sources: [Int: JingyeTextPagedView]) {
        let filtered = sources.filter {
            $0.key != currentChapterIndex && $0.value.chapterIndex == $0.key
        }
        let unchanged = filtered.count == neighbours.count
            && filtered.allSatisfy { neighbours[$0.key] === $0.value }
        guard !unchanged else { return }
        for (chapter, old) in neighbours where filtered[chapter] !== old {
            detachNeighbour(old)
        }
        neighbours = filtered
        for source in filtered.values {
            source.neighbourProvider = self
            if source.superview !== view {
                source.isHidden = true
                view.insertSubview(source, at: 0)
            }
            source.frame = CGRect(origin: .zero, size: view.bounds.size)
            source.relayout(size: view.bounds.size)
            source.highlightRange = currentHighlightRange
        }
        DiagLog.write("jingye neighbours=\(neighbours.keys.sorted())")
    }

    private func detachNeighbour(_ source: JingyeTextPagedView) {
        source.neighbourProvider = nil
        source.releasePageControllers()
        source.removeFromSuperview()
    }

    private func dropNeighbours() {
        guard !neighbours.isEmpty else { return }
        for source in neighbours.values { detachNeighbour(source) }
        neighbours.removeAll()
    }

    private func relayoutNeighbours(band: CGSize) {
        for source in neighbours.values {
            source.frame = CGRect(origin: .zero, size: band)
            source.relayout(size: band)
        }
    }

    /// 页表被换下：清掉它的页控制器与出处。用于被接管后换下的旧章页表
    /// 和被作废的邻章页表。
    ///
    /// 页控制器的拆卸必须**延后一拍**：换章发生在 `didFinishAnimating` 里，
    /// 那一刻 UIKit 可能还拿被换下那一章的最后一张页做完卷曲/平移收尾，甚至
    /// 拿它去问反方向的邻居（按 owner 身份认页）。当场 removeFromParent /
    /// 清 owner 会让收尾那一帧变白，也让反向滑认不出这一页。先只解绑邻章
    /// 出身（从此不再被抓去当邻页），页控制器下一拍再拆。
    private func discardSource(_ source: JingyeTextPagedView) {
        source.neighbourProvider = nil
        source.removeFromSuperview()
        // 下一拍是主队列、主 actor 的回合：显式标 @MainActor 让闭包在 MainActor
        // 上隔离执行，才能合法捕获同 actor 的 UIView 子类。
        DispatchQueue.main.async { @MainActor [weak self, weak source] in
            guard let self, let source, source !== self.pageSource else { return }
            source.releasePageControllers()
        }
    }

    /// 系统那一笔翻进了邻章的真实页：把那张页表接管为当前页源。
    /// 先切页表与章号再报位置——页号与偏移都属于新章。
    private func completeNeighbourLanding(source: JingyeTextPagedView, pageIndex: Int) {
        let chapter = source.chapterIndex
        guard chapter >= 0, source !== pageSource else { return }
        let previous = currentChapterIndex
        let previousSource = pageSource
        let previousPage = pendingPage
        pageSource = source
        source.highlightRange = currentHighlightRange
        currentChapterIndex = chapter
        adoptedNeighbourChapter = chapter
        adoptedFromChapter = previous
        neighbours.removeValue(forKey: chapter)
        dropNeighbours()
        pendingPage = pageIndex
        pendingJumpOffset = nil
        pendingJumpToken = nil
        awaitingLandedJump = nil
        lastPublishedPageCount = source.pageCount
        let offset = source.documentOffset(forPage: pageIndex) ?? 0
        DiagLog.write("jingye chapter land chapter=\(chapter) page=\(pageIndex) pages=\(source.pageCount)")
        pendingChapterCommit = (
            chapter: chapter, page: pageIndex, previous: previousSource, previousPage: previousPage
        )
        onChapterLanded?(chapter, pageIndex, offset)
        onPageCount?(source.pageCount)
    }

    /// 容器送回一次跨章落地的结算（令牌去重）：成功则确认、失败则回滚。
    func applyLandingSettlement(_ settlement: TXTChapterLandingSettlement?) {
        guard let settlement, settlement.token != handledLandingSettlementToken else { return }
        handledLandingSettlementToken = settlement.token
        // 结算是在 updateUIViewController 里送来的（SwiftUI 视图更新栈）：回滚
        // 要换页源重报容器状态，必须挪到下一拍，别在视图更新中写状态。
        DispatchQueue.main.async { @MainActor [weak self] in
            guard let self else { return }
            if settlement.succeeded {
                self.confirmChapterLanding(chapter: settlement.chapter)
            } else {
                self.rollbackChapterLanding(chapter: settlement.chapter)
            }
        }
    }

    /// 容器确认 viewModel 已跟上目标章：旧页表这时才彻底撒手。
    func confirmChapterLanding(chapter: Int) {
        guard pendingChapterCommit?.chapter == chapter else { return }
        if let previous = pendingChapterCommit?.previous, previous !== pageSource {
            discardSource(previous)
        }
        pendingChapterCommit = nil
    }

    /// 容器没能装上目标章（章节加载失败）：屏上退回被换下的旧章页表。
    /// 卷曲必须走 `rebind` 那一笔 `setViewControllers`——屏幕上那张还是新章
    /// 的页，不换它就会「画面在新章、状态在旧章」；平移直接换控制器。
    func rollbackChapterLanding(chapter: Int) {
        guard let pending = pendingChapterCommit, pending.chapter == chapter else { return }
        pendingChapterCommit = nil
        let abandoned = pageSource
        let previous = pending.previous
        // 状态先退回旧章：哪怕没有旧页表可退（理论不可达），也别让 adopted
        // 守卫把旧章以后的帧永久拦掉。
        adoptedNeighbourChapter = nil
        adoptedFromChapter = nil
        let page: Int
        if let previous {
            page = min(max(pending.previousPage, 0), max(previous.pageCount - 1, 0))
        } else {
            page = pending.previousPage
        }
        pendingPage = page
        guard let previous, abandoned !== previous else {
            if let abandoned {
                lastPublishedPageCount = abandoned.pageCount
                onPageChanged?(page)
                onPageCount?(abandoned.pageCount)
            }
            return
        }
        pageSource = previous
        previousSourceSetup(previous)
        currentChapterIndex = previous.chapterIndex
        lastPublishedPageCount = previous.pageCount
        if isCurl {
            curlHost.rebind(source: previous, index: page)
            onPageChanged?(page)
            if let offset = previous.documentOffset(forPage: page) {
                onOffsetChanged?(offset)
            }
        } else {
            // 平移走正规座位入口：它自带 scrollFlushing 门控（一次 runloop 一次
            // setViewControllers），并把落页与偏移回报出去。
            pendingScrollSeat = nil
            seatScrollPager(at: page)
        }
        // 新章页表不塞回邻章表（归容器的 neighbourSources 管，下次 refresh 会
        // 按旧章重备）。卷曲那一笔 rebind 还在飞，等宿主空闲了再拆它。
        if let abandoned, abandoned !== previous {
            abandoned.neighbourProvider = nil
            if isCurl {
                curlHost.whenIdle { [weak self, weak abandoned] in
                    guard let self, let abandoned, abandoned !== self.pageSource else { return }
                    self.discardSource(abandoned)
                }
            } else {
                discardSource(abandoned)
            }
        }
        onPageCount?(previous.pageCount)
        DiagLog.write("jingye chapter land rollback chapter=\(chapter) page=\(page)")
    }

    /// 回滚后把旧页表按当前页源重新接上（邻章出处、章起点、章长、高亮）。
    private func previousSourceSetup(_ source: JingyeTextPagedView) {
        source.neighbourProvider = self
        source.chapterGlobalStartUTF16 = chapterStart(of: source.chapterIndex) ?? source.chapterGlobalStartUTF16
        source.chapterLengthUTF16 = source.attributed.length
        source.highlightRange = currentHighlightRange
        if source.superview !== view {
            source.isHidden = true
            view.insertSubview(source, at: 0)
        }
        source.frame = CGRect(origin: .zero, size: view.bounds.size)
        source.relayout(size: view.bounds.size)
    }

    /// 各章整书 UTF-16 起点。变了就把当前页源与所有邻章页表的章起点、
    /// 章长一起刷新（高亮换算依赖它）。
    func setChapterStarts(_ starts: [Int]) {
        guard starts != chapterStarts else { return }
        chapterStarts = starts
        if let source = pageSource {
            source.chapterGlobalStartUTF16 = chapterStart(of: currentChapterIndex) ?? source.chapterGlobalStartUTF16
            source.chapterLengthUTF16 = source.attributed.length
        }
        for (chapter, source) in neighbours {
            source.chapterGlobalStartUTF16 = chapterStart(of: chapter) ?? source.chapterGlobalStartUTF16
            source.chapterLengthUTF16 = source.attributed.length
        }
    }

    /// JingyeNeighbourChapterProviding：章界那一笔来要的邻章页表。
    func neighbourChapter(step: Int) -> (chapterIndex: Int, source: JingyeTextPagedView)? {
        guard step != 0, currentChapterIndex >= 0 else { return nil }
        let target = currentChapterIndex + step
        guard let source = neighbours[target], source.pageCount > 0 else { return nil }
        return (target, source)
    }

    // MARK: - Pager swap

    private func installPager(anchor: Int) {
        // The pager being replaced may have queued a boundary report; dropping
        // it here keeps it from arriving as a chapter change in the new mode.
        scrollBoundaryGeneration &+= 1
        scrollBoundaryFired = false
        lastPublishedPageCount = -1
        // Keep the page the reader is actually on. SwiftUI's binding can still
        // hold the previous index when a style switch arrives, and re-seating
        // from it threw the reader back a page ("it bounces after switching").
        pendingPage = anchor
        if isCurl {
            scrollPager?.view.removeFromSuperview()
            scrollPager?.removeFromParent()
            scrollPager = nil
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
        DiagLog.write("jingye slide tap at=\(Int(gesture.location(in: view).x)) band=\(Int(view.bounds.width)) "
            + "page=\(livePageIndex()) pages=\(pageSource?.pageCount ?? -1)")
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

    /// True while the slide pager may still be flushing a controller swap.
    private var scrollFlushing = false
    /// The seat waiting for the next turn, if any.
    private var pendingScrollSeat: Int?

    func tearDown() {
        curlHost.tearDown()
        curlHost.view.removeFromSuperview()
        curlHost.removeFromParent()
        dropNeighbours()
        pageSource?.neighbourProvider = nil
        pageSource?.releasePageControllers()
        pageSource?.removeFromSuperview()
        pageSource = nil
        scrollPager?.dataSource = nil
        scrollPager?.delegate = nil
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
        adoptedNeighbourChapter = nil
        adoptedFromChapter = nil
        pendingChapterCommit = nil
        chapterStarts = []
        currentHighlightRange = nil
        currentChapterIndex = -1
        onChapterLanded = nil
        lastPublishedPageCount = -1
    }

    /// One report per gesture: the pan that ended already decided the turn.
    private var scrollBoundaryFired = false
    /// Bumped when the pager is swapped or torn down, so a queued boundary
    /// report from the pager that is going away never fires.
    private var scrollBoundaryGeneration = 0

    private func reportScrollBoundary(_ direction: Int) {
        guard !scrollBoundaryFired else { return }
        scrollBoundaryFired = true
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
        // 邻章页：它的来去由它自己的页表答（两张表的页号会撞，按页表身份认）。
        if let page = viewController as? JingyeTextPageController,
           let owner = page.owner, owner !== pageSource {
            return owner.makePage(at: page.pageIndex - 1)
        }
        guard let source = pageSource, let index = index(of: viewController) else { return nil }
        // 章界：直接给目标章的真实页，系统那一笔手势自己滑过去。
        if index <= 0 { return source.makeNeighbourPage(step: -1) }
        return source.makePage(at: index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        if let page = viewController as? JingyeTextPageController,
           let owner = page.owner, owner !== pageSource {
            return owner.makePage(at: page.pageIndex + 1)
        }
        guard let source = pageSource, let index = index(of: viewController) else { return nil }
        if index + 1 >= source.pageCount { return source.makeNeighbourPage(step: 1) }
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
        guard completed, let visible = pageViewController.viewControllers?.first else { return }
        // 系统这一笔滑进了邻章的真实页：接管页表、报换章（唯一的落地时机）。
        if let page = visible as? JingyeTextPageController,
           let owner = page.owner, owner !== pageSource {
            completeNeighbourLanding(source: owner, pageIndex: page.pageIndex)
            return
        }
        guard let index = index(of: visible) else { return }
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
