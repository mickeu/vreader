// Purpose: the EPUB page list the reference's own pager walks — a flat list of
// (chapter, page) pairs where every page is a real view the system page
// controller curls.
//
// What this replaces: the old per-chapter shared-web-view source, which kept
// ONE web view per chapter shared by every page and photographed it before each
// curl. Each page here owns its web view, so the surface the system curls is the
// surface that renders.

#if canImport(UIKit)
import UIKit

/// One addressable page of an EPUB.
struct JingyeEPUBPageRef: Hashable, Sendable {
    let chapter: Int
    let page: Int
}

@MainActor
final class JingyeEPUBPageSource: JingyePageProviding {

    let chapters: [URL]
    /// The book's extracted root: every page grants read access here so
    /// cross-directory images and styles load.
    let readRoot: URL
    let css: String
    let pageBackground: UIColor
    /// Horizontal reading margin, the same number the text reader uses.
    let pageMargin: CGFloat
    /// The full band the pages lay text into: top of the first line, the strip
    /// kept clear under it, and the side margins.
    var insets: UIEdgeInsets = .zero
    var onRelayout: (() -> Void)?
    /// 版式指纹（CSS 与带宽），页数缓存用；由分页控制器设置。
    var cacheCss: String = ""
    var cacheWidth: CGFloat = 0
    var cacheHeight: CGFloat = 0
    private let startProgressValue: Double
    private let startChapterIndex: Int
    private var hasMeasuredAny = false
    /// 每章要画的高亮（章节下标 → 高亮列表）。页面建出来和列表变化时都会下发。
    private(set) var chapterHighlights: [Int: [JingyeEPUBHighlight]] = [:]

    /// 换一批高亮：新页面取这里的最新值，已建好的页面立刻重画。
    func applyHighlights(_ map: [Int: [JingyeEPUBHighlight]]) {
        guard map != chapterHighlights else { return }
        chapterHighlights = map
        for (ref, view) in pages {
            view.highlights = map[ref.chapter] ?? []
        }
    }

    /// Pages per chapter. `nil` until that chapter has laid out.
    private var pageCounts: [Int?]
    private var cells: [JingyeEPUBPageRef] = []
    /// Pages the host has asked for, kept so a turn re-uses the instance it
    /// already laid out instead of rebuilding a web view.
    private var pages: [JingyeEPUBPageRef: JingyeEPUBPageView] = [:]
    /// Where the reader actually is, as (chapter, page). A flat index is not
    /// stable: when an earlier chapter turns out to be five pages rather than
    /// the one assumed, every later page shifts.
    private(set) var anchor: JingyeEPUBPageRef
    /// 首开时保存的章内页比例：测量前每章只有 1 页，按它算不出真实页号，
    /// 必须等本章页数首次测量后再落页（否则每次都回到章首页）。
    private var initialProgressChapter: Int?
    private var initialProgression: Double = 0
    private var pendingInitialProgress = false
    /// Bumped whenever `cells` is rebuilt.
    private(set) var layoutGeneration = 0
    /// 首开恢复的页尚未测量完成：界面先隐藏，避免闪一下章首页再跳到保存页。
    var isAwaitingInitialProgress: Bool { pendingInitialProgress }

    var pageCount: Int { cells.count }

    init(
        chapterURLs: [URL],
        readRoot: URL,
        css: String,
        pageBackground: UIColor,
        startChapter: Int = 0,
        startProgression: Double = 0,
        pageMargin: CGFloat = 0,
        carriedPageCounts: [Int?] = [],
        onRelayout: (() -> Void)? = nil
    ) {
        self.pageMargin = pageMargin
        self.chapters = chapterURLs
        self.readRoot = readRoot
        self.css = css
        self.pageBackground = pageBackground
        self.startProgressValue = startProgression
        self.onRelayout = onRelayout
        // Until a chapter lays out it is assumed to be one page, so the reader
        // opens and turns immediately instead of waiting for a whole-book
        // measurement it does not need to show page one.
        // A rebuilt source starts from the counts the previous one already
        // measured: without them every chapter collapses to one page for the
        // moment it takes to re-measure, and the anchor's page index no longer
        // exists, which lands the reader back at the first page of the book.
        var carried: [Int?] = Array(repeating: nil, count: chapterURLs.count)
        for (index, count) in carriedPageCounts.enumerated() where index < carried.count {
            carried[index] = count
        }
        pageCounts = carried
        // An empty spine (a publication with no reading order, or a caller
        // that raced an async load) must not index into an empty array. The
        // anchor is resolved before any method call: `rebuildCells` reads it,
        // and a class may not touch self until every stored property is set.
        let chapter = pageCounts.isEmpty
            ? 0
            : min(max(startChapter, 0), chapterURLs.count - 1)
        startChapterIndex = chapter
        let pageCount = pageCounts.isEmpty ? 1 : max(pageCounts[chapter] ?? 1, 1)
        let page = min(max(Int((startProgression * Double(pageCount)).rounded()), 0), pageCount - 1)
        anchor = JingyeEPUBPageRef(chapter: chapter, page: page)
        if startProgression > 0, !pageCounts.isEmpty, pageCounts[chapter] == nil {
            initialProgressChapter = chapter
            initialProgression = min(max(startProgression, 0), 1)
            pendingInitialProgress = true
        }
        rebuildCells()
    }

