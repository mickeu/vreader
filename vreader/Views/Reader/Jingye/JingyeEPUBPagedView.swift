// Purpose: put an EPUB through the reference reader's pager — one real page
// per view, the platform's own curl, and the same turn machine the text reader
// uses.
//
// This is the SwiftUI seam only: the chapter files, the theme stylesheet and
// the position store stay in `EPUBNativePagedReader`, which owns them.

#if canImport(UIKit)
import SwiftUI
import UIKit

/// 分页 EPUB 的 SwiftUI 桥。
///
/// 依据：A 栏〈卷曲状态机·补证51〉2.4 差异表——参考里 PagedEPUBView(20 字段)
/// 与 ContinuousEPUBView(18 字段)**不同构**，共同前缀只有 #0–#3
/// （publication/root/location/settings）；Paged 多 mode/isSuspended/
/// onToggleBookmark、缺 onChapterAnchor、onLoading 为 Optional、末尾回调是
/// onSearchReturnPage。所以本桥与连续滚动桥不共享字段序，也不按 md 槽位复用。
/// 另：`makeUIView` 造 EPUBContinuousScrollView 是 ContinuousEPUBView 的见证
/// （md accessor 0x100077fd0），不是分页视图的证据，勿搬到这里。
struct JingyeEPUBPagedView: UIViewControllerRepresentable {
    let chapterURLs: [URL]
    let readRoot: URL
    let css: String
    let pageBackground: UIColor
    let startChapter: Int
    let startProgression: Double
    let isCurl: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    let pageMargin: CGFloat
    /// A chapter to jump to (TOC / bookmark). Consumed once, then cleared.
    let jumpRequest: (chapter: Int, progression: Double)?
    /// 跳转已落页：由容器通知上层把 jumpRequest 清掉（不用通用 onPageChanged
    /// 清，否则任何一次测量触发的 report 都可能把还在路上的跳转吞掉）。
    var onJumpApplied: (() -> Void)?
    let onPageChanged: (Int) -> Void
    var onChapterChanged: ((_ spine: Int, _ pageInChapter: Int, _ pageCount: Int) -> Void)?
    /// Fires once the host knows its real reading band.
    var onReadingBand: ((CGSize) -> Void)?
    /// 长按选中了一个词：命中本身 + 它所在的章节（spine 下标）。
    var onWordSelected: ((JingyeEPUBWordSelection, Int) -> Void)?
    /// 每章要画的高亮（章节下标 → 列表）。落库的高亮由容器读出来交给这里。
    var chapterHighlights: [Int: [JingyeEPUBHighlight]] = [:]
    /// 每章的 TOC 条目（标题 + fragment）：页内标题优先用 TOC fragment
    /// （依据：规格 §5.3 / 清单项 16）。
    var chapterHeadings: [[JingyeEPUBHeadingEntry]] = []
    /// 当前页的页内章节标题，经页内标题脚本（0x1009b4020）得出。
    var onPageHeading: ((String) -> Void)?

    func makeUIViewController(context: Context) -> JingyeEPUBReaderController {
        let controller = JingyeEPUBReaderController()
        controller.configure(
            chapterURLs: chapterURLs,
            readRoot: readRoot,
            css: css,
            pageBackground: pageBackground,
            startChapter: startChapter,
            startProgression: startProgression,
            topInset: topInset,
            bottomInset: bottomInset,
            pageMargin: pageMargin,
            isCurl: isCurl
        )
        controller.onPageChanged = onPageChanged
        controller.onChapterChanged = onChapterChanged
        controller.onReadingBand = onReadingBand
        controller.onWordSelected = onWordSelected
        controller.onJumpApplied = onJumpApplied
        controller.chapterHeadings = chapterHeadings
        controller.onPageHeading = onPageHeading
        controller.applyHighlights(chapterHighlights)
        return controller
    }

    func updateUIViewController(_ controller: JingyeEPUBReaderController, context: Context) {
        controller.onPageChanged = onPageChanged
        controller.onChapterChanged = onChapterChanged
        controller.onReadingBand = onReadingBand
        controller.onWordSelected = onWordSelected
        controller.onJumpApplied = onJumpApplied
        controller.chapterHeadings = chapterHeadings
        controller.onPageHeading = onPageHeading
        controller.applyHighlights(chapterHighlights)
        controller.apply(
            css: css,
            pageBackground: pageBackground,
            pageMargin: pageMargin,
            topInset: topInset,
            bottomInset: bottomInset,
            isCurl: isCurl
        )
        if let jump = jumpRequest {
            // 跳转不能同步跑在 SwiftUI 更新里：落页回调会写 @State（page /
            // jumpRequest），触发 "Modifying state during view update"。下一
            // runloop 再跳，并按请求值去重，避免同一请求每次 update 都重跳。
            let coordinator = context.coordinator
            if coordinator.lastJump?.chapter != jump.chapter
                || coordinator.lastJump?.progression != jump.progression {
                coordinator.lastJump = (jump.chapter, jump.progression)
                DispatchQueue.main.async { [weak controller] in
                    controller?.jump(toChapter: jump.chapter, progression: jump.progression)
                }
            }
        } else {
            context.coordinator.lastJump = nil
        }
    }

