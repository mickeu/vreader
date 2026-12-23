// Purpose: TXT / MD 的「系统卷曲 + 真 Core Text 页面」阅读器，照抄静页阅读：
// 每页是一个 CTFrameDraw 手绘的真视图，系统 UIPageViewController 直接当阅读器，
// 拖动跟手来自系统，翻页不截图、不重排版。
//
// 关键（规格 §4）：cachedFramesetter 复用 + 三种签名分离失效；首行固定 120pt。

#if canImport(UIKit)
import UIKit
import CoreText
import SwiftUI

/// Lays a chapter out into pages once, then hands each page its text.
@MainActor
final class JingyeTextPaginator {

    struct Page {
        let range: NSRange
    }

    private(set) var pages: [Page] = []
    private var cachedFramesetter: CTFramesetter?
    private var cachedKey: String = ""

    func invalidate() {
        cachedFramesetter = nil
        cachedKey = ""
        pages = []
    }

    /// Cuts `attributed` into pages that fit `textSize`.
    ///
    /// The framesetter is reused across pages (one instance per text + size),
    /// which is what keeps a long chapter from being re-typeset per page.
    func paginate(attributed: NSAttributedString, textSize: CGSize) -> [Page] {
        // 末尾的换行/空白不产生可读内容：Core Text 会给它们单独切出一页，
        // 屏幕上就是「原本 5 页显示 6 页」的空白页。按可见文本末尾收口。
        let ns = attributed.string as NSString
        var total = ns.length
        let whitespace = CharacterSet.whitespacesAndNewlines
        while total > 0 {
            let unit = ns.character(at: total - 1)
            guard let scalar = Unicode.Scalar(unit), whitespace.contains(scalar) else { break }
            total -= 1
        }
        guard textSize.width > 1, textSize.height > 1 else {
            pages = []
            return pages
        }
        // A chapter of nothing but whitespace/newlines trims to zero here,
        // and an empty page list leaves the container at 0 pages — every turn
        // is then gated on `visiblePageCount > 0` and the reader is stuck in
        // the chapter. One blank page keeps the turn out of it.
        guard total > 0 else {
            pages = [Page(range: NSRange(location: 0, length: attributed.length))]
            return pages
        }
        // The key has to cover everything that changes line breaking: a
        // chapter that renders at the same length and size but with a
        // different paragraph style would otherwise keep the old framesetter
        // and page the new text with the old metrics.
        let key = "\(attributed.length)|\(textSize.width)x\(textSize.height)"
            + "|\(Self.layoutFingerprint(attributed))"
        if key != cachedKey {
            cachedFramesetter = CTFramesetterCreateWithAttributedString(
                attributed as CFAttributedString
            )
            cachedKey = key
        }
        guard let framesetter = cachedFramesetter else { return [] }
        let path = CGPath(rect: CGRect(origin: .zero, size: textSize), transform: nil)

        var result: [Page] = []
        var location = 0
        while location < total {
            let remaining = CFRange(location: location, length: total - location)
            let frame = CTFramesetterCreateFrame(framesetter, remaining, path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            let step = visible.length > 0 ? min(visible.length, total - location) : 1
            result.append(Page(range: NSRange(location: location, length: step)))
            location += step
        }
        pages = result
        return result
    }

    /// A cheap digest of the attributes that affect line breaking. Enumerating
    /// font/paragraph traits over a whole chapter on every call would cost as
    /// much as re-cutting it, so only the runs' distinct attribute dictionaries
    /// are folded in, sampled at their boundaries.
    private static func layoutFingerprint(_ attributed: NSAttributedString) -> String {
        var parts: [String] = []
        let length = attributed.length
        var index = 0
        var guardCount = 0
        while index < length, guardCount < 512 {
            guardCount += 1
            var range = NSRange()
            let attrs = attributed.attributes(at: index, effectiveRange: &range)
            let font = attrs[.font] as? UIFont
            let paragraph = attrs[.paragraphStyle] as? NSParagraphStyle
            parts.append(
                "\(font?.fontName ?? "-")\(Int(font?.pointSize ?? 0))"
                    + "/\(paragraph.map { Int($0.lineSpacing * 10) } ?? 0)"
                    + "/\(paragraph.map { Int($0.paragraphSpacing * 10) } ?? 0)"
                    + "/\(attrs[.kern] as? CGFloat ?? 0)"
                    + "/\(paragraph.map { Int($0.firstLineHeadIndent * 10) } ?? 0)"
            )
            index = max(range.location + range.length, index + 1)
        }
        return parts.joined(separator: ",")
    }
}

/// 邻章页表的出处：页源在章界向它要相邻章的页表。只有临近章界时才会
/// 备好，没备好就是 nil——页源自己只负责取页，不做排版。
@MainActor
protocol JingyeNeighbourChapterProviding: AnyObject {
    /// step = +1 下一章 / -1 上一章：相对当前章的相邻页表。
    func neighbourChapter(step: Int) -> (chapterIndex: Int, source: JingyeTextPagedView)?
}

/// The whole text reader: a system pager whose pages are hand-drawn Core Text.
@MainActor
final class JingyeTextPagedView: UIView, JingyePageProviding {