    /// 首帧真实布局与 configure 时的不同（横屏冷启动/分屏）时，用正确宽高
    /// 重新载入缓存页数并重算锚点。仅在任何章被测量前生效；只在实际重载并
    /// 改动了页数表时才返回 true（无副作用查询）。
    @discardableResult
    func reloadCache(
        css: String, pageMargin: CGFloat, width: CGFloat, height: CGFloat, insets: UIEdgeInsets
    ) -> Bool {
        let metricsChanged = width != cacheWidth || height != cacheHeight
        cacheCss = css
        cacheWidth = width
        cacheHeight = height
        self.insets = insets
        guard metricsChanged, !hasMeasuredAny, width > 1, height > 1, !chapters.isEmpty else {
            return false
        }
        let loaded = chapters.map {
            JingyeEPUBPageCountCache.load(chapterURL: $0, css: css, pageMargin: pageMargin,
                                         width: width, height: height, insets: insets)
        }
        guard loaded.contains(where: { $0 != nil }) else { return false }
        // 与现有表一模一样时不能动 anchor/pending：那是纯查询。
        guard loaded != pageCounts else { return false }
        pageCounts = loaded
        let chapter = min(max(anchor.chapter, 0), chapters.count - 1)
        let count = max(pageCounts[chapter] ?? 1, 1)
        // 只有锚点仍在开卷章时才套保存的开卷进度；已翻到别章的不能错套。
        let page: Int
        if chapter == startChapterIndex {
            page = min(max(Int((startProgressValue * Double(count)).rounded()), 0), count - 1)
        } else {
            page = min(max(anchor.page, 0), count - 1)
        }
        anchor = JingyeEPUBPageRef(chapter: chapter, page: page)
        pendingInitialProgress = startProgressValue > 0 && chapter == startChapterIndex
            && pageCounts[chapter] == nil
        initialProgressChapter = startChapterIndex
        initialProgression = min(max(startProgressValue, 0), 1)
        rebuildCells()
        return true
    }

    // MARK: - JingyePageProviding

    func makePage(at index: Int) -> UIViewController? {
        guard index >= 0, index < cells.count else { return nil }
        let cell = cells[index]
        let page = JingyeEPUBPageController(index: index, ref: cell)
        page.view.backgroundColor = pageBackground
        // A page view belongs to exactly one controller. Re-attaching a
        // cached one is what UIKit does NOT support: the pager pre-fetches
        // neighbours and curls two faces at once, so the same web view would
        // be yanked out of the page that is still on screen — the blank sheet
        // and the vanished back face both came from here. A cached view whose
        // owner has let go is re-used; one still in a controller is rebuilt.
        if let existing = pages[cell], existing.superview == nil {
            existing.insets = insets
            existing.highlights = chapterHighlights[cell.chapter] ?? []
            page.view.addSubview(existing)
            existing.frame = page.view.bounds
            existing.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            return page
        }
        let view = JingyeEPUBPageView(
            chapterURL: chapters[cell.chapter],
            readRoot: readRoot,
            css: css,
            pageIndex: cell.page,
            geometry: EPUBColumnGeometry(
                pageWidth: 0,
                pageHeight: 0,
                topInset: 0,
                bottomInset: 0,
                sideInset: pageMargin
            ),
            pageBackground: pageBackground
        )
        let chapter = cell.chapter
        view.onPageCount = { [weak self] count in
            guard let self else { return }
            // 进过实测即算测过：计数与缓存一致时也不能让 reloadCache 再改锚点。
            self.hasMeasuredAny = true
            // The same count again (a re-flow at the same size) must not
            // rebuild the list: every rebuild moves the anchor.
            guard self.pageCounts[chapter] != count else { return }
            let previousCount = self.pageCounts[chapter]
            self.pageCounts[chapter] = count
            JingyeEPUBPageCountCache.store(
                count: count,
                chapterURL: self.chapters.indices.contains(chapter) ? self.chapters[chapter] : nil,
                css: self.cacheCss,
                pageMargin: self.pageMargin,
                width: self.cacheWidth,
                height: self.cacheHeight,
                insets: self.insets
            )
            // 保存的章内进度在首次测量后才可换算成真实页号。
            if self.pendingInitialProgress, let pendingChapter = self.initialProgressChapter,
               pendingChapter == chapter {
                if self.anchor.chapter == chapter, self.anchor.page == 0 {
                    let pages = max(count, 1)
                    let page = min(max(Int((self.initialProgression * Double(pages)).rounded()), 0), pages - 1)
                    self.anchor = JingyeEPUBPageRef(chapter: chapter, page: page)
                }
                self.pendingInitialProgress = false
            } else if let previousCount, previousCount > 0,
                      self.anchor.chapter == chapter, self.pageCounts.count > chapter {
                // 字体重排等改变页数：锚点按比例换算成新页号，否则页码漂移。
                let scaled = Int((Double(self.anchor.page) / Double(previousCount) * Double(max(count, 1))).rounded())
                self.anchor = JingyeEPUBPageRef(
                    chapter: chapter,
                    page: min(max(scaled, 0), max(count, 1) - 1)
                )
            }
            self.rebuildCells()
            self.onRelayout?()
        }
        view.frame = page.view.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insets = insets
        view.highlights = chapterHighlights[cell.chapter] ?? []
        page.view.addSubview(view)
        pages[cell] = view
        return page
    }

