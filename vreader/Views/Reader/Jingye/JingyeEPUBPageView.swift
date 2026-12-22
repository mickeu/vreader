// Purpose: one page of an EPUB, as a REAL view the system page controller can
// curl. Each page owns its own web view, parked on its own column.
//
// Why not share one web view per chapter: the shared-web-view shape showed the
// chapter through a clipped window and had to photograph it before a curl, or
// the out-of-process surface was not ready on every frame and the page peeled
// back blank. A page with its own web view IS the page — the system curls the
// same surface it renders, so there is nothing to photograph and nothing to go
// stale.
//
// The column geometry is the reference reader's: the chapter is laid out as N
// band-wide columns and page i scrolls to i * pageWidth.

#if canImport(UIKit)
import UIKit
import WebKit

/// Column layout shared by every page of a chapter.
struct EPUBColumnGeometry: Equatable {
    /// Reading-band width in points — the one number every column is cut to.
    var pageWidth: CGFloat
    /// Reading-band height in points.
    var pageHeight: CGFloat
    /// First-line offset, measured from the top of the page. Fixed at
    /// `ReaderTextMetrics.firstLineTop`, per the reader's requirement.
    var topInset: CGFloat
    var bottomInset: CGFloat
    var sideInset: CGFloat

    var isMeasurable: Bool { pageWidth > 1 && pageHeight > 1 }
}

/// Result of one pagination pass, carried from the WKWebView callback (which
/// is not main-actor isolated) to the page on the main actor.
enum JingyeLayoutOutcome: Sendable {
    case pages(Int, aligned: Bool)
    case failed(String)
}

/// 长按命中的一个词：文本、文档里的 DOM 路径锚点，以及本页上的矩形。
/// 锚点用 `EPUBSerializedRange`（与 EPUB 高亮同一套 XPath），后续高亮/笔记能
/// 直接落库。
struct JingyeEPUBWordSelection: Sendable {
    let text: String
    let range: EPUBSerializedRange
    let rect: CGRect
}

/// 分页 EPUB 一页要画的一条高亮：记录 ID、DOM 路径范围、颜色名。
/// 与滚动 EPUB 的 `EPUBHighlightBridge` 同一套 JS（CSS Highlight API）。
struct JingyeEPUBHighlight: Sendable, Equatable {
    let id: String
    let range: EPUBSerializedRange
    let color: String
}

/// 保证 continuation 只 resume 一次（超时与回调竞速）。
private final class JingyeResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func run(_ body: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        if done { return }
        done = true
        body()
    }
}

/// 一个 TOC 条目在页内标题脚本里只需要标题与 fragment 两个字段
/// （依据：规格 §5.3 / cstring 0x1009b4020，清单项 16）。
struct JingyeEPUBHeadingEntry: Sendable, Equatable {
    let title: String
    let fragment: String?
}

/// One page: a private web view clipped to the reading band and scrolled to its
/// own column.
@MainActor
final class JingyeEPUBPageView: UIView {

    private let chapterURL: URL
    private let readRoot: URL
    private let css: String
    let pageIndex: Int
    private let web: WKWebView
    /// The document is in the web view. Columns cannot be re-cut before it is.
    private var loadedDocument = false
    private var geometry: EPUBColumnGeometry
    private var loaded = false
    private var reportedPages: Int = 0

    /// The chapter's page count once it is known. Fires on every page, because
    /// a chapter that laid out for an earlier page never reports again.
    var onPageCount: ((Int) -> Void)?

    /// 本章要画的高亮（记录 ID + DOM 路径 + 颜色）。文档没加载完就只记下来，
    /// `didFinish` 后统一注入。
    var highlights: [JingyeEPUBHighlight] = [] {
        didSet {
            guard highlights != oldValue else { return }
            applyHighlights()
        }
    }

    /// 先清掉页面里的旧高亮再按当前集合重画：删除一条时只重画存活的那几条，
    /// 不依赖逐条 remove 的时序。
    private func applyHighlights() {
        guard !stopped, loadedDocument else { return }
        let clear = EPUBHighlightBridge.clearAllHighlightsJS
        let restore = EPUBHighlightBridge.restoreHighlightsJS(
            highlights: highlights.map { (id: $0.id, range: $0.range, color: $0.color) }
        )
        web.evaluateJavaScript(clear)
        if !restore.isEmpty {
            web.evaluateJavaScript(restore)
        }
    }