    /// 这一张页表属于哪一章。邻章页表由容器预排好后贴上来；换章落地时靠它
    /// 和页表对象身份认页的来处——两张页表的页号会撞。
    var chapterIndex: Int = -1
    /// 这一章正文在整本书里的 UTF-16 起点。高亮是整书坐标，页切割是章内
    /// 坐标，两者靠这一个数换算（章内 = 整书 − 起点）。
    var chapterGlobalStartUTF16: Int = 0
    /// 这一章正文的 UTF-16 长度。页切割取的是章内区间，所以整书高亮要先按
    /// [起点, 起点+长度) 裁到本章，再减起点落到页上。
    var chapterLengthUTF16: Int = 0
    /// 邻章页表的出处（由桥接控制器实现）。
    weak var neighbourProvider: JingyeNeighbourChapterProviding?

    /// Replaced when the reader changes typeface, size, spacing or margins:
    /// the cut pages are a function of both, so a new input forces a re-cut.
    private(set) var attributed: NSAttributedString
    private(set) var config: TXTViewConfig
    private let paginator = JingyeTextPaginator()
    private var textSize: CGSize = .zero
    private var pageCache: [Int: JingyeTextPageController] = [:]

    var onPageCount: ((Int) -> Void)?

    /// The temporary search/navigation highlight, in WHOLE-DOCUMENT UTF-16
    /// offsets. Each page intersects it with its own slice, so a hit that
    /// straddles a page break lights up on both pages it touches.
    var highlightRange: NSRange? {
        didSet {
            guard highlightRange != oldValue else { return }
            for (index, page) in pageCache {
                applyHighlight(to: page, at: index)
            }
        }
    }

    /// Clips the document-wide highlight onto one page's canvas.
    private func applyHighlight(to page: JingyeTextPageController, at index: Int) {
        guard let canvas = page.canvas,
              let documentRange = highlightRange,
              documentRange.length > 0,
              index >= 0, index < paginator.pages.count
        else {
            page.canvas?.searchHighlightRange = nil
            return
        }
        // 高亮是整书坐标，页区间是章内坐标：先按本章在书里的区间裁一刀，
        // 再减章起点落到章内。邻章页表也是同一个换算（容器把它的章起点与
        // 章长一起交给它），否则换章到手的那一页要么不亮，要么亮在错字上。
        let chapterRange = NSRange(location: chapterGlobalStartUTF16, length: chapterLengthUTF16)
        let overlap = NSIntersectionRange(
            NSIntersectionRange(chapterRange, documentRange),
            NSRange(
                location: paginator.pages[index].range.location + chapterGlobalStartUTF16,
                length: paginator.pages[index].range.length
            )
        )
        guard overlap.length > 0 else {
            page.canvas?.searchHighlightRange = nil
            return
        }
        page.canvas?.searchHighlightRange = NSRange(
            location: overlap.location - chapterGlobalStartUTF16 - paginator.pages[index].range.location,
            length: overlap.length
        )
    }

    /// Top of the first line, measured from the SCREEN edge — constant, per the
    /// reader's requirement, and independent of chrome visibility.
    var topInset: CGFloat { ReaderTextMetrics.firstLineTop }
    /// 两行空白再加 home 指示条：正文最后一行不贴屏幕下缘（用户要求）。
    var bottomInset: CGFloat {
        let lineHeight = UIFont.systemFont(ofSize: config.fontSize).lineHeight + config.lineSpacing
        let homeBar = window?.safeAreaInsets.bottom ?? 34
        return max(ReaderBottomChrome.textBottomReserve, lineHeight * 2 + homeBar)
    }
    var sideInset: CGFloat { config.pageMargin }