    static func dismantleUIViewController(
        _ controller: JingyeEPUBReaderController,
        coordinator: Coordinator
    ) {
        controller.tearDown()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastJump: (chapter: Int, progression: Double)?
    }
}

/// Hosts the system curl pager over a `JingyeEPUBPageSource`.
@MainActor
final class JingyeEPUBReaderController: UIViewController {
    /// Bumped every time a page list replaces another. A list that has been
    /// swapped out can still have a page finishing its measurement; its
    /// report describes a list the reader is no longer looking at.
    private var sourceID = 0

    var onPageChanged: ((Int) -> Void)?
    var onChapterChanged: ((_ spine: Int, _ pageInChapter: Int, _ pageCount: Int) -> Void)?
    var onReadingBand: ((CGSize) -> Void)?
    var onWordSelected: ((JingyeEPUBWordSelection, Int) -> Void)?
    /// 每章的 TOC 条目（页内标题；依据：规格 §5.3 / 清单项 16）。
    var chapterHeadings: [[JingyeEPUBHeadingEntry]] = []
    /// 页内标题回调（0x1009b4020）。
    var onPageHeading: ((String) -> Void)?
    /// 跳转已落页（由 jump 主动通知，不依赖通用 report）。
    var onJumpApplied: (() -> Void)?

    /// 当前屏上那页属于哪个页表、哪个 (章,页)：页数测量后列表变长但锚点页没变时
    /// 不换控制器（换 = 新建 WKWebView 重新载入 → 空白/闪）。
    private weak var mountedSource: JingyeEPUBPageSource?
    private var mountedCell: JingyeEPUBPageRef?

    private let host = JingyePagedHost()
    private var source: JingyeEPUBPageSource?
    /// Chapter-relative text progress (0…1) of the page on screen, re-read
    /// after every settle. `nil` until the page has reported once.
    private var textProgress: Double?
    /// One scroll-boundary report per run loop: the pager re-asks for the
    /// same off-screen page during a single drag.
    private var scrollBoundaryReported = false
    private var pageMargin: CGFloat = 0
    /// First line measured from the top of the sheet, and the strip kept clear
    /// under the last line — the same two numbers the text reader uses.
    private var topInset: CGFloat = 0
    private var bottomInset: CGFloat = 0
    private var pageBackground: UIColor = .systemBackground
    private var css = ""
    private var lastBand: CGSize = .zero
    /// 卷曲 or 平移. The setting governs EPUB the same way it governs text.
    private var isCurl = true
    private var scrollPager: UIPageViewController?
    private var scrollTap: ReaderPagingTapGestureRecognizer?
    /// 平移页的长按（卷曲页用 host 的那只，转发到 onLongPressPoint）。
    private var scrollPress: UILongPressGestureRecognizer?
    /// A slide-pager transition is running; a side tap must not swap its
    /// controllers under it (the text reader has the same gate).
    private var scrollTransitionActive = false
    private lazy var scrollGestureDelegate = SimultaneousGestureDelegate()
    /// Chapter whose real last page is still owed (it had no measured count
    /// when the reader asked to go back into it).
    private var pendingLastPageChapter: Int?
    private var initialRevealWorkItem: DispatchWorkItem?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        host.onPageChanged = { [weak self] index in self?.report(index) }

