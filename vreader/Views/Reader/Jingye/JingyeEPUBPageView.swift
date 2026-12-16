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
              m.setAttribute('content', 'width=device-width, initial-scale=1');
            })();
            """,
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
        web.isHidden = true
        // ...but never leave it hidden for good: a script error, a dead
        // WebContent process or a load that never finishes would otherwise be
        // a book that never appears.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self, !self.stopped, self.web.isHidden else { return }
            DiagLog.write("epub page ch=\(self.pageIndex) reveal timeout")
            self.web.isHidden = false
        }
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
        web.loadFileURL(chapterURL, allowingReadAccessTo: readRoot)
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
          // Same step as the scroll arithmetic: column + gap, never the page
          // width, or every column past the first is measured at the wrong x.
          var edge = \(pageIndex) * (Math.max(\(geometry.pageWidth) - \(geometry.sideInset), 1));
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

    /// Re-cuts the columns for the current geometry, parks on this page, and
    /// measures the chapter. All three belong together: a stylesheet applied
    /// without a measurement leaves the pager believing the old page count,
    /// and a measurement taken before the stylesheet counts the wrong box.
    ///
    /// Called whenever the box changes (size, insets) and when the document
    /// finishes loading — the doc may finish before the first layout, so this
    /// is also the place that catches up once `geometry` becomes usable.
    private func refreshColumns() {
        guard !stopped, geometry.isMeasurable, loadedDocument else { return }
        // One script, not three: separate `evaluateJavaScript` calls are queued
        // but NOT ordered against each other's reflow, so the measurement
        // could run before the stylesheet had been applied and count the old
        // box. Everything happens inside a single function here, and the
        // result carries the token it was asked for.
        layoutToken &+= 1
        let token = layoutToken
        let step = max(geometry.pageWidth - geometry.sideInset, 1)
        // Each piece is a self-invoking function ending in `})();`. The
        // measurement comes last so
        // its return value is the expression result Swift receives; the
        // scroll sits between them, after the stylesheet exists.
        let script = columnScript + "\n" + "scrollTo(\(pageIndex) * \(step), 0);\n" + measureScript
        web.evaluateJavaScript(script) { [weak self] value, error in
            guard let self, !self.stopped, self.layoutToken == token else { return }
            guard let pages = value as? NSNumber else {
                // The measuring script failed: show the raw page rather than
                // a page that is hidden forever.
                DiagLog.write("epub page ch=\(self.pageIndex) measure failed \(error.map { String(describing: $0) } ?? "nil")")
                if self.web.isHidden { self.web.isHidden = false }
                return
            }
            let count = max(pages.intValue, 1)
            DiagLog.write("epub page ch=\(self.pageIndex) count=\(count) w=\(Int(self.geometry.pageWidth)) side=\(Int(self.geometry.sideInset))")
            if self.web.isHidden {
                // Columns are cut and measured: this is the first frame that
                // looks like the page, so show it now.
                self.web.isHidden = false
            }
            guard count != self.reportedPages else { return }
            self.reportedPages = count
            self.onPageCount?(count)
        }
    }

    /// Bumped on every column refresh. A measurement that comes back after
    /// the box moved again describes a layout that no longer exists.
    private var layoutToken = 0

    /// Injects the multi-column stylesheet for the CURRENT band, the reference's
    /// own geometry: html/body pinned to the band, columns cut to the band
    /// width, no gap, auto fill.
    private var columnScript: String {
        """
        (function () {
          var width = \(geometry.pageWidth);
          var height = \(geometry.pageHeight);
          var top = \(geometry.topInset);
          var bottom = \(geometry.bottomInset);
          var side = \(geometry.sideInset);
          var style = document.getElementById('jingye-epub-pagination');
          if (!style) {
            style = document.createElementNS('http://www.w3.org/1999/xhtml', 'style');
            style.id = 'jingye-epub-pagination';
            document.head.appendChild(style);
          }
          var column = Math.max(width - 2 * side, 1);
          var columnHeight = Math.max(height - top - bottom, 1);
          style.textContent = \(Self.jsString(Self.cssFragment))
            .replaceAll('__COLUMN_HEIGHT__', columnHeight)
            .replace('__COLUMN__', column)
            .replace('__TOP__', top).replace('__BOTTOM__', bottom)
            .replace('__WIDTH__', width).replace('__HEIGHT__', height)
            .replace('__SIDE__', side);
          // The publication's own stylesheet: typeface, size, line height,
          // paragraph spacing and the theme's ink/paper. Without it every book
          // rendered in the WebView's default Times.
          var theme = document.getElementById('jingye-epub-theme');
          if (!theme) {
            theme = document.createElementNS('http://www.w3.org/1999/xhtml', 'style');
            theme.id = 'jingye-epub-theme';
            document.head.appendChild(theme);
          }
          theme.textContent = \(Self.jsString(css));
          // The pagination sheet has to be the LAST stylesheet in <head>: when
          // both sheets mark a declaration !important, document order decides.
          // (The theme sheet is appended after it on first run.)
          document.head.appendChild(style);
          // Pick the chapter's ONE prose container and tag it. CSS cannot
          // express "the first body block that is not the toc/epigraph" —
          // :first-of-type counts by tag and skips past a toc <section> to
          // nothing, while a bare descendant selector reddens every wrapper.
          // Doing it here, once per document, is exact.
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
          // The step between column STARTS, not the page width: the scroll
          // arithmetic and the measurement must agree on this number. A
          // column's content box is `column` wide and the gap after it is
          // `side`, so consecutive columns begin `column + side` apart.
          window.jingyeEPUBPageWidth = column + side;
          return true;
        })();
        """
    }

    private static let cssFragment = """
        html { height: 100% !important; overflow: hidden !important; direction: ltr; }
        /* !important on every box declaration: the theme sheet also carries a
           body padding rule with !important (2em 16px). Without this the body
           padding came from the theme, the content box grew by 32px instead of
           the page margin, one column was cut at 361px while the scroll step
           stayed 364 — every page landed mid-column. */
        body { box-sizing: border-box !important; width: __WIDTH__px !important;
            max-width: none !important; min-height: 0 !important; max-height: __HEIGHT__px !important;
            height: __HEIGHT__px !important; margin: 0 !important;
            padding: __TOP__px __SIDE__px __BOTTOM__px __SIDE__px !important;
            column-width: __COLUMN__px !important; column-gap: __SIDE__px !important;
            column-fill: auto !important; overflow: visible !important; }
        img, svg, video { max-height: __COLUMN_HEIGHT__px; object-fit: contain; }
        h1, h2, h3, h4, h5, h6 { break-after: avoid; }
        p { orphans: 2; widows: 2; }
        #jingye-epub-extent { position: absolute; width: 1px; height: 1px;
            opacity: 0; pointer-events: none; }
        """

    /// Stops the page and gives its WebContent process back. Only call this
    /// when the page is out of the pager: a stopped page shows nothing.
    func stop() {
        // Everything that could still report is disarmed first: the empty
        // document below finishes loading too, and its `didFinish` would
        // otherwise re-arm the page and measure a blank box.
        stopped = true
        layoutToken &+= 1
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

    private static func jsString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let encoded = String(data: data, encoding: .utf8)
        else { return "\"\"" }
        return encoded
    }

    /// The page count for this chapter, measured the reference's way: ink
    /// rectangles, then a 1px extent so the last column cannot be clamped.
    private var measureScript: String {
        """
        (function () {
          // The step between column STARTS. It is published by the stylesheet
          // pass as column + gap; falling back to the viewport width would
          // over-count pages by one side margin each.
          var pageWidth = window.jingyeEPUBPageWidth || innerWidth;
          var contentRight = 0;
          var excluded = 'script,style,noscript,template,[hidden]';
          var scrollX = window.scrollX;
          var include = function (rect) {
            if (rect.width > 0 && rect.height > 0) {
              contentRight = Math.max(contentRight, rect.right + scrollX);
            }
          };
          var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
          var node;
          while ((node = walker.nextNode())) {
            var parent = node.parentElement;
            if (!parent || parent.closest(excluded) || !node.data.trim()) continue;
            var computed = getComputedStyle(parent);
            if (computed.visibility === 'hidden' || computed.display === 'none') continue;
            var range = document.createRange();
            var first = node.data.search(/\\S/), end = node.data.trimEnd().length;
            if (first < 0 || end <= first) continue;
            range.setStart(node, first); range.setEnd(node, end);
            include(range.getBoundingClientRect());
          }
          var media = document.body.querySelectorAll('img,svg,video,canvas,object,iframe,hr');
          for (var i = 0; i < media.length; i++) {
            if (media[i].closest(excluded)) continue;
            var style = getComputedStyle(media[i]);
            if (style.visibility !== 'hidden' && style.display !== 'none') {
              include(media[i].getBoundingClientRect());
            }
          }
          // `contentRight` is ink, not the column box: it stops at the last
          // glyph, which leaves the column's right-hand padding (and the gap
          // after it) uncounted. Measuring from the document origin, column n
          // ends at side + n*step + column, so the ink's right edge has to be
          // rounded OUT to the next column boundary before dividing.
          var side = \(geometry.sideInset);
          var count = Math.max(1, Math.ceil((contentRight + side - 1) / pageWidth));
          var stale = document.getElementById('jingye-epub-extent');
          if (stale) stale.remove();
          var extent = document.createElementNS('http://www.w3.org/1999/xhtml', 'div');
          extent.id = 'jingye-epub-extent';
          extent.style.cssText =
            'position:absolute!important;left:' + (count * pageWidth - 1)
            + 'px!important;top:0!important;width:1px!important;height:1px!important;'
            + 'opacity:0!important;pointer-events:none!important;';
          document.documentElement.appendChild(extent);
          document.documentElement.getBoundingClientRect();
          scrollTo(\(pageIndex) * pageWidth, 0);
          return count;
        })();
        """
    }
}

extension JingyeEPUBPageView: WKNavigationDelegate {
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated { [self] in
            // WebKit assembles its recognisers lazily: the ones present at init
            // are not the set that ends up competing with the curl. Re-run the
            // hand-over once the page has actually loaded.
            guard !self.stopped else { return }
            self.loadedDocument = true
            self.webViewGestureShouldYield()
            self.refreshColumns()
            // The viewport meta lands at documentEnd and WebKit settles the
            // new width on the following layout pass: re-cut once more when
            // it has, or the first measure keeps the 980px column count.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard let self, !self.stopped else { return }
                self.refreshColumns()
            }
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