    /// Where the reader is now, for persistence: chapter and how far into it.
    func chapterRef(at index: Int) -> (chapter: Int, page: Int, pageCount: Int)? {
        guard index >= 0, index < cells.count else { return nil }
        let cell = cells[index]
        return (cell.chapter, cell.page, max(pageCounts[cell.chapter] ?? 1, 1))
    }

    /// True once the chapter's real page count has been measured. Before
    /// that every chapter pretends to be one page.
    func isMeasured(_ chapter: Int) -> Bool {
        guard chapter >= 0, chapter < pageCounts.count else { return false }
        return pageCounts[chapter] != nil
    }

    func pageCountInChapter(_ chapter: Int) -> Int {
        guard chapter >= 0, chapter < pageCounts.count else { return 1 }
        return max(pageCounts[chapter] ?? 1, 1)
    }

    /// The counts measured so far, for a rebuilt source to start from.
    var measuredPageCounts: [Int?] { pageCounts }

    /// Remembers the page the reader landed on, as (chapter, page).
    func setAnchor(index: Int) {
        guard index >= 0, index < cells.count else { return }
        anchor = cells[index]
        if pendingInitialProgress, let pendingChapter = initialProgressChapter,
           anchor != JingyeEPUBPageRef(chapter: pendingChapter, page: 0) {
            pendingInitialProgress = false
        }
    }

    /// True when the page at `index` is still the one the reader is on. Used to
    /// discard a position query that came back after the reader turned away.
    func isAnchor(_ index: Int) -> Bool {
        guard index >= 0, index < cells.count else { return false }
        return cells[index] == anchor
    }

    /// Flat index of a chapter/page pair in the CURRENT list. A page that the
    /// list no longer holds (a reflow with fewer pages than the old count)
    /// clamps to the nearest page of that chapter — never to 0, which is the
    /// first page of the whole book and would throw the reader out of the
    /// chapter they were reading.
    func index(of ref: JingyeEPUBPageRef) -> Int {
        if let i = cells.firstIndex(of: ref) { return i }
        let chapter = min(max(ref.chapter, 0), max(chapters.count - 1, 0))
        let page = min(max(ref.page, 0), max(pageCountInChapter(chapter) - 1, 0))
        return cells.firstIndex(of: JingyeEPUBPageRef(chapter: chapter, page: page)) ?? 0
    }

    /// Keeps only the pages around `index`. Each page owns a WKWebView, so an
    /// unbounded page list is an unbounded number of WebContent processes; the
    /// reference kept a five-page window for the same reason.
    func evictPages(keeping index: Int) {
        // Five, not three. The keep-set below reaches four pages at a chapter
        // edge (centre, its neighbour, and the boundary page on each side),
        // and UIPageViewController may have both neighbours mounted while the
        // centre is still on screen. Evicting at four dropped a page that was
        // about to be shown, and a dropped page comes back as a blank sheet.
        guard pages.count > 5, index >= 0, index < cells.count else { return }
        let centre = cells[index]
        dropPages { !isNeighbour($0, of: centre) }
    }

    /// Stops and FORGETS every page matching `predicate`. Forgetting matters:
    /// a stopped page has been detached from its controller, so it would pass
    /// `makePage`'s "not in a view" reuse test and come back as a blank sheet.
    private func dropPages(where predicate: (JingyeEPUBPageRef) -> Bool) {
        let doomed = pages.filter { predicate($0.key) }
        for (ref, view) in doomed {
            view.stop()
            pages.removeValue(forKey: ref)
        }
    }