        // The page list is one resource; a turn past its end means the reader
        // wants the next spine item. Reported upward so the owner can load it.
        host.onBoundary = { [weak self] delta in
            guard let self else { return }
            let name: Notification.Name = delta < 0 ? .readerPreviousPage : .readerNextPage
            // 与 TXT 桥一致：下一拍投递，并按代际作废换 pager/销毁后残留的通知。
            let generation = self.scrollBoundaryGeneration
            DispatchQueue.main.async { [weak self] in
                guard let self, self.scrollBoundaryGeneration == generation else { return }
                NotificationCenter.default.post(name: name, object: nil)
            }
        }
        // 卷曲页的长按由 host 转发过来（WebKit 页面只能异步取词）；平移页没有
        // host 在场，另装一只长按。
        host.onLongPressPoint = { [weak self] point in
            guard let self else { return }
            self.selectWord(at: point, in: self.host.view)
        }
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        // `configure` already recorded which pager the setting asks for, so a
        // slide-mode reader never reaches the `isCurl != self.isCurl` change
        // check in `apply` — the scroll pager would never be installed and an
        // EPUB set to 平移 still ran the curl. Only the pager is created here:
        // the view has no size yet, so seating a page now would build one at
        // zero bounds (a second WebView for the same page once layout lands).
        if !isCurl {
            host.view.isHidden = true
            installScrollPagerIfNeeded()
        }
    }

    /// The sheet itself. The insets are NOT taken out here: the page's own
    /// stylesheet applies them once, and doing it in both places narrowed the
    /// text column by a second side margin and pushed the first line down by a
    /// second top inset — the paged EPUB body was visibly narrower and lower
    /// than the same book in scroll mode.
    private var readingBand: CGSize {
        CGSize(width: max(view.bounds.width, 1), height: max(view.bounds.height, 1))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let band = readingBand
        let bandChanged = band.width > 1 && band.height > 1 && band != lastBand
        if view.bounds.width > 1, let source {
            if source.reloadCache(css: css, pageMargin: pageMargin,
                                  width: view.bounds.width, height: view.bounds.height,
                                  insets: currentInsets) {
                needsInitialBind = false
                applyInitialRevealMask(for: source)
                let index = source.index(of: source.anchor)
                if isCurl {
                    host.rebind(source: source, index: index)
                    report(index)
                } else {
                    seatScrollPager(at: index)
                }
                revealAfterSeat(source)
                if bandChanged { lastBand = band; onReadingBand?(band) }
                return
            }
        }
        // A configure that arrived before the view was on screen deferred its
        // bind; the band here is the first real one, so this is where it lands.
        // The bind has just installed pages for this band — asking for a
        // rebind in the same pass would swap them again while UIKit is still
        // flushing the first swap.
        if needsInitialBind, view.window != nil, let source, view.bounds.width > 1 {
            needsInitialBind = false
            let index = source.index(of: source.anchor)
            applyInitialRevealMask(for: source)
            if isCurl {
                host.bind(source: source, index: index)
                // `bind` itself reports nothing; the slide pager's seat does.
                report(index)
            } else {
                installScrollPagerIfNeeded()
                seatScrollPager(at: index)
            }
            if bandChanged {
                lastBand = band
                onReadingBand?(band)
            }
            return
        }
        // Still off screen (or still zero-sized): nothing to lay out yet, and
        // a rebind here would bind a pager the reader cannot see and then bind
        // again when it arrives — two swaps for one launch.
        if needsInitialBind { return }
        guard bandChanged else { return }
        lastBand = band
        onReadingBand?(band)
        rebind()
    }

    /// `configure` ran before the view was in a window, so nothing is bound yet.
    private var needsInitialBind = false
    /// 每章要画的高亮（章节下标 → 列表）；每次页表重建都带给新页表。
    private var chapterHighlights: [Int: [JingyeEPUBHighlight]] = [:]

    /// 换一批高亮：已建好的页立刻重画；之后新建的页从页表里自带。
    func applyHighlights(_ map: [Int: [JingyeEPUBHighlight]]) {
        guard map != chapterHighlights else { return }
        chapterHighlights = map
        source?.applyHighlights(map)
    }

    func configure(
        chapterURLs: [URL],
        readRoot: URL,
        css: String,
        pageBackground: UIColor,
        startChapter: Int,
        startProgression: Double,
        topInset: CGFloat,
        bottomInset: CGFloat,
        pageMargin: CGFloat,
        isCurl: Bool
    ) {
        self.topInset = topInset
        self.bottomInset = bottomInset
        self.isCurl = isCurl
        self.css = css
        self.pageBackground = pageBackground
        self.pageMargin = pageMargin
        sourceID &+= 1
        let id = sourceID
        let cachedCounts = chapterURLs.map {
            JingyeEPUBPageCountCache.load(
                chapterURL: $0, css: css, pageMargin: pageMargin,
                width: layoutWidth, height: layoutHeight, insets: currentInsets
            )
        }
        let source = JingyeEPUBPageSource(
            chapterURLs: chapterURLs,
            readRoot: readRoot,
            css: css,
            pageBackground: pageBackground,
            startChapter: startChapter,
            startProgression: startProgression,
            pageMargin: pageMargin,
            carriedPageCounts: cachedCounts,
            onRelayout: { [weak self] in
                guard let self, self.sourceID == id else { return }
                self.rebind()
            }
        )
        // The band has to be in place BEFORE the first page is built: a page
        // measured at zero insets caches the wrong column count.
        source.insets = currentInsets
        source.cacheCss = css
        source.cacheWidth = layoutWidth
        source.cacheHeight = layoutHeight
        source.applyHighlights(chapterHighlights)
        // A second configure replaces the list wholesale; the one it displaces
        // still owns live web views and nobody else can reach them — but it may
        // still be the list the pager is showing, so it is stopped only after
        // the new pages are on screen.
        let displaced = self.source
        self.source = source
        guard view.window != nil || view.bounds.width > 1 else {
            // Not on screen yet. Everything hung off this call would be wasted,
            // and the next `viewDidLayoutSubviews` may not fire if the band is
            // unchanged — so the bind is remembered and made on mount.
            needsInitialBind = true
            if let displaced, displaced !== source {
                Task { @MainActor [displaced] in displaced.evictAll() }
            }
            return
        }
        needsInitialBind = false
        let index = source.index(of: source.anchor)
        applyInitialRevealMask(for: source)
        if isCurl {
            host.bind(source: source, index: index)
            report(index)
        } else {
            installScrollPagerIfNeeded()
            seatScrollPager(at: index)
        }
        applyInitialRevealMask(for: source)
        if let displaced, displaced !== source {
            // Next turn: `bind` installs the new controller synchronously, and
            // stopping a page UIKit still holds would blank it.
            Task { @MainActor [displaced] in displaced.evictAll() }
        }
    }

    func apply(
        css: String,
        pageBackground: UIColor,
        pageMargin: CGFloat,
        topInset: CGFloat,
        bottomInset: CGFloat,
        isCurl: Bool
    ) {
        if isCurl != self.isCurl {
            // Same rule as the text pager: take the anchor from the pager that
            // is on screen BEFORE `isCurl` flips to name the other one.
            let anchor = livePageIndex()
            self.isCurl = isCurl
            installPager(anchor: anchor)
        }
        let cssChanged = css != self.css
        let marginChanged = pageMargin != self.pageMargin
        // The chrome floats over the page, so raising or lowering the bar
        // changes the band and therefore where every column breaks. Leaving
        // the insets out of this comparison kept the old breaks: the last
        // lines stayed under the bar when it came up.
        let insetsChanged = topInset != currentInsets.top || bottomInset != currentInsets.bottom
        self.pageBackground = pageBackground
        guard cssChanged || marginChanged || insetsChanged else { return }
        self.css = css
        self.pageMargin = pageMargin
        currentInsets = UIEdgeInsets(
            top: topInset, left: currentInsets.left,
            bottom: bottomInset, right: currentInsets.right
        )
        // A stylesheet or margin change re-cuts every column, so the source is
        // rebuilt at the anchor rather than re-used with stale widths.
        guard let old = source, !old.chapters.isEmpty else { return }
        let anchor = old.anchor
        // A page NUMBER is not a reading position: re-cutting the columns
        // changes how many there are, so "page 1 of 2" lands mid-chapter once
        // the same chapter is 3 pages. Carry the chapter-relative text
        // progress instead, taken before the old pages go away.
        let previousProgress = textProgress
        sourceID &+= 1
        let id = sourceID
        let replacement = JingyeEPUBPageSource(
            chapterURLs: old.chapters,
            readRoot: old.readRoot,
            css: css,
            pageBackground: pageBackground,
            startChapter: anchor.chapter,
            startProgression: previousProgress
                ?? (Double(anchor.page) / Double(max(old.pageCountInChapter(anchor.chapter), 1))),
            pageMargin: pageMargin,
            carriedPageCounts: old.measuredPageCounts,
            onRelayout: { [weak self] in
                guard let self, self.sourceID == id else { return }
                self.rebind()
            }
        )
        replacement.insets = currentInsets
        replacement.cacheCss = css
        replacement.cacheWidth = layoutWidth
        replacement.cacheHeight = layoutHeight
        replacement.applyHighlights(chapterHighlights)
        source = replacement
        // A stylesheet/margin swap re-cuts every column; it must go through the
        // queue like any other re-measure, or it can land mid-curl. And in
        // slide mode the visible pager is the scroll one — seating the hidden
        // curl host there left the page on screen showing the OLD list while
        // its views were stopped below: a blank sheet until something else
        // happened to re-measure.
        let index = replacement.index(of: replacement.anchor)
        applyInitialRevealMask(for: replacement)
        if isCurl {
            host.rebind(source: replacement, index: index)
        } else {
            installScrollPagerIfNeeded()
            seatScrollPager(at: index)
        }
        // The rebuilt list renders the new stylesheet; the old pages still
        // hold the previous one and their own WebContent processes. They are
        // unreachable from the pager now, so stopping them is safe — once
        // the host is idle: a bare `Task { @MainActor }` can run while UIKit
        // is still curling one of them, and that page goes white mid-animation.
        if isCurl {
            host.whenIdle { old.evictAll() }
        } else {
            whenScrollIdle { old.evictAll() }
        }
    }

    func jump(toChapter chapter: Int, progression: Double) {
        guard let source, chapter >= 0, chapter < source.chapters.count else {
            notifyJumpApplied()
            return
        }
        // A chapter that has not been measured yet pretends to be one page, so
        // "the last page of the previous chapter" would land on its first.
        // Remember the ask and take the real last page once it is measured.
        if progression >= 1, !source.isMeasured(chapter) {
            // Ask for the chapter first: the recursive call clears the mark
            // below, so remembering it before would erase the very request
            // this branch exists to make.
            jump(toChapter: chapter, progression: 0)
            pendingLastPageChapter = chapter
            return
        }
        pendingLastPageChapter = nil
        let pages = max(source.pageCountInChapter(chapter), 1)
        let page = min(max(Int((progression * Double(pages)).rounded()), 0), pages - 1)
        let index = source.index(of: JingyeEPUBPageRef(chapter: chapter, page: page))
        source.setAnchor(index: index)
        // In slide mode the curl host is hidden: seating it would move the
        // pages nobody is looking at and leave the visible pager on the old
        // chapter until the next measurement happened to rebind.
        if isCurl {
            host.rebind(source: source, index: index)
            report(index)
        } else {
            installScrollPagerIfNeeded()
            seatScrollPager(at: index)
        }
        if !source.isAwaitingInitialProgress {
            revealAfterSeat(source)
        }
        notifyJumpApplied()
    }

    /// 通知上层这次跳转已落页（异步，避开 SwiftUI 的 view update 期写状态）。
    private func notifyJumpApplied() {
        guard let onJumpApplied else { return }
        DispatchQueue.main.async { onJumpApplied() }
    }

    func tearDown() {
        // WKWebView memory only goes away with the page: stop every one and
        // drop the pager's controllers, or leaving a book keeps a chapter's
        // worth of WebContent processes alive.
        source?.evictAll()
        source = nil
        // Cut the data source off before the source goes away: a pager still
        // holding it would keep asking for pages and, with `source == nil`,
        // read a torn-down state as "past the start".
        scrollPager?.dataSource = nil
        scrollPager?.delegate = nil
        scrollPager?.view.removeFromSuperview()
        scrollPager?.removeFromParent()
        scrollPager = nil
        pendingScrollSeat = nil
        scrollIdleWork.removeAll()
        scrollFlushing = false
        scrollTransitionActive = false
        // Anything the dying pager queued is now stale.
        scrollBoundaryGeneration &+= 1
        scrollBoundaryReported = false
        scrollBoundarySuppressUntil = 0
        scrollBoundaryGestureSpent = false
        scrollBoundaryGestureClearToken &+= 1
        pendingLastPageChapter = nil
        if let press = scrollPress { view.removeGestureRecognizer(press) }
        scrollPress = nil
        if let tap = scrollTap { view.removeGestureRecognizer(tap) }
        scrollTap = nil
        initialRevealWorkItem?.cancel()
        initialRevealWorkItem = nil
        host.tearDown()
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }

    // MARK: - Pager swap

    /// Swaps the pager for the selected turn style, keeping the page the
    /// reader is actually on — a setting change must not move them.
    private func installPager(anchor: Int) {
        // The pager being replaced may have queued a boundary report; it must
        // not land as a chapter change on the pager that replaces it.
        scrollBoundaryGeneration &+= 1
        scrollBoundaryReported = false
        scrollBoundarySuppressUntil = 0
        scrollBoundaryGestureSpent = false
        scrollBoundaryGestureClearToken &+= 1
        if isCurl {
            scrollPager?.view.removeFromSuperview()
            scrollPager?.removeFromParent()
            scrollPager = nil
            // 旧的平移座位队列作废：否则切回卷曲后回放的旧 index 会覆盖
            // anchor/mountedCell，而卷曲宿主还停在原页（脱节/错页）。
            pendingScrollSeat = nil
            scrollFlushing = false
            scrollPress?.isEnabled = false
            // Visible again: hiding it for the slide layout must not leave the
            // reader looking at the bare background.
            host.view.isHidden = false
            guard let source else { return }
            host.rebind(source: source, index: anchor)
        } else {
            host.view.isHidden = true
            installScrollPagerIfNeeded()
            scrollPress?.isEnabled = true
            seatScrollPager(at: anchor)
        }
    }

    /// 长按落点 → 当前页上的那个词。页面自己问 WebKit（异步）再交回来。
    private func selectWord(at point: CGPoint, in space: UIView) {
        guard let source else { return }
        let index = livePageIndex()
        guard let page = source.pageView(at: index),
              let chapterAtGesture = source.chapterRef(at: index)?.chapter else { return }
        let pointInPage = page.convert(point, from: space)
        page.selectWord(at: pointInPage) { [weak self] hit in
            guard let self, let hit else { return }
            // 与 visibleHeading/chapterOffset 回调同一约定：页面重排后旧扁平下标
            // 可能指向另一章，必须校验锚点与章号一致才交付。
            guard self.source === source, source.isAnchor(index),
                  source.chapterRef(at: index)?.chapter == chapterAtGesture else {
                return
            }
            self.onWordSelected?(hit, chapterAtGesture)
        }
    }

    @objc private func handleScrollPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, !isCurl, !scrollTransitionActive else { return }
        selectWord(at: gesture.location(in: view), in: view)
    }

    private func livePageIndex() -> Int {
        if isCurl { return host.currentIndex }
        if let source, mountedSource === source, let cell = mountedCell {
            return source.index(of: cell)
        }
        if let visible = scrollPager?.viewControllers?.first as? JingyePageController {
            return visible.pageIndex
        }
        return source?.index(of: source?.anchor ?? JingyeEPUBPageRef(chapter: 0, page: 0)) ?? 0
    }

    /// A slide pager answers drags only. A tap on either side is ours: turn
    /// one page, or — at a chapter edge — report the boundary so the owner
    /// loads the neighbouring spine item.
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
        guard let region = slideTapRegion(at: point, in: bounds) else { return }
        switch region {
        case .previous:
            turnScroll(by: -1)
        case .next:
            turnScroll(by: 1)
        case .toggleChrome:
            postReaderTapRegion(at: point, in: bounds)
        }
    }

    private func turnScroll(by delta: Int) {
        guard let source, source.pageCount > 0 else { return }
        let current = livePageIndex()
        let target = current + delta
        guard target >= 0, target < source.pageCount else {
            // Same door as the data source uses: a tap at the edge can also
            // make UIKit ask for the missing neighbour, and posting straight
            // from here would let one tap turn two chapters.
            reportScrollBoundary(delta)
            return
        }
        // `seatScrollPager` reports once the page is actually on screen; a
        // report here would claim the target while a queued seat can still be
        // overridden by the next tap, leaving progress and the visible page
        // out of step.
        seatScrollPager(at: target)
    }

    private func installScrollPagerIfNeeded() {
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
        if scrollTap == nil {
            let tap = ReaderPagingTapGestureRecognizer(
                target: self, action: #selector(JingyeEPUBReaderController.handleScrollTap(_:))
            )
            tap.delegate = scrollGestureDelegate
            tap.cancelsTouchesInView = false
            view.addGestureRecognizer(tap)
            scrollTap = tap
        }
        if scrollPress == nil {
            let press = UILongPressGestureRecognizer(
                target: self, action: #selector(JingyeEPUBReaderController.handleScrollPress(_:))
            )
            press.minimumPressDuration = 0.5
            press.cancelsTouchesInView = false
            press.isEnabled = !isCurl
            view.addGestureRecognizer(press)
            scrollPress = press
            scrollTap?.require(toFail: press)
        }
    }

    private func seatScrollPager(at index: Int) {
        guard !isCurl, scrollPager != nil else { return }
        guard let source, source.pageCount > 0 else { return }
        // 可见页已经是锚点页（只是尺寸/页数表变了）：不重建控制器，否则
        // makePage 会新建 WKWebView 重新载入，白一下再等分页。
        if !scrollFlushing,
           scrollPager?.viewControllers?.first as? JingyePageController != nil,
           mountedSource === source, mountedCell == source.anchor {
            // 页表重排后扁平 index 会漂移，不能用 visible.pageIndex 比较：
            // mountedCell 记的是(章,页)身份，锚点未变就是同一页，不重建。
            return
        }
        // A second swap before UIKit finishes flushing the first trips
        // `_flushViewController`. One per runloop turn, latest wins. Check
        // before building a page: makePage starts a real WKWebView load, and
        // a queued seat would throw it away (or loss the tap when it is nil).
        guard !scrollFlushing else {
            pendingScrollSeat = index
            return
        }
        guard let page = source.makePage(at: index) else { return }
        scrollFlushing = true
        // A programmatic swap ends any user drag it interrupted; leaving the
        // flag up would swallow side taps until the next drag happened to
        // end a transition that no longer exists.
        scrollTransitionActive = false
        scrollPager?.setViewControllers([page], direction: .forward, animated: false)
        scrollTransitionActive = false
        scrollSettledAt = CFAbsoluteTimeGetCurrent()
        scrollBoundarySuppressUntil = scrollSettledAt + 1.2
        // UIKit has taken it; this is the only place the slide pager's real
        // position is known. Everything that reads or persists progress hangs
        // off it, so it is reported here rather than at the tap site.
        report(index)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollFlushing = false
            if let queued = self.pendingScrollSeat {
                self.pendingScrollSeat = nil
                self.seatScrollPager(at: queued)
            }
            self.drainScrollIdle()
        }
    }

    /// Runs `work` once the slide pager is neither flushing a swap nor
    /// mid-drag. A rebuild used one main-queue hop to stop the old pages, which
    /// can land while the pager is still animating one of them.
    func whenScrollIdle(_ work: @escaping () -> Void) {
        guard scrollFlushing || scrollTransitionActive else {
            DispatchQueue.main.async(execute: work)
            return
        }
        scrollIdleWork.append(work)
    }

    private var scrollIdleWork: [() -> Void] = []

    private func drainScrollIdle() {
        guard !scrollFlushing, !scrollTransitionActive, !scrollIdleWork.isEmpty else { return }
        let work = scrollIdleWork
        scrollIdleWork = []
        DispatchQueue.main.async {
            work.forEach { $0() }
        }
    }

    /// Bumped whenever the pager is swapped or torn down. A boundary report
    /// queued by the pager that is going away must not fire after the reader
    /// changed mode — it would turn into a chapter change nobody asked for.
    private var scrollBoundaryGeneration = 0

    /// Whether the reader is turning the page right now: a drag transition is
    /// under way, or the pager's own pan is live under a finger. A neighbour
    /// query that answers false is UIKit settling a seat, not a chapter turn.
    private var scrollIsTurning: Bool {
        if scrollTransitionActive { return true }
        guard let pager = scrollPager else { return false }
        return Self.hasActiveGesture(in: pager.view)
    }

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
    /// query is bookkeeping, not the reader asking for a chapter.
    private var scrollSettledAt: CFAbsoluteTime = 0

    /// 落页后的边界抑制窗 + 同一次手势已换章标记。没有它们，边界换章后
    /// 手指仍在屏上，新章首页被继续往边界拖时再报一次边界，直接弹回上一章。
    private var scrollBoundarySuppressUntil: CFAbsoluteTime = 0
    private var scrollBoundaryGestureSpent = false
    /// Bumped whenever the gesture-end poll is superseded (teardown/swap).
    private var scrollBoundaryGestureClearToken = 0

    /// Clears the per-gesture latch once the finger lifts: the pager only asks
    /// for neighbours while a drag is live, so a latch waiting for the next
    /// boundary query would swallow later chapter turns.
    private func startBoundaryGestureEndPoll() {
        scrollBoundaryGestureClearToken &+= 1
        pollBoundaryGestureEnd(token: scrollBoundaryGestureClearToken)
    }

    /// Poll ticks before giving up on the lift-off (150 × 20 ms ≈ 3 s).
    private static let boundaryGesturePollLimit = 150

    private func pollBoundaryGestureEnd(token: Int, ticks: Int = 0) {
        // 20 ms for the first 3 s, then 100 ms. The latch is never dropped
        // while a recogniser is still mid-gesture.
        let delay: TimeInterval = ticks < Self.boundaryGesturePollLimit ? 0.02 : 0.1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.scrollBoundaryGestureClearToken == token,
                  self.scrollBoundaryGestureSpent else { return }
            if self.scrollPagerGestureActive {
                self.pollBoundaryGestureEnd(token: token, ticks: ticks + 1)
            } else {
                self.scrollBoundaryGestureSpent = false
            }
        }
    }

    /// Live gesture inside the slide pager only (the outer view also carries
    /// the curl host's recognisers).
    private var scrollPagerGestureActive: Bool {
        guard let pager = scrollPager else { return false }
        return Self.hasActiveGesture(in: pager.view)
    }

    /// A boundary counts if a finger is on the page, or the pager has had
    /// time to finish its own housekeeping since the last page change.
    private var scrollAllowsBoundary: Bool {
        if scrollBoundaryGestureSpent {
            if scrollPagerGestureActive { return false }
            scrollBoundaryGestureSpent = false
        }
        if scrollIsTurning { return true }
        let now = CFAbsoluteTimeGetCurrent()
        guard now >= scrollBoundarySuppressUntil else { return false }
        return now - scrollSettledAt > 0.8
    }

    /// True while the slide pager may still be flushing a controller swap.
    private var scrollFlushing = false
    /// The seat waiting for the next turn, if any.
    private var pendingScrollSeat: Int?

    /// 首开保存进度尚未测量完成时把分页层透明，测量并落到保存页后再显示。
    private func applyInitialRevealMask(for source: JingyeEPUBPageSource) {
        let awaiting = source.isAwaitingInitialProgress
        let alpha: CGFloat = awaiting ? 0 : 1
        host.view.alpha = alpha
        scrollPager?.view.alpha = alpha
        if awaiting {
            initialRevealWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.host.view.alpha = 1
                self.scrollPager?.view.alpha = 1
                self.initialRevealWorkItem = nil
            }
            initialRevealWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: item)
        } else {
            initialRevealWorkItem?.cancel()
            initialRevealWorkItem = nil
        }
    }

    /// 落页之后再揭晓，避免先显示旧的占位页（章首页）再跳到保存页。
    private func revealAfterSeat(_ source: JingyeEPUBPageSource) {
        let reveal: () -> Void = { [weak self] in
            guard let self else { return }
            self.applyInitialRevealMask(for: source)
        }
        if isCurl {
            host.whenIdle(reveal)
        } else {
            whenScrollIdle(reveal)
        }
    }

    private func rebind() {
        guard let source, view.bounds.width > 1 else { return }
        source.reloadCache(css: css, pageMargin: pageMargin,
                           width: view.bounds.width, height: view.bounds.height,
                           insets: currentInsets)
        // The chapter the reader went back into has now been measured: take
        // its real last page instead of the placeholder page 0.
        if let chapter = pendingLastPageChapter, source.isMeasured(chapter) {
            pendingLastPageChapter = nil
            // Only land on the last page if the reader is still where the
            // request put them: the placeholder page 0 of that chapter. Once
            // they have turned away, the measurement is just a new page count
            // and must be handled like any other re-layout.
            let placeholder = JingyeEPUBPageRef(chapter: chapter, page: 0)
            guard source.anchor == placeholder else {
                // Fall through to the ordinary re-layout below.
                if !isCurl {
                    seatScrollPager(at: source.index(of: source.anchor))
                    revealAfterSeat(source)
                    return
                }
                host.rebind(source: source, index: source.index(of: source.anchor))
                report(source.index(of: source.anchor))
                revealAfterSeat(source)
                return
            }
            let last = source.pageCountInChapter(chapter) - 1
            let index = source.index(of: JingyeEPUBPageRef(chapter: chapter, page: last))
            source.setAnchor(index: index)
            if isCurl {
                host.rebind(source: source, index: index)
                report(index)
            } else {
                seatScrollPager(at: index)
            }
            revealAfterSeat(source)
            return
        }
        if !isCurl {
            // A chapter measured itself; the slide pager is showing pages from
            // the list that just changed under it.
            seatScrollPager(at: source.index(of: source.anchor))
            revealAfterSeat(source)
            return
        }
        // A chapter reporting a new page count rebuilds the flat list, and the
        // anchor is the only value that still means the same page afterwards.
        // Measured on a background-ish turn? It is always main; the host defers
        // it if a curl is in flight, so a measurement can never yank the page
        // out from under the reader's finger.
        let index = source.index(of: source.anchor)
        if host.currentIndex == index, mountedSource === source, mountedCell == source.anchor {
            // 屏上这页就是锚点页（只是后面/前面某章页数变了）：目录投影变了，
            // 可见页没变。rebind 会换一个新控制器 + 新建 WKWebView 重新载入，
            // 白一下再等分页——就是切章/测量时的空白闪页。
            revealAfterSeat(source)
            return
        }
        host.rebind(source: source, index: index)
        revealAfterSeat(source)
    }

    /// The band the text may occupy, in this controller's coordinates. Stored
    /// so a change can be detected: it is what decides where columns break.
    private var layoutWidth: CGFloat {
        view.bounds.width > 1 ? view.bounds.width : UIScreen.main.bounds.width
    }

    private var layoutHeight: CGFloat {
        view.bounds.height > 1 ? view.bounds.height : UIScreen.main.bounds.height
    }

    private var currentInsets: UIEdgeInsets {
        get {
            UIEdgeInsets(
                top: topInset, left: pageMargin,
                bottom: bottomInset, right: pageMargin
            )
        }
        set {
            topInset = newValue.top
            bottomInset = newValue.bottom
            pageMargin = newValue.left
        }
    }

    /// Pushes the current reading band onto the page list, so pages built
    /// afterwards (and already-cached ones) lay their text into the same box.
    private func applyInsetsToSource() {
        source?.insets = currentInsets
    }

    private func report(_ index: Int) {
        guard let source else { return }
        applyInsetsToSource()
        source.setAnchor(index: index)
        source.evictPages(keeping: index)
        if let mounted = source.chapterRef(at: index) {
            mountedSource = source
            mountedCell = JingyeEPUBPageRef(chapter: mounted.chapter, page: mounted.page)
        }
        onPageChanged?(index)
        if let ref = source.chapterRef(at: index) {
            // 未测量章上报 pageCount=0：宿主据此更新当前章/标题，但
            // 不写进度存档（未测量时页数恒为 1 会把进度覆盖成 0/N）。
            onChapterChanged?(
                ref.chapter,
                ref.page,
                source.isMeasured(ref.chapter) ? ref.pageCount : 0
            )
            // 页内标题（依据：规格 §5.3 / 清单项 16）：脚本优先 TOC fragment，
            // 其次 h1/h2/h3/role=heading，再 document.title/fallback，最后
            // sectionLabel；只把仍停在同一页的结果交出去。
            if let pageView = source.pageView(at: index) {
                let entries = chapterHeadings.indices.contains(ref.chapter)
                    ? chapterHeadings[ref.chapter] : []
                let jsEntries: [[String: Any]] = entries.map {
                    ["title": $0.title, "fragment": $0.fragment ?? ""]
                }
                pageView.visibleHeading(
                    entries: jsEntries,
                    fallback: "",
                    sectionLabel: "\(ref.chapter + 1)"
                ) { [weak self] title in
                    guard let self, let title, !title.isEmpty,
                          self.source === source, source.isAnchor(index) else { return }
                    self.onPageHeading?(title)
                }
            }
        }
        // The page on screen is the only place a reflow can read its own
        // position from; ask it while it is still mounted. The answer arrives
        // a tick later, so it is only kept if this same page is still the one
        // on screen — otherwise a quick turn would file an old page's
        // position as the reader's.
        if let view = source.pageView(at: index) {
            // Drop the old value first. A page that has not laid out yet (or
            // a JS call that fails) answers nil, and keeping the previous
            // chapter's progress there would rebuild the list from a
            // percentage that belongs to different text.
            textProgress = nil
            view.chapterOffset { [weak self] progress in
                guard let self, self.source === source,
                      source.isAnchor(index), let progress else { return }
                self.textProgress = progress
            }
        } else {
            textProgress = nil
        }
        if !source.isAwaitingInitialProgress {
            revealAfterSeat(source)
        }
    }
}