    init(attributed: NSAttributedString, config: TXTViewConfig) {
        self.attributed = attributed
        self.config = config
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    var pageCount: Int { paginator.pages.count }
    var pageBackground: UIColor { config.backgroundColor }

    /// The page holding a document-wide UTF-16 offset. This is how the rest of
    /// the reader asks "which page am I on": the visible pages are cut here,
    /// so a page NUMBER from any other paginator means nothing to them.
    func pageIndex(forDocumentOffset offset: Int) -> Int {
        guard !paginator.pages.isEmpty else { return 0 }
        for (index, page) in paginator.pages.enumerated() {
            let range = page.range
            if offset < range.location + range.length { return index }
        }
        return paginator.pages.count - 1
    }

    /// First UTF-16 offset of a page, in document coordinates.
    func documentOffset(forPage index: Int) -> Int? {
        guard index >= 0, index < paginator.pages.count else { return nil }
        return paginator.pages[index].range.location
    }

    /// Cheap identity test for "is this the same chapter I already cut?".
    /// Length plus a prefix/suffix sample: an attributed-string hash over a
    /// whole chapter on every SwiftUI update would cost more than the reflow.
    func holdsSameText(_ other: NSAttributedString) -> Bool {
        let mine = attributed.string as NSString
        let theirs = other.string as NSString
        guard mine.length == theirs.length else { return false }
        let head = min(mine.length, 256)
        guard mine.substring(to: head) == theirs.substring(to: head) else { return false }
        let tail = min(mine.length, 256)
        guard mine.substring(from: mine.length - tail) == theirs.substring(from: theirs.length - tail) else {
            return false
        }
        return mine.isEqual(to: theirs as String)
    }

    /// Keeps only the pages around `index` alive. The reference's host kept a
    /// five-page window; without one, every page ever visited kept its Core
    /// Text canvas alive for the length of the reading session.
    func evictPages(keeping index: Int) {
        guard pageCache.count > 5 else { return }
        pageCache = pageCache.filter { abs($0.key - index) <= 2 }
    }

    /// Repaints for a theme or colour change. Nothing is re-cut: the page
    /// breaks are a function of type metrics and box size, and a colour has
    /// no say in where a line ends. The pages on screen are re-painted in
    /// place, and the ones cut later pick the new colour up from `config`.
    func applyColors(_ config: TXTViewConfig) {
        guard config.textColor != self.config.textColor
            || config.backgroundColor != self.config.backgroundColor
            || config.accentColor != self.config.accentColor
        else { return }
        // Only the three colours are taken over. Copying the whole config here
        // would file away layout values this path never applied — the pages
        // are not re-cut on a repaint — and the next `relayout` only looks at
        // the box size, so those values would sit in `config` while the page
        // breaks still came from the old ones.
        self.config.textColor = config.textColor
        self.config.backgroundColor = config.backgroundColor
        self.config.accentColor = config.accentColor
        for page in pageCache.values {
            page.view.backgroundColor = config.backgroundColor
            guard let canvas = page.canvas else { continue }
            canvas.backgroundColor = config.backgroundColor
            canvas.setNeedsDisplay()
        }
    }

    /// Re-cuts the pages for a new sheet size. Called from the host's layout
    /// pass; the page list is replaced in place so the current page survives.
    /// Installs new inputs. Cached pages are cut with the old ones, so they go.
    func apply(text: NSAttributedString, config: TXTViewConfig) {
        attributed = text
        self.config = config
        // Detach before dropping the map: the pager may still be showing one
        // of these pages, and a page whose view was released under it paints
        // nothing.
        for page in pageCache.values { page.view.removeFromSuperview() }
        pageCache.removeAll()
        // `relayout` only re-cuts when the box changed; a new typeface at the
        // same size would otherwise keep the old page breaks forever.
        textSize = .zero
    }

    func relayout(size: CGSize) {
        let text = CGSize(
            width: max(size.width - sideInset * 2, 1),
            height: max(size.height - topInset - bottomInset, 1)
        )
        let skipped = !(text.width > 1 && text.height > 1 && text != textSize)
        DiagLog.write("jingye cut text=\(Int(text.width))x\(Int(text.height)) was=\(Int(textSize.width))x\(Int(textSize.height)) skip=\(skipped)")
        guard !skipped else { return }
        textSize = text
        pageCache.removeAll()
        paginator.paginate(attributed: attributed, textSize: text)
        onPageCount?(paginator.pages.count)
    }

    /// The page's slice of the chapter. A page that starts mid-paragraph
    /// carries the paragraph's first-line indent attribute, and the page's
    /// canvas lays that slice out as if it were a whole string — so every
    /// page began with a fresh two-character indent on top of a continuation
    /// line, and the shortened first line could push a line off the bottom.
    /// Drop the indent on the leading partial paragraph only.
    private func slice(from range: NSRange) -> NSAttributedString {
        let text = attributed.attributedSubstring(from: range)
        guard range.location > 0, text.length > 0 else { return text }
        let ns = attributed.string as NSString
        // A page starting on a newline begins with a real paragraph.
        guard ns.character(at: range.location - 1) != 10 else { return text }
        let mutable = NSMutableAttributedString(attributedString: text)
        let pageText = text.string as NSString
        let firstLineEnd = pageText.range(of: "\n")
        let length = firstLineEnd.location == NSNotFound ? text.length : firstLineEnd.location
        guard length > 0 else { return text }
        mutable.enumerateAttribute(
            .paragraphStyle,
            in: NSRange(location: 0, length: length),
            options: []
        ) { value, run, _ in
            guard let style = value as? NSParagraphStyle,
                  style.firstLineHeadIndent != 0 else { return }
            let copy = NSMutableParagraphStyle()
            copy.setParagraphStyle(style)
            copy.firstLineHeadIndent = 0
            copy.paragraphSpacingBefore = 0
            // The attribute run usually covers the whole paragraph, not just
            // the part on this page. Writing it back whole would strip the
            // indent from the next real paragraph too, which starts further
            // down the same page.
            mutable.addAttribute(
                .paragraphStyle,
                value: copy,
                range: NSIntersectionRange(run, NSRange(location: 0, length: length))
            )
        }
        return mutable
    }

    func makePage(at index: Int) -> UIViewController? {
        guard index >= 0, index < paginator.pages.count else { return nil }
        if let cached = pageCache[index] { return cached }
        let page = JingyeTextPageController(index: index)
        page.view.backgroundColor = config.backgroundColor
        let frame = CGRect(origin: .zero, size: bounds.size)
        let canvas = CoreTextPageView(frame: frame)
        canvas.backgroundColor = config.backgroundColor
        canvas.isOpaque = true
        let range = paginator.pages[index].range
        canvas.attributedText = slice(from: range)
        canvas.applyPageInsets(UIEdgeInsets(
            top: topInset, left: sideInset, bottom: bottomInset, right: sideInset
        ))
        page.view.addSubview(canvas)
        page.attach(canvas: canvas)
        page.owner = self
        page.pageCharacterOffset = range.location
        page.pageTextForSelection = canvas.attributedText?.string
        pageCache[index] = page
        applyHighlight(to: page, at: index)
        // A long chapter must not keep every visited page's canvas alive.
        evictPages(keeping: index)
        return page
    }

    /// 章界邻页：step = +1 下一章首屏 / -1 上一章末屏。没备好返回 nil，
    /// 系统那一笔手势自己停住，不会翻出空白页。
    func makeNeighbourPage(step: Int) -> UIViewController? {
        guard step != 0,
              let neighbour = neighbourProvider?.neighbourChapter(step: step)
        else { return nil }
        let index = step > 0 ? 0 : neighbour.source.pageCount - 1
        guard index >= 0 else { return nil }
        return neighbour.source.makePage(at: index)
    }

    /// 页表被换下（换章接管了新页表）：还留着的旧章页面从视图里摘走、
    /// 缓存清空，别让旧页在 pager 或视图树里留尸。
    func releasePageControllers() {
        for page in pageCache.values {
            page.owner = nil
            page.view.removeFromSuperview()
            page.removeFromParent()
        }
        pageCache.removeAll()
    }
}

@MainActor
final class JingyeTextPageController: JingyePageController, JingyeSelectablePageProviding,
    JingyeChapterPageIdentifying {
    /// The page's own snapshot state, so the back face of a curl is the page
    /// the reader is looking at rather than a fresh render of the same range.
    let snapshot = JingyePageSnapshot()
    /// The Core Text canvas, once it is built.
    private(set) weak var canvas: CoreTextPageView?
    /// 造出这张页的页表。换章落地时按它认页的来处：两张页表的页号会撞。
    /// 强引用：一张页还在 pager 里时，它的页表不能被先放掉（页表退场时由
    /// `releasePageControllers` 把这里清零，不成环）。
    var owner: JingyeTextPagedView?
    var pageCharacterOffset: Int?
    var pageTextForSelection: String?

    var selectableView: SelectablePageView? { canvas }
    var pageSourceOwner: JingyePageProviding? { owner }

    func attach(canvas: CoreTextPageView) {
        self.canvas = canvas
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        snapshot.beginAppearance()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        snapshot.endAppearance()
        snapshot.requestSnapshot(of: view)
    }
}

#endif