    /// The pages a single turn can reach without rebuilding: the centre, its
    /// two neighbours inside the chapter, and — at a chapter's edges — the
    /// last page of the chapter before and the first page of the chapter
    /// after. Those boundary pages are exactly what the pager prefetches.
    private func isNeighbour(_ ref: JingyeEPUBPageRef, of centre: JingyeEPUBPageRef) -> Bool {
        if ref == centre { return true }
        if ref.chapter == centre.chapter, abs(ref.page - centre.page) <= 1 { return true }
        if centre.page == 0, ref.chapter == centre.chapter - 1,
           ref.page == pageCountInChapter(ref.chapter) - 1 { return true }
        if centre.page == pageCountInChapter(centre.chapter) - 1,
           ref.chapter == centre.chapter + 1, ref.page == 0 { return true }
        return false
    }

    /// Drops every page. Called when the reader leaves: WKWebView memory only
    /// goes away when the view and its process are released.
    /// The mounted page at a flat index, if it is still resident.
    func pageView(at index: Int) -> JingyeEPUBPageView? {
        guard index >= 0, index < cells.count else { return nil }
        return pages[cells[index]]
    }

    func evictAll() {
        for view in pages.values { view.stop() }
        pages.removeAll()
    }

    // MARK: - List

    private func rebuildCells() {
        var next: [JingyeEPUBPageRef] = []
        next.reserveCapacity(pageCounts.reduce(0) { $0 + ($1 ?? 1) })
        for (chapter, count) in pageCounts.enumerated() {
            for page in 0..<max(count ?? 1, 1) {
                next.append(JingyeEPUBPageRef(chapter: chapter, page: page))
            }
        }
        cells = next
        layoutGeneration += 1
        // Pages whose cell no longer exists cannot be reached; drop them so a
        // chapter that shrank does not leave web views behind.
        let current = Set(next)
        // A page whose cell no longer exists can never be reached again.
        dropPages { !current.contains($0) }
    }
}

/// One page the system curls. The content is a real web view, not a bitmap.
@MainActor
final class JingyeEPUBPageController: JingyePageController {
    /// (章,页) 身份：页数表重排后扁平 index 会漂移，按 ref 回查当前列表。
    let ref: JingyeEPUBPageRef

    init(index: Int, ref: JingyeEPUBPageRef) {
        self.ref = ref
        super.init(index: index)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }
}

#endif


#if canImport(UIKit)
/// 章节页数缓存：同一版式（CSS/页宽/页边距）下把测得的页数按章记下来，
/// 重开时直接按保存的章内进度算页号，不再先露占位章首页。
enum JingyeEPUBPageCountCache {
    private static let defaultsKey = "jingye.epub.pageCounts.v1"
    private static let limit = 400

    private static func stableHash(_ text: String) -> UInt64 {
        var h: UInt64 = 5381
        for b in text.utf8 { h = (h &* 33) ^ UInt64(b) }
        return h
    }

    private static func key(chapterURL: URL?, css: String, pageMargin: CGFloat,
                            width: CGFloat, height: CGFloat, insets: UIEdgeInsets) -> String? {
        guard let chapterURL, !css.isEmpty else { return nil }
        let cssHash = stableHash(css)
        let pathHash = stableHash(chapterURL.path)
        return "\(cssHash)|\(Int(pageMargin.rounded()))|\(Int(width.rounded()))|" +
            "\(Int(height.rounded()))|\(Int(insets.top.rounded()))|" +
            "\(Int(insets.bottom.rounded()))|\(pathHash)"
    }

    static func load(chapterURL: URL?, css: String, pageMargin: CGFloat,
                     width: CGFloat, height: CGFloat, insets: UIEdgeInsets) -> Int? {
        guard let key = key(chapterURL: chapterURL, css: css, pageMargin: pageMargin,
                            width: width, height: height, insets: insets) else { return nil }
        let map = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Int]
        return map?[key]
    }

    static func store(count: Int, chapterURL: URL?, css: String, pageMargin: CGFloat,
                      width: CGFloat, height: CGFloat, insets: UIEdgeInsets) {
        guard count > 0,
              let key = key(chapterURL: chapterURL, css: css, pageMargin: pageMargin,
                            width: width, height: height, insets: insets) else { return }
        var map = (UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Int]) ?? [:]
        guard map[key] != count else { return }
        map[key] = count
        if map.count > limit {
            for k in Array(map.keys) where k != key && map.count > limit {
                map.removeValue(forKey: k)
            }
        }
        UserDefaults.standard.set(map, forKey: defaultsKey)
    }
}

#endif