extension JingyeEPUBReaderController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        // Only a reader at the very first page is asking for the chapter
        // before. A controller whose page cannot be resolved (a torn-down
        // pager, a wrapper UIKit handed back) must not be read as "past the
        // start" — that fired a chapter change out of nothing.
        guard let source, let index = pageIndexOf(viewController) else { return nil }
        guard index > 0 else {
            // A drag past the first page is a chapter change; UIKit's own
            // neighbour query while it settles a seat is not.
            if scrollAllowsBoundary { reportScrollBoundary(-1) }
            return nil
        }
        return source.makePage(at: index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let source, let index = pageIndexOf(viewController) else { return nil }
        guard index + 1 < source.pageCount else {
            if scrollAllowsBoundary { reportScrollBoundary(+1) }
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
        scrollSettledAt = CFAbsoluteTimeGetCurrent()
        scrollBoundarySuppressUntil = scrollSettledAt + 1.0
        drainScrollIdle()
        guard completed,
              let visible = pageViewController.viewControllers?.first,
              let index = pageIndexOf(visible) else { return }
        report(index)
    }

    /// Dragging past either end of the chapter asks for the neighbour. The
    /// pager asks for the off-screen page several times per drag, so one
    /// report per run loop is all the owner should see.
    private func reportScrollBoundary(_ delta: Int) {
        guard !scrollBoundaryReported else { return }
        scrollBoundaryReported = true
        scrollBoundaryGestureSpent = scrollPagerGestureActive
        if scrollBoundaryGestureSpent { startBoundaryGestureEndPoll() }
        let generation = scrollBoundaryGeneration
        // Posted on the NEXT run loop, not here: this runs inside the pager's
        // own data-source callback, and a receiver that re-binds the pager
        // synchronously would modify view controllers while UIKit is still
        // asking for one.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.scrollBoundaryGeneration == generation else { return }
            NotificationCenter.default.post(
                name: delta < 0 ? .readerPreviousPage : .readerNextPage,
                object: nil
            )
            // Released after the post returns: a receiver that swaps chapters
            // does it synchronously inside this call, and the old pager can
            // still ask for its neighbour while that happens.
            self.scrollBoundaryReported = false
        }
    }

    private func pageIndexOf(_ controller: UIViewController) -> Int? {
        // EPUB 页按 (章,页) 身份回查当前页表：index 在别章测量后已漂移。
        if let page = controller as? JingyeEPUBPageController, let source {
            return source.index(of: page.ref)
        }
        return (controller as? JingyePageController)?.pageIndex
    }
}

#endif
