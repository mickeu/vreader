// Purpose: 照抄静页阅读（反汇编规格 §3）的 EPUB 分页：Readium 只负责解析，
// 页面由自建 WKWebView + 横向 CSS 多栏渲染，翻页是 `scrollTo(page * pageWidth, 0)`。
//
// 为什么不用 EPUBNavigatorViewController 当页容器：它自带横向平移、自己管
// 手势与布局，我们要的「系统卷曲 + 每页一个真页面视图」和它抢同一套几何，
// 白屏、收缩、跳动全部来自这个冲突。
//
// @coordinates-with: JingyePagedHost.swift

#if canImport(UIKit)
import UIKit
import WebKit
import ReadiumShared

/// One spine document rendered as a horizontally paginated canvas.
@MainActor
final class EPUBPagingEngine: NSObject {

    /// What a page needs to know: how many columns this resource has.
    struct Resource {
        let href: String
        /// Page width in points — the ONE number every column is cut against.
        let pageWidth: CGFloat
        /// Column height: canvas height minus the two vertical paddings.
        let pageHeight: CGFloat
        let topPadding: CGFloat
        let bottomPadding: CGFloat
        let sidePadding: CGFloat
    }

    private(set) var webView: WKWebView?
    private(set) var pageCount: Int = 0
    private(set) var currentPage: Int = 0
    var onPageCount: ((Int) -> Void)?
    var onError: ((String) -> Void)?

    private var resource: Resource?

    func makeWebView() -> WKWebView {
        if let webView { return webView }
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.suppressesIncrementalRendering = false
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        // JS does the scrolling. The reference never proved scrollView
        // gestures were switched off, so this is our own choice: every turn
        // comes from the system curl, and a second scroller would fight it.
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        webView = web
        return web
    }

    /// Loads a spine document's HTML and paginates it for `resource`.
    func load(html: String, baseURL: URL?, resource: Resource) {
        self.resource = resource
        pageCount = 0
        currentPage = 0
        let web = makeWebView()
        web.loadHTMLString(html, baseURL: baseURL)
    }

    /// Moves to a page. Exactly the reference's formula — including the two
    /// steps that make a turn land cleanly: a selection left over from the
    /// previous page is cleared, and the resulting scroll position is read
    /// back and compared against the target before the turn is called done.
    @discardableResult
    func scroll(to page: Int) -> CGFloat {
        guard let web = webView, let resource else { return .nan }
        let target = CGFloat(page) * resource.pageWidth
        web.evaluateJavaScript(Self.alignmentScript, completionHandler: nil)
        web.evaluateJavaScript(
            "window.jingyeEPUBPageWidth = \(resource.pageWidth);"
                + "getSelection()?.removeAllRanges(); window.jingyeHadSelection = false;"
                + "scrollTo(\(target), 0);"
        ) { _, _ in }
        currentPage = page
        return target
    }

    /// The reference's own success test: within a point of the target column.
    static let alignmentScript =
        "return Math.abs(scrollX - page * (window.jingyeEPUBPageWidth || innerWidth)) < 1;"

    /// Reads back where the scroll actually landed, so a clamped last page can
    /// be told apart from a successful move.
    func readScrollX(_ done: @escaping (CGFloat) -> Void) {
        webView?.evaluateJavaScript("window.scrollX") { value, _ in
            done(CGFloat((value as? NSNumber)?.doubleValue ?? .nan))
        }
    }

    /// Page number of a TOC fragment or heading, with the reference's own
    /// priority: TOC entries first, then headings, then `document.title`.
    func readSectionTitle(page: Int, toc: [(title: String, fragment: String?)],
                          _ done: @escaping (String) -> Void) {
        let payload: [[String: Any]] = toc.map {
            ["title": $0.title, "fragment": $0.fragment ?? ""]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView?.evaluateJavaScript("window.jingyeSectionTitle(\(json), \(page))") { value, _ in
            done((value as? String) ?? "")
        }
    }
}

// MARK: - Pagination JS

extension EPUBPagingEngine {