    init(
        chapterURL: URL,
        readRoot: URL,
        css: String,
        pageIndex: Int,
        geometry: EPUBColumnGeometry,
        pageBackground: UIColor
    ) {
        self.chapterURL = chapterURL
        self.readRoot = readRoot
        self.css = css
        self.pageIndex = pageIndex
        self.geometry = geometry
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        // Without a viewport meta WebKit lays the page out in its 980px
        // fallback viewport and zooms the whole sheet down — three narrow
        // columns of tiny text instead of one page. Pin it to the device
        // width before the column stylesheet is measured.
        config.userContentController.addUserScript(WKUserScript(
            source: """
            (function () {
              var m = document.querySelector('meta[name="viewport"]');
              if (!m) {
                m = document.createElement('meta');
                m.setAttribute('name', 'viewport');
                (document.head || document.documentElement).appendChild(m);
              }
              // Unconditional: an EPUB that ships its own fixed-pixel
              // viewport (width=800) would otherwise lay out at 800px and the
              // pagination pass would refuse to cut (innerWidth never matches
              // the UIKit band).
              m.setAttribute('content', 'width=device-width, initial-scale=1');
            })();
            """,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))
        // 高亮 JS：与滚动 EPUB 同一套 `__vreader_createHighlight`（CSS Highlight
        // API）。分页页每页一个独立文档，所以每页各注入一份。
        config.userContentController.addUserScript(WKUserScript(
            source: EPUBHighlightBridge.highlightAPIJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))
        self.web = WKWebView(frame: .zero, configuration: config)
        super.init(frame: .zero)
        // Opaque: the curl renders the turning leaf as a half-transparent
        // mirror, and a clear page let the text on the back bleed through.
        backgroundColor = pageBackground
        isOpaque = true
        clipsToBounds = true
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        // Hide the raw document until its columns are cut: WebKit paints the
        // chapter in default styles (one long line at the device width) before
        // the pagination sheet lands, and that reflow from unstyled text to the
        // page layout is the shrink-and-flash on every turn. The paper colour
        // is the page's own background, so a hidden web view is a blank page.
        // 用 alpha=0 而不是 isHidden=true：隐藏的 WKWebView 会被 WebKit 节流
        // setTimeout/rAF（每个 50ms 等待放大到秒级），分页链永远跑不完；
        // isHidden=false + alpha=0 仍不显示未排版文档，但计时器正常跑。
        web.isHidden = false
        web.alpha = 0
        armRevealFallback()
        addSubview(web)
        // The page is paged by the CSS columns and by `scrollTo`, never by the
        // web view's own scroll: leaving its pan enabled let the web view take
        // every swipe, so the curl had nothing to follow.
        webViewGestureShouldYield()
        load()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Geometry

    func applyPageInsets(_ insets: UIEdgeInsets) {
        var next = geometry
        next.topInset = insets.top
        next.bottomInset = insets.bottom
        next.sideInset = insets.left
        // The full sheet. The insets are handed to the CSS as padding and are
        // NOT taken out here: doing both narrowed the text by two side margins
        // and pushed it down by two top insets.
        if bounds.width > 1 { next.pageWidth = max(bounds.width, 1) }
        if bounds.height > 1 { next.pageHeight = max(bounds.height, 1) }
        guard next != geometry else { return }
        geometry = next
        // The CSS carries the insets as padding, so a change here re-cuts the
        // columns even though the view's own bounds did not move — the
        // bottom bar coming up is exactly that case.
        refreshColumns()
        setNeedsLayout()
    }

    /// The reading band this page lays its web view into, in the page's own
    /// coordinates. Setting it also re-derives the column geometry: the CSS
    /// column width comes from `geometry`, so an inset that only moved the web
    /// view frame would leave the columns cut for the wrong box.
    var insets: UIEdgeInsets = .zero {
        didSet {
            guard insets != oldValue else { return }
            applyPageInsets(insets)
            setNeedsLayout()
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            // 预取页离屏时 WebKit 会把 setTimeout 节流到秒级，分页链必然超时；
            // 进窗口后再真正起链。若 8s 兜底在离屏期间已到期被吞掉（页面还在
            // alpha=0），进窗时必须重挂，否则分页链再卡住就是永久空白页。
            if web.alpha == 0 { armRevealFallback() }
            retryLoadOrReveal()
            refreshColumns()
        } else {
            layoutTask?.cancel()
            layoutTask = nil
            layoutToken &+= 1
            revealWorkItem?.cancel()
            revealWorkItem = nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        // The page's size is only known here (it is laid out after init), so
        // the column geometry is derived on every pass rather than once.
        // One place decides the geometry: the CSS. The web view fills the
        // page and the stylesheet insets the text, so the column step the
        // scroll arithmetic uses is the same width the layout produced.
        // Insets applied here as well doubled the side margin and made
        // every measured page count disagree with what was on screen.
        var sized = geometry
        sized.pageWidth = max(bounds.width, 1)
        sized.pageHeight = max(bounds.height, 1)
        if sized != geometry {
            geometry = sized
            refreshColumns()
        }
        // WebKit keeps adding and re-enabling its own recognisers as the page
        // enters the window, finishes loading and recovers its process. One
        // pass at init and one at didFinish is not enough: the swipe lost the
        // curl again whenever a later one appeared.
        // Every pass, not once: WebKit keeps adding and re-enabling recognisers
        // as the page enters the window, finishes loading and recovers its
        // process. One pass at init lost the curl again whenever a late one
        // appeared. The walk is a handful of subviews, cheap per layout.
        webViewGestureShouldYield()
        guard bounds.width > 1, bounds.height > 1 else { return }
        // A column is exactly the page. The web view is not wider than one
        // column here: the page IS one column, and scrolling inside it selects
        // the column — the same shape as `scrollTo(page * pageWidth)`.
        //
        // The column update itself belongs to the size-change branch above:
        // re-injecting the stylesheet and re-scrolling on every layout pass
        // made the page fight its own layout.
        if web.frame != bounds { web.frame = bounds }
    }

    // MARK: - Loading

    private func load() {
        guard !loaded else { return }
        loaded = true
        loadFailed = false
        web.loadFileURL(chapterURL, allowingReadAccessTo: readRoot)
    }

    /// 加载失败收起：本地文件失败多因进程被杀/短暂不可读，进窗后重试一次；
    /// 再败就露出页面背景，避免 alpha 永远停在 0 的空白页。
    private func handleLoadFailure(_ error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        loadFailed = true
        DiagLog.write("epub page ch=\(pageIndex) load failed \(ns.code)")
        if window != nil { retryLoadOrReveal() }
    }

    private func retryLoadOrReveal() {
        guard loadFailed, !loadedDocument else { return }
        if loadRetryCount < 1 {
            loadRetryCount += 1
            loadFailed = false
            loaded = false
            load()
        } else {
            revealWeb()
        }
    }

    /// How far into the chapter this page's first column starts, as a 0…1
    /// character fraction. Page numbers are useless as an anchor: re-cutting
    /// the columns changes how many a chapter has, so "page 1 of 2" lands
    /// mid-chapter once the same chapter is 3 pages. This survives a reflow.
    ///
    /// Walks the text with a `Range`, so a node that spans a column boundary
    /// is measured character by character rather than being counted whole.
    /// Reports the chapter-relative progress of the first character on this
    /// page, or nil when the page has not laid out yet (a zero-size page must
    /// not be read as "at the very start of the chapter").
    func chapterOffset(_ completion: @escaping (Double?) -> Void) {
        guard geometry.isMeasurable else { completion(nil); return }
        let probe = """
        (function () {
          var root = document.body;
          if (!root) { return 0; }
          var total = (root.textContent || '').length;
          if (!total) { return 0; }
          // Column starts are side + n * pageWidth: the reference's column
          // width (pageWidth - 2*side) and gap (2*side) put every column
          // START exactly pageWidth after the previous one.
          var edge = \(geometry.sideInset) + \(pageIndex) * \(geometry.pageWidth);
          var walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
          var seen = 0, node;
          while ((node = walker.nextNode())) {
            var text = node.nodeValue || '';
            if (!text.length) { continue; }
            var range = document.createRange();
            range.selectNodeContents(node);
            var rect = range.getBoundingClientRect();
            // Whole node ends before the column starts: skip it in one step.
            if (rect.right + window.scrollX <= edge) { seen += text.length; continue; }
            // Whole node starts after it: the column began inside the gap.
            if (rect.left + window.scrollX >= edge) { return seen / total; }
            // Spans the edge: find the first character past it.
            var lo = 0, hi = text.length;
            while (lo < hi) {
              var mid = (lo + hi) >> 1;
              var r = document.createRange();
              r.setStart(node, mid);
              r.setEnd(node, mid + 1);
              var b = r.getBoundingClientRect();
              if (b.right + window.scrollX <= edge) { lo = mid + 1; } else { hi = mid; }
            }
            return (seen + lo) / total;
          }
          return 1;
        })();
        """
        web.evaluateJavaScript(probe) { value, _ in
            completion((value as? NSNumber)?.doubleValue)
        }
    }

    // MARK: - 长按选词

    /// 长按落点（本页坐标）换成 WebKit 里的那一个词：选中它（供拖动扩选）并交出
    /// 文本、DOM 路径锚点与页面矩形。WebKit 只能异步取词，所以走回调。
    func selectWord(
        at point: CGPoint,
        completion: @escaping (JingyeEPUBWordSelection?) -> Void
    ) {
        guard !stopped, loadedDocument else {
            completion(nil)
            return
        }
        web.becomeFirstResponder()
        web.callAsyncJavaScript(
            Self.wordSelectionScript,
            arguments: ["x": Double(point.x), "y": Double(point.y)],
            in: nil,
            in: .page
        ) { result in
            let hit: JingyeEPUBWordSelection?
            if case .success(let value) = result,
               let dict = value as? [String: Any],
               let text = dict["text"] as? String, !text.isEmpty,
               let startPath = dict["startPath"] as? String,
               let endPath = dict["endPath"] as? String,
               let startOffset = (dict["startOffset"] as? NSNumber)?.intValue,
               let endOffset = (dict["endOffset"] as? NSNumber)?.intValue {
                hit = JingyeEPUBWordSelection(
                    text: text,
                    range: EPUBSerializedRange(
                        startContainerPath: startPath,
                        startOffset: startOffset,
                        endContainerPath: endPath,
                        endOffset: endOffset
                    ),
                    rect: CGRect(
                        x: (dict["rectX"] as? NSNumber)?.doubleValue ?? 0,
                        y: (dict["rectY"] as? NSNumber)?.doubleValue ?? 0,
                        width: (dict["rectWidth"] as? NSNumber)?.doubleValue ?? 0,
                        height: (dict["rectHeight"] as? NSNumber)?.doubleValue ?? 0
                    )
                )
            } else {
                hit = nil
            }
            Task { @MainActor in completion(hit) }
        }
    }

    /// 落点 → 词。XPath 序列化与 `EPUBHighlightJS.selectionTrackingJS` 的
    /// `getXPath` 同一套（跳过多语言装饰节点），这样同一个锚点也能被
    /// `EPUBHighlightBridge` 的 restore JS 还原。
    private static let wordSelectionScript = """
    if (!document.body) { return null; }
    function isDecoration(node) {
        return node && node.nodeType === 1 && node.hasAttribute
            && node.hasAttribute('data-vreader-decoration');
    }
    function getXPath(node) {
        if (!node || node.nodeType === 9) { return ''; }
        if (node.nodeType === 3) {
            var parent = node.parentNode;
            if (!parent) { return ''; }
            var textIndex = 0;
            for (var i = 0; i < parent.childNodes.length; i++) {
                var n = parent.childNodes[i];
                if (isDecoration(n)) continue;
                if (n === node) break;
                if (n.nodeType === 3) textIndex++;
            }
            return getXPath(parent) + '/text()[' + (textIndex + 1) + ']';
        }
        if (node.nodeType === 1) {
            var parentEl = node.parentNode;
            if (!parentEl) { return '/' + node.tagName.toLowerCase(); }
            var sameTag = [];
            for (var j = 0; j < parentEl.childNodes.length; j++) {
                var sibling = parentEl.childNodes[j];
                if (isDecoration(sibling)) continue;
                if (sibling.nodeType === 1 && sibling.tagName === node.tagName) {
                    sameTag.push(sibling);
                }
            }
            var index = sameTag.indexOf(node) + 1;
            var tagName = node.tagName.toLowerCase();
            if (sameTag.length > 1) {
                return getXPath(parentEl) + '/' + tagName + '[' + index + ']';
            }
            return getXPath(parentEl) + '/' + tagName;
        }
        return '';
    }
    var caretRange = null;
    if (document.caretRangeFromPoint) {
        caretRange = document.caretRangeFromPoint(x, y);
    } else if (document.caretPositionFromPoint) {
        var pos = document.caretPositionFromPoint(x, y);
        if (pos) {
            caretRange = document.createRange();
            caretRange.setStart(pos.offsetNode, pos.offset);
            caretRange.collapse(true);
        }
    }
    if (!caretRange) { return null; }
    var node = caretRange.startContainer;
    if (!node || node.nodeType !== 3) { return null; }
    var text = node.nodeValue || '';
    if (!text.length) { return null; }
    var off = Math.min(Math.max(caretRange.startOffset, 0), text.length - 1);
    var start = off;
    var end = off + 1;
    try {
        var segmenter = new Intl.Segmenter(undefined, { granularity: 'word' });
        for (var part of segmenter.segment(text)) {
            if (part.index <= off && off < part.index + part.segment.length) {
                start = part.index;
                end = part.index + part.segment.length;
                break;
            }
        }
    } catch (err) {
        // 没有 Intl.Segmenter 时退成一个字。
    }
    while (start < end && /\\s/.test(text.charAt(start))) { start++; }
    while (end > start && /\\s/.test(text.charAt(end - 1))) { end--; }
    if (end <= start) { return null; }
    var wordRange = document.createRange();
    wordRange.setStart(node, start);
    wordRange.setEnd(node, end);
    var selection = window.getSelection();
    if (selection) {
        selection.removeAllRanges();
        selection.addRange(wordRange);
    }
    var rect = wordRange.getBoundingClientRect();
    return {
        text: text.slice(start, end),
        startPath: getXPath(node),
        startOffset: start,
        endPath: getXPath(node),
        endOffset: end,
        rectX: rect.x,
        rectY: rect.y,
        rectWidth: rect.width,
        rectHeight: rect.height
    };
    """

    // MARK: - Pagination (the reference's EPUBPagingController pass)

    /// Re-cuts the columns for the current geometry, parks on this page, and
    /// measures the chapter — 按参考 App 的独立脚本串起来（清单项 11–14，
    /// 规格 §3.2–3.4）：
    ///
    ///   1. `0x1009b5630`（原文）：等 viewport 稳定（最多 40×50ms，差 <1），
    ///      写 `window.jingyeEPUBPageWidth`，注入多栏 CSS（column-width =
    ///      pageWidth − 2×side、column-gap = 2×side、column-fill:auto、body
    ///      定高、html overflow:hidden、pageTop/ pageBottom 缺省 32/12）。
    ///   2. `0x1009af7c0`（原文）：双 rAF。
    ///   3. `0x1009b6500`（原文）：先等 30ms，按可见文本/媒体 ink 算
    ///      `count = max(1, ceil((contentRight-1)/pageWidth))`，1px 隐藏 extent
    ///      放 `count*pageWidth - 1`（防末页被 clamp）。
    ///   4. `0x1009b3950`（原文）：`scrollTo(page*pageWidth, 0)`，generation
    ///      取消协议 + 40 次（视口不稳 50ms / 滚动后 30ms），误差 <1 返回
    ///      true，耗尽抛 `EPUB page viewport is not aligned`。
    ///
    /// Called whenever the box changes (size, insets) and when the document
    /// finishes loading — the doc may finish before the first layout, so this
    /// is also the place that catches up once `geometry` becomes usable.
    private func refreshColumns() {
        guard !stopped, window != nil, geometry.isMeasurable, loadedDocument else { return }
        layoutToken &+= 1
        let token = layoutToken
        // 新布局抢占旧对齐循环（依据：清单项 12/13，参考 cstring 0x1009b3950
        // 的 window.jingyeViewportAlignment = generation 取消协议）。
        renderGeneration &+= 1
        let generation = renderGeneration
        let viewportWidth = Double(geometry.pageWidth)
        let viewportHeight = Double(geometry.pageHeight)
        let topPadding = Double(geometry.topInset)
        let bottomPadding = Double(geometry.bottomInset)
        let sidePadding = Double(geometry.sideInset)
        let page = pageIndex
        let themeCSS = css
        layoutTask?.cancel()
        // 不等待旧链：旧链的 JS 循环按 generation 门立即退栈，等待旧链只会
        // 让翻页后的新页在 alpha=0 下被旧链拖住（日志里每页停顿/超时）。
        let task = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, !self.stopped,
                  self.layoutToken == token else { return }
            // 注意：0x1009b5630 脚本自己声明 `const pageWidth`，参数里再给
            // pageWidth 会被 callAsyncJavaScript 注入成重复声明 → SyntaxError
            // （设备日志：Cannot declare a const variable twice: 'pageWidth'）。
            // pageWidth 只给 0x1009b6500 计页脚本用。
            let arguments: [String: Any] = [
                "viewportWidth": viewportWidth,
                "viewportHeight": viewportHeight,
                "topPadding": topPadding,
                "bottomPadding": bottomPadding,
                "sidePadding": sidePadding,
                "page": page,
                "generation": generation,
                "themeCSS": themeCSS
            ]
            let countArguments = arguments.merging(["pageWidth": viewportWidth]) { _, new in new }
            do {
                // 项 11 / 规格 §3.2：0x1009b5630 原文，viewport 等待 + 写
                // window.jingyeEPUBPageWidth + 多栏 CSS。
                try await self.runScriptVoid(Self.paginationCSSScript, arguments: arguments, timeout: 8)
                guard !Task.isCancelled, !self.stopped, self.layoutToken == token else { return }
                // 本 App 主题表 + 首段标记；排在分页表之前，不改参考 CSS 内容。
                try await self.runScriptVoid(Self.themeScript, arguments: arguments)
                guard !Task.isCancelled, !self.stopped, self.layoutToken == token else { return }
                // 项 13 / 规格 A3：0x1009af7c0 双 rAF。
                try await self.runScriptVoid(Self.doubleFrameScript, arguments: [:])
                guard !Task.isCancelled, !self.stopped, self.layoutToken == token else { return }
                // 项 14 / 规格 §2.3：0x1009b6500 原文，先等 30ms，可见 ink
                // 计页，1×1 extent 放 count*pageWidth-1。
                let count = try await self.runScriptInt(Self.countPagesScript, arguments: countArguments)
                guard !Task.isCancelled, !self.stopped, self.layoutToken == token else { return }
                // 计页脚本已重建 extent（防末页 scrollTo 被 clamp）。这里就滚到
                // 本页列并显字，不等 align 的 40 轮循环；隐藏页定时器被节流到
                // 秒级时，等完整链就是每翻一页先空白一段的原因。
                self.web.evaluateJavaScript(
                    "scrollTo(\(page) * (window.jingyeEPUBPageWidth || innerWidth), 0);",
                    completionHandler: nil
                )
                self.revealWeb()
                // 项 12 / 规格 §3.3：0x1009b3950 原文，scrollTo(page ×
                // jingyeEPUBPageWidth, 0)，40 次 50/30ms 重试，误差 <1。
                let aligned: Bool
                do {
                    aligned = try await self.runScriptBool(
                        Self.alignPageScript, arguments: arguments, timeout: 8
                    )
                } catch {
                    guard !Task.isCancelled, !self.stopped, self.layoutToken == token else { return }
                    self.finishPagination(.failed("align: \(error)"), token: token)
                    return
                }
                guard !Task.isCancelled, !self.stopped, self.layoutToken == token else { return }
                guard aligned else {
                    self.finishPagination(.failed("EPUB page viewport is not aligned"), token: token)
                    return
                }
                self.finishPagination(.pages(max(count, 1), aligned: aligned), token: token)
            } catch {
                guard !Task.isCancelled, self.layoutToken == token else { return }
                self.finishPagination(.failed(String(describing: error)), token: token)
            }
        }
        layoutTask = task
    }

    /// `callAsyncJavaScript` 的 async 包装；脚本 throw 时走 throw。每次带超时
    /// 看门狗，保证 continuation 只 resume 一次，旧链挂死也不会永久阻塞新链。
    private func runScriptVoid(
        _ script: String, arguments: [String: Any], timeout: TimeInterval = 5
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let once = JingyeResumeOnce()
            let watchdog = DispatchWorkItem {
                once.run { continuation.resume(throwing: URLError(.timedOut)) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: watchdog)
            web.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page) { result in
                watchdog.cancel()
                switch result {
                case .success: once.run { continuation.resume() }
                case .failure(let error): once.run { continuation.resume(throwing: error) }
                }
            }
        }
    }