    /// The reference's pagination script, verbatim from its injected script
    /// (STR 0x1009b5630, __TEXT.__cstring). Every fallback value and the exact
    /// abort condition are its own — a viewport that never settles throws
    /// rather than paginating a guessed width.
    static func paginationScript(
        pageWidth: CGFloat,
        canvasHeight: CGFloat,
        top: CGFloat,
        bottom: CGFloat,
        side: CGFloat
    ) -> String {
        """
        (async function () {
          const viewportWidth = \(pageWidth);
          const viewportHeight = \(canvasHeight);
          const topPadding = \(top);
          const bottomPadding = \(bottom);
          const sidePadding = \(side);
          if (typeof viewportWidth === 'number' && typeof viewportHeight === 'number') {
              for (let attempt = 0; attempt < 40; attempt++) {
                  if (Math.abs(innerWidth - viewportWidth) < 1 && Math.abs(innerHeight - viewportHeight) < 1) break;
                  await new Promise(resolve => setTimeout(resolve, 50));
              }
              if (Math.abs(innerWidth - viewportWidth) >= 1 || Math.abs(innerHeight - viewportHeight) >= 1) {
                  throw new Error('EPUB viewport has not settled');
              }
          }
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
          return { count: await window.jingyeEPUBPageCount(pageWidth), pageWidth: pageWidth };
        })();
        """
    }

    /// The page-count half of the reference's injected script, verbatim from
    /// STR 0x1009b6500. Ink rectangles only, then a 1px extent so the last
    /// column cannot be clamped by WebKit's scroll limit.
    static let pageCountScript = """
        window.jingyeEPUBPageCount = async function (pageWidth) {
        await new Promise(resolve => setTimeout(resolve, 30));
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
            const first = node.data.search(/\\S/), end = node.data.trimEnd().length;
            if (first < 0 || end <= first) continue;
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
        };
        """

    /// Which heading the reader is inside. STR 0x1009b4020: TOC entries win,
    /// headings are the fallback, `document.title` the last resort.
    static let sectionTitleScript = """
        window.jingyeSectionTitle = function (entries, page) {
          const clean = value => (value || '').replace(/\\s+/g, ' ').trim();
          const technical = value =>
            /^(?:part|split|section|chapter|text|index)[_-]?\\d+(?:[_-]\\d+)?(?:\\.x?html?)?$/i
              .test(clean(value));
          const pageWidth = window.jingyeEPUBPageWidth || innerWidth;
          const scrollX = window.scrollX;
          let selected = '';
          let selectedPage = -1;
          for (const entry of entries) {
            if (!entry || !entry.title || technical(entry.title)) continue;
            let node = null;
            if (entry.fragment) {
              node = document.getElementById(entry.fragment)
                || document.getElementsByName(entry.fragment)[0] || null;
            }
            const entryPage = node
              ? Math.floor((node.getBoundingClientRect().left + scrollX) / pageWidth) : 0;
            if (entryPage <= page && entryPage >= selectedPage) {
              selected = entry.title;
              selectedPage = entryPage;
            }
          }
          if (selected) return clean(selected);
          for (const node of document.querySelectorAll('h1,h2,h3,[role="heading"]')) {
            if (technical(node.textContent)) continue;
            const headingPage = Math.floor(
              (node.getBoundingClientRect().left + scrollX) / pageWidth);
            if (headingPage <= page && headingPage >= selectedPage) {
              selected = node.textContent || '';
              selectedPage = headingPage;
            }
          }
          if (selected) return clean(selected);
          return clean(document.title);
        };
        """

    static func installSectionTitleHelper(on webView: WKWebView) {
        webView.evaluateJavaScript(sectionTitleScript, completionHandler: nil)
    }
}

// MARK: - WKNavigationDelegate

extension EPUBPagingEngine: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let resource else { return }
        webView.evaluateJavaScript(Self.pageCountScript, completionHandler: nil)
        webView.evaluateJavaScript(Self.sectionTitleScript, completionHandler: nil)
        let script = Self.paginationScript(
            pageWidth: resource.pageWidth,
            canvasHeight: resource.pageHeight + resource.topPadding + resource.bottomPadding,
            top: resource.topPadding,
            bottom: resource.bottomPadding,
            side: resource.sidePadding
        )
        webView.evaluateJavaScript(script) { [weak self] value, error in
            guard let self else { return }
            if let message = error?.localizedDescription {
                DiagLog.write("jingye epub paginate failed: \(message)")
                self.onError?(message)
                return
            }
            guard let dict = value as? [String: Any] else {
                DiagLog.write("jingye epub paginate: no result")
                return
            }
            if let err = dict["error"] as? String {
                DiagLog.write("jingye epub paginate: \(err)")
                self.onError?(err)
                return
            }
            let count = (dict["count"] as? NSNumber)?.intValue ?? 1
            self.pageCount = max(count, 1)
            DiagLog.write("jingye epub pages count=\(self.pageCount)")
            self.onPageCount?(self.pageCount)
        }
    }
}

#endif