    private func runScriptInt(
        _ script: String, arguments: [String: Any], timeout: TimeInterval = 5
    ) async throws -> Int {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int, Error>) in
            let once = JingyeResumeOnce()
            let watchdog = DispatchWorkItem {
                once.run { continuation.resume(throwing: URLError(.timedOut)) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: watchdog)
            web.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page) { result in
                watchdog.cancel()
                switch result {
                case .success(let value):
                    let n = (value as? NSNumber)?.intValue ?? 0
                    once.run { continuation.resume(returning: n) }
                case .failure(let error): once.run { continuation.resume(throwing: error) }
                }
            }
        }
    }

    private func runScriptBool(
        _ script: String, arguments: [String: Any], timeout: TimeInterval = 8
    ) async throws -> Bool {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            let once = JingyeResumeOnce()
            let watchdog = DispatchWorkItem {
                once.run { continuation.resume(throwing: URLError(.timedOut)) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: watchdog)
            web.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page) { result in
                watchdog.cancel()
                switch result {
                case .success(let value):
                    let b = (value as? NSNumber)?.boolValue ?? false
                    once.run { continuation.resume(returning: b) }
                case .failure(let error): once.run { continuation.resume(throwing: error) }
                }
            }
        }
    }

    /// 页内当前章节标题（依据：规格 §5.3 / cstring 0x1009b4020 原文）：
    /// 先 TOC fragment 定位，再 h1/h2/h3/[role=heading]，再 document.title/
    /// fallback，最后 sectionLabel；`technical` 过滤 part-1/chapter_01.xhtml 等。
    func visibleHeading(
        entries: [[String: Any]],
        fallback: String,
        sectionLabel: String,
        completion: @escaping (String?) -> Void
    ) {
        guard !stopped, loadedDocument else { completion(nil); return }
        let arguments: [String: Any] = [
            "entries": entries,
            "page": pageIndex,
            "fallback": fallback,
            "sectionLabel": sectionLabel
        ]
        web.callAsyncJavaScript(
            Self.headingScript, arguments: arguments, in: nil, in: .page
        ) { result in
            let value: String?
            if case .success(let raw) = result { value = raw as? String } else { value = nil }
            Task { @MainActor in completion(value) }
        }
    }

    private func finishPagination(_ outcome: JingyeLayoutOutcome, token: Int) {
        guard !stopped, layoutToken == token else { return }
        switch outcome {
        case .failed(let reason):
            // A script error, an unsettled viewport or a dead WebContent
            // process: show the raw page rather than a page that stays hidden
            // forever.
            DiagLog.write("epub page ch=\(pageIndex) paginate failed \(reason)")
            if paginationFailureRetries < 1 {
                let retryToken = token
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.stopped, self.window != nil,
                          self.layoutToken == retryToken else { return }
                    self.paginationFailureRetries += 1
                    self.refreshColumns()
                }
                return
            }
            revealWeb()
            // 失败可能发生在「旧 extent 已删、新 extent 未建」之间，按当前
            // scrollWidth 补一个 1px extent，避免末页 scrollTo 被 clamp。
            Task { @MainActor [weak self] in
                _ = try? await self?.runScriptVoid(Self.ensureExtentScript, arguments: [:], timeout: 2)
            }
        case .pages(let count, let aligned):
            paginationFailureRetries = 0
            let pages = max(count, 1)
            DiagLog.write(
                "epub page ch=\(pageIndex) count=\(pages) w=\(Int(geometry.pageWidth)) "
                    + "side=\(Int(geometry.sideInset)) aligned=\(aligned)"
            )
            revealWeb()
            guard pages != reportedPages else { return }
            reportedPages = pages
            onPageCount?(pages)
        }
    }

    /// 挂 8s 兜底揭示：离屏时 WebKit 把定时器节流到秒级，兜底若在离屏期间
    /// 到期就被吞掉；进窗后（alpha 仍为 0）重挂一次，避免永久空白。
    private func armRevealFallback(after delay: TimeInterval = 8.0) {
        revealWorkItem?.cancel()
        let fallback = DispatchWorkItem { [weak self] in
            guard let self, !self.stopped, self.web.alpha == 0 else { return }
            guard self.window != nil else { return }
            DiagLog.write("epub page ch=\(self.pageIndex) reveal timeout")
            self.revealWeb()
        }
        revealWorkItem = fallback
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: fallback)
    }

    /// 揭示 web view 并取消兜底计时（alpha 由 0→1）。
    private func revealWeb() {
        revealWorkItem?.cancel()
        revealWorkItem = nil
        web.alpha = 1
        web.isHidden = false
    }

    /// 串行化分页链：新链先取消旧链并等旧链退出，避免两条链交错改滚动位置。
    private var layoutTask: Task<Void, Never>?
    private var revealWorkItem: DispatchWorkItem?
    private var paginationFailureRetries = 0
    private var loadFailed = false
    private var loadRetryCount = 0

    /// Bumped on every column refresh. A measurement that comes back after
    /// the box moved again describes a layout that no longer exists.
    private var layoutToken = 0
    /// 对齐取消代号（参考 EPUBPageController.renderGeneration，依据：清单项 12/13）。
    private var renderGeneration = 0

    /// Stops the page and gives its WebContent process back. Only call this
    /// when the page is out of the pager: a stopped page shows nothing.
    func stop() {
        // Everything that could still report is disarmed first: the empty
        // document below finishes loading too, and its `didFinish` would
        // otherwise re-arm the page and measure a blank box.
        stopped = true
        layoutToken &+= 1
        layoutTask?.cancel()
        layoutTask = nil
        revealWorkItem?.cancel()
        revealWorkItem = nil
        onPageCount = nil
        loadedDocument = false
        loaded = false
        web.stopLoading()
        web.navigationDelegate = nil
        web.loadHTMLString("", baseURL: nil)
        web.removeFromSuperview()
    }

    /// True once the page has been taken out of the pager for good.
    private var stopped = false

    // MARK: - Reference scripts（逐字取自规格 / 二进制 cstring）

    /// 规格 §3.2 / cstring 0x1009b5630 原文：viewport 等待（40×50ms）、写
    /// window.jingyeEPUBPageWidth、多栏 CSS（column-width/gap/fill、body 定高、
    /// html overflow:hidden、pageTop 32 / pageBottom 12 缺省）。
    private static let paginationCSSScript = #"""
    if (typeof window.jingyeViewportAlignment === 'number' && window.jingyeViewportAlignment > generation) throw new Error('superseded');
    window.jingyeViewportAlignment = generation;
    // Adding an EPUB viewport meta tag and attaching a preloaded WebView can update
    // WebKit's viewport asynchronously. Never paginate the temporary 980px viewport.
    if (typeof viewportWidth === 'number' && typeof viewportHeight === 'number') {
        for (let attempt = 0; attempt < 40; attempt++) {
    if (typeof window.jingyeViewportAlignment === 'number' && window.jingyeViewportAlignment > generation) throw new Error('superseded');
            if (Math.abs(innerWidth - viewportWidth) < 1 && Math.abs(innerHeight - viewportHeight) < 1) break;
            await new Promise(resolve => setTimeout(resolve, 50));
        }
        if (Math.abs(innerWidth - viewportWidth) >= 1 || Math.abs(innerHeight - viewportHeight) >= 1) {
            throw new Error('EPUB viewport has not settled');
        }
    }
    // Keep column geometry tied to UIKit while WebKit attaches its viewport.
    const pageWidth = typeof viewportWidth === 'number' ? viewportWidth : innerWidth;
    const canvasHeight = typeof viewportHeight === 'number' ? viewportHeight : innerHeight;
    window.jingyeEPUBPageWidth = pageWidth;
    document.getElementById('jingye-epub-extent')?.remove();
    const pageTop = typeof topPadding === 'number' ? topPadding : 32;
    const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
    const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
    let style = document.getElementById('jingye-epub-pagination');
    if (!style) {
        style = document.createElementNS('http://www.w3.org/1999/xhtml', 'style');
        style.id = 'jingye-epub-pagination'; document.head.appendChild(style);
    }
    style.textContent = `
        html { height:100%!important; overflow:hidden!important; direction:ltr!important; }
        body { box-sizing:border-box!important; width:${pageWidth}px!important;
            max-width:none!important; min-height:0!important; max-height:${pageHeight}px!important;
            height:${pageHeight}px!important;
            margin:${pageTop}px 0 ${pageBottom}px!important; padding:0 ${sidePadding}px!important;
            column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
            column-gap:${2 * sidePadding}px!important; column-fill:auto!important;
            overflow:visible!important; }
        img,svg,video { max-height:${pageHeight}px!important; object-fit:contain; }
        h1,h2,h3,h4,h5,h6 { break-after:avoid; }
        p { orphans:2; widows:2; }
    `;

    """#

    /// 本 App 主题表 + 首段 drop-cap 标记（不改变参考分页 CSS 原文）。
    private static let themeScript = #"""
        let style = document.getElementById('jingye-epub-pagination');
        // The chapter's own theme sheet goes BEFORE the pagination sheet: when
        // both mark a declaration !important, document order decides and the page
        // geometry has to win (a theme `body { padding: 2em 16px !important }`
        // otherwise shrank the content box and cut one column at 361 while the
        // scroll step stayed 364).
        let theme = document.getElementById('jingye-epub-theme');
        if (!theme) {
            theme = document.createElementNS('http://www.w3.org/1999/xhtml', 'style');
            theme.id = 'jingye-epub-theme';
        }
        theme.textContent = themeCSS;
        if (style && style.parentNode !== document.head) document.head.appendChild(style);
        if (style) document.head.insertBefore(theme, style);
        // Pick the chapter's ONE prose container and tag it: CSS cannot express
        // "the first body block that is not the toc/epigraph".
        (function () {
            var old = document.querySelector('.vreader-dropcap');
            if (old) old.classList.remove('vreader-dropcap');
            var skip = { TOC: 1, COPYRIGHT: 1, EPIGRAPH: 1, NAV: 1 };
            var body = document.body;
            if (!body) return;
            function firstProse(node) {
                var kids = node.children;
                for (var i = 0; i < kids.length; i++) {
                    var el = kids[i];
                    var tag = el.tagName.toUpperCase();
                    if (tag === 'P') return el;
                    if (skip[tag]) continue;
                    if (el.classList && (el.classList.contains('toc') ||
                        el.classList.contains('copyright') ||
                        el.classList.contains('epigraph'))) continue;
                    if (/^(SECTION|DIV|ARTICLE)$/.test(tag)) {
                        var inner = firstProse(el);
                        if (inner) return inner;
                    }
                }
                return null;
            }
            var target = firstProse(body);
            if (target) target.classList.add('vreader-dropcap');
        })();

    """#

    /// 规格 A3 / cstring 0x1009af7c0：双 rAF。隐藏/预取的 WKWebView 可能永远
    /// 不触发 rAF（旧代码注释已踩过这个坑），每帧加 80ms 超时兜底，否则整条
    /// 分页链卡死、页面保持隐藏（黑屏）。
    private static let doubleFrameScript = #"""
    const frame = () => Promise.race([
        new Promise(resolve => requestAnimationFrame(resolve)),
        new Promise(resolve => setTimeout(resolve, 80))
    ]);
    await frame();
    await frame();
    return true;
    """#

    /// 规格 §2.3 / cstring 0x1009b6500 原文：等 30ms → 遍历可见文本与媒体的
    /// 真实矩形算 contentRight → count = max(1, ceil((contentRight-1)/pageWidth))
    /// → 1×1 aria-hidden extent 放 count*pageWidth-1 → 返回 count。
    private static let countPagesScript = #"""
    if (typeof window.jingyeViewportAlignment === 'number' && window.jingyeViewportAlignment > generation) throw new Error('superseded');

    await new Promise(resolve => setTimeout(resolve, 30));
    if (window.jingyeViewportAlignment !== generation) throw new Error('superseded');
    // Margins, forced breaks and empty blocks can create trailing columns without ink.
    // Count the last visible text/media fragment, rather than those layout-only columns.
    let contentRight = 0;
    const excluded = 'script,style,noscript,template,[hidden],[data-jingye-search],[data-jingye-annotation]';
    const include = rect => {
        if (rect.width > 0 && rect.height > 0) contentRight = Math.max(contentRight, rect.right + scrollX);
    };
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    let node;
    while ((node = walker.nextNode())) {
        const parent = node.parentElement;
        if (!parent || parent.closest(excluded) || !node.data.trim()) continue;
        const computed = getComputedStyle(parent);
        if (computed.visibility === 'hidden' || computed.display === 'none') continue;
        const range = document.createRange();
        const first = node.data.search(/\S/), end = node.data.trimEnd().length;
        range.setStart(node, first); range.setEnd(node, end);
        include(range.getBoundingClientRect());
    }
    for (const media of document.body.querySelectorAll('img,svg,video,canvas,object,iframe,hr')) {
        if (media.closest(excluded)) continue;
        const computed = getComputedStyle(media);
        if (computed.visibility !== 'hidden' && computed.display !== 'none') include(media.getBoundingClientRect());
    }
    const count = Math.max(1, Math.ceil((contentRight - 1) / pageWidth));
    // WebKit can end its overflow at the last glyph rather than the last column edge.
    // Reserve the whole last viewport so scrollTo(lastPage * innerWidth) cannot be clamped.
    const extent = document.createElementNS('http://www.w3.org/1999/xhtml', 'div');
    extent.id = 'jingye-epub-extent'; extent.setAttribute('aria-hidden', 'true');
    extent.style.cssText = `position:absolute!important;left:${count * pageWidth - 1}px!important;top:0!important;width:1px!important;height:1px!important;opacity:0!important;pointer-events:none!important;`;
    document.documentElement.appendChild(extent);
    document.documentElement.getBoundingClientRect();
    return count;
    """#

    /// 规格 §3.3 / cstring 0x1009b3950 原文：generation 抢占 + 40 次循环，
    /// 视口不稳等 50ms，每轮 scrollTo(page*width,0) 后等 30ms，误差 <1 返回
    /// true，被新 generation 覆盖返回 false，耗尽 throw。
    private static let alignPageScript = #"""
    // 旧 generation 不得覆盖新链：否则旧链会把页面滚回旧列。
    if (typeof window.jingyeViewportAlignment === 'number' && window.jingyeViewportAlignment > generation) return false;
    window.jingyeViewportAlignment = generation;
    const width = typeof viewportWidth === 'number' ? viewportWidth : (window.jingyeEPUBPageWidth || innerWidth);
    const matchesViewport = () => (typeof viewportWidth !== 'number' || Math.abs(innerWidth - viewportWidth) < 1)
        && (typeof viewportHeight !== 'number' || Math.abs(innerHeight - viewportHeight) < 1);
    for (let attempt = 0; attempt < 40; attempt++) {
        if (window.jingyeViewportAlignment !== generation) return false;
        if (!matchesViewport()) { await new Promise(resolve => setTimeout(resolve, 50)); continue; }
        if (Math.abs(scrollX - page * width) >= 1 || Math.abs(scrollY) >= 1) scrollTo(page * width, 0);
        await new Promise(resolve => setTimeout(resolve, 30));
        if (window.jingyeViewportAlignment !== generation) return false;
        if (matchesViewport() && Math.abs(scrollX - page * width) < 1 && Math.abs(scrollY) < 1) return true;
    }
    throw new Error('EPUB page viewport is not aligned');
    """#


    /// 分页失败时的 extent 兜底（按 scrollWidth 估页数）。
    private static let ensureExtentScript = #"""
    if (!document.getElementById('jingye-epub-extent')) {
        const w = typeof window.jingyeEPUBPageWidth === 'number' ? window.jingyeEPUBPageWidth : innerWidth;
        const sw = Math.max(document.documentElement.scrollWidth || 0, document.body ? document.body.scrollWidth : 0);
        const count = Math.max(1, Math.ceil((sw - 1) / w));
        const extent = document.createElementNS('http://www.w3.org/1999/xhtml', 'div');
        extent.id = 'jingye-epub-extent'; extent.setAttribute('aria-hidden', 'true');
        extent.style.cssText = `position:absolute!important;left:${count * w - 1}px!important;top:0!important;width:1px!important;height:1px!important;opacity:0!important;pointer-events:none!important;`;
        document.documentElement.appendChild(extent);
    }
    """#

    /// 规格 §5.3 / cstring 0x1009b4020 原文：页内当前章节标题。
    private static let headingScript = #"""
    const clean = value => (value || '').replace(/\s+/g, ' ').trim();
    const technical = value => /^(?:part|split|section|chapter|text|index)[_-]?\d+(?:[_-]\d+)?(?:\.x?html?)?$/i.test(clean(value));
    let selected = null, selectedPage = -1;
    for (const entry of entries) {
        if (!clean(entry.title) || technical(entry.title)) continue;
        const node = entry.fragment ? document.getElementById(entry.fragment) || document.getElementsByName(entry.fragment)[0] : null;
        const entryPage = node ? Math.floor((node.getBoundingClientRect().left + scrollX) / (window.jingyeEPUBPageWidth || innerWidth)) : 0;
        if (entryPage <= page && entryPage >= selectedPage) { selected = entry.title; selectedPage = entryPage; }
    }
    if (selected) return clean(selected);
    let heading = null;
    for (const node of document.querySelectorAll('h1,h2,h3,[role=\"heading\"]')) {
        const value = clean(node.textContent);
        if (!value || technical(value)) continue;
        const entryPage = Math.floor((node.getBoundingClientRect().left + scrollX) / (window.jingyeEPUBPageWidth || innerWidth));
        if (entryPage <= page || !heading) heading = value;
    }
    if (heading) return heading;
    for (const value of [document.title, fallback]) if (clean(value) && !technical(value)) return clean(value);
    return sectionLabel;
    """#

}

extension JingyeEPUBPageView: WKNavigationDelegate {
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated { [self] in
            // WebKit assembles its recognisers lazily: the ones present at init
            // are not the set that ends up competing with the curl. Re-run the
            // hand-over once the page has actually loaded.
            guard !self.stopped else { return }
            self.loadedDocument = true
            self.loadFailed = false
            self.loadRetryCount = 0
            self.webViewGestureShouldYield()
            // 每页文档加载完成：把本章的高亮画上（`refreshColumns` 会重建
            // 样式表并滚到本页，高亮是 CSS Highlight API，不随重排丢）。
            self.applyHighlights()
            // One measure per document. A second, delayed re-measure reported
            // a different count often enough to fire `onPageCount` →
            // `rebind` right after a turn, which is the shrink and bounce the
            // reader saw on every page. The viewport meta is injected at
            // documentEnd, before this callback, so this one measure already
            // sees the settled width.
            self.refreshColumns()
        }
    }

    nonisolated func webView(
        _ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error
    ) {
        MainActor.assumeIsolated { [self] in
            guard !self.stopped else { return }
            self.handleLoadFailure(error)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        MainActor.assumeIsolated { [self] in
            guard !self.stopped else { return }
            self.handleLoadFailure(error)
        }
    }
}

#endif

// MARK: - Gesture ownership

extension JingyeEPUBPageView: UIGestureRecognizerDelegate {
    /// WKWebView installs its own scroll and tap recognisers, and a nested one
    /// wins by default — the page-curl pan never began, so a swipe did nothing.
    /// The web view is not scrollable here (paging is CSS columns plus a
    /// scripted scroll), so its recognisers only ever steal gestures.
    func webViewGestureShouldYield() {
        web.scrollView.panGestureRecognizer.isEnabled = false
        web.scrollView.isScrollEnabled = false
        // WebKit adds its own driver pan (and more) after the view is built.
        // Disabling only what exists at init left the late ones free to eat
        // every swipe, so the curl had nothing to follow. Only WebKit's own
        // scroll pans are touched — a recursive sweep also disabled the pan
        // behind text selection and selection-handle dragging.
        for recognizer in web.gestureRecognizers ?? [] where recognizer is UIPanGestureRecognizer {
            recognizer.isEnabled = false
        }
        for view in web.scrollView.subviews {
            for recognizer in view.gestureRecognizers ?? [] where recognizer is UIPanGestureRecognizer {
                recognizer.isEnabled = false
            }
        }
    }
}
