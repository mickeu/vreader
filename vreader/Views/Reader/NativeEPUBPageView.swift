// Purpose: holds ONE web view per chapter and hands out page views that share
// it. The previous shape loaded the whole chapter HTML, its images and its
// stylesheet once per PAGE, so an 8-page chapter was parsed 8 times and a book
// cost memory in proportion to its page count rather than its chapter count.
//
// A page is a still of the live web view at (chapter, pageIndex). Pages are
// mounted by the system page controller, so each one needs its own view — but
// not its own WebContent process.

#if canImport(UIKit)
import UIKit
import WebKit

/// One chapter's live web view, counted in by every page that uses it.
@MainActor
final class EPUBChapterWebView: NSObject, WKNavigationDelegate {
    let chapterURL: URL
    let webView: WKWebView
    private let readRoot: URL
    private let css: String
    private var loaded = false
    private(set) var pageCount: Int = 0
    /// Fires once the chapter has laid out and its column count is known.
    var onReady: ((Int) -> Void)?
    /// Views currently showing a slice of this chapter. When it reaches zero
    /// the web view is released instead of lingering behind the cache.
    private var leases = 0

    init(chapterURL: URL, readRoot: URL, css: String) {
        self.chapterURL = chapterURL
        self.readRoot = readRoot
        self.css = css
        let config = WKWebViewConfiguration()
        // The book never needs to talk back to the app through the web view's
        // JS bridge; keeping the default configuration means no extra process
        // pair beyond what the page itself needs.
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.navigationDelegate = self
    }

    func retain() { leases += 1 }

    /// Nothing can display this chapter any more: stop the page and drop the
    /// process, which is the only way a WKWebView's memory actually goes away.
    /// Set when the source drops this chapter from its cache. The lease count
    /// then decides when the teardown is actually safe.
    var isEvicted = false

    func stop() {
        // A page the page controller still holds would go blank if the chapter
        // under it were torn down; leave those alone.
        guard leases == 0 else { return }
        webView.stopLoading()
        webView.loadHTMLString("", baseURL: nil)
        webView.removeFromSuperview()
    }

    func release() {
        leases = max(leases - 1, 0)
        // The chapter may have been evicted while pages still held it. Nothing
        // else can reach it now, so this is the last chance to stop the page
        // and give the WebContent process back.
        if leases == 0, isEvicted { stop() }
    }

    func load() {
        guard !loaded else { return }
        webView.loadFileURL(chapterURL, allowingReadAccessTo: readRoot)
    }

    /// Scrolls the shared web view to `page` and returns how many pages the
    /// chapter has. Every page asks for this on mount: the column count is the
    /// same for all of them, so it is cheap and idempotent.
    func moveToPage(_ page: Int) -> Int {
        let js = """
        (function () {
          var w = document.documentElement.clientWidth;
          if (!w) return {pages: 1};
          // ceil, not round: a trailing sliver of content is still a page, and
          // rounding it away left the last lines unreachable.
          var total = Math.max(1, Math.ceil(document.documentElement.scrollWidth / w - 0.01));
          window.scrollTo({left: \(page) * w, top: 0, behavior: 'auto'});
          return {pages: total};
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            guard let dict = result as? [String: Any], let pages = dict["pages"] as? Int else { return }
            guard pages != self.pageCount else { return }
            self.pageCount = pages
            self.onReady?(pages)
        }
        return pageCount
    }

    /// `nonisolated` because WebKit imports the delegate requirement that
    /// way; the body hops to the main actor to touch UI state, so the
    /// isolation contract is explicit instead of a compiler error.
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated { didFinishLoading() }
    }

    private func didFinishLoading() {
        guard !loaded else { return }
        loaded = true
        let userScript = """
        (function () {
          var style = document.createElement('style');
          style.id = 'vreader-page-css';
          style.textContent = \(Self.jsString(css + Self.paginationCSS(insets: chapter.lastInsets)));
          document.head.appendChild(style);
        })();
        """
        webView.evaluateJavaScript(userScript) { [weak self] _, _ in
            self?.moveToPage(0)
        }
    }

    /// Horizontal page columns: the chapter is laid out as N screen-wide
    /// columns and each page view scrolls to its own. `column-count: 1` used to
    /// force a single tall column, so every chapter measured as one page.
    /// The chapter does not know the reading band until a page lays it out;
    /// `lastInsets` is what the most recent page asked for.
    var lastInsets: UIEdgeInsets = .zero

    static func paginationCSS(insets: UIEdgeInsets) -> String {
        paginationCSSTemplate
            .replacingOccurrences(of: "LEFTpx", with: "\(Int(insets.left))px")
            .replacingOccurrences(of: "RIGHTpx", with: "\(Int(insets.right))px")
    }

    private static let paginationCSSTemplate = """
    html, body { margin: 0; padding: 0; }
    html { height: 100%; }
    body {
      height: 100%;
      box-sizing: border-box;
      /* The reading band, not the screen: the reader's insets are part of
         the column width, so text keeps the same margins as every other
         format. Without this the columns were full-bleed and the insets only
         moved the native view, not the text. */
      column-width: calc(100vw - (LEFTpx + RIGHTpx));
      column-gap: 0;
      column-fill: auto;
      column-rule: none;
      overflow: visible;
      writing-mode: horizontal-tb;
    }
    body > * { break-inside: auto; }
    img { max-width: 100%; height: auto; }
    """

    private static func jsString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let encoded = String(data: data, encoding: .utf8)
        else { return "\"\"" }
        return encoded
    }
}

/// Shows one page of a shared chapter web view.
@MainActor
final class NativeEPUBPageView: UIView, PagedPageView {
    private let chapter: EPUBChapterWebView
    private let pageIndex: Int
    /// The chapter's live web view, clipped to this page's column. Sharing
    /// the view is what keeps one chapter at one WebContent process.
    private let clip = UIView()
    private var insets: UIEdgeInsets = .zero
    private var isMounted = false
    var onPageCount: ((Int) -> Void)?

    /// The host returns the lease explicitly on every path that drops the
    /// page. No `deinit` fallback: under Swift 6 strict concurrency a
    /// `@MainActor` deinit may not touch actor-isolated state.
    private var didRelease = false

    func releaseChapterIfNeeded() {
        guard !didRelease else { return }
        didRelease = true
        chapter.release()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    init(chapter: EPUBChapterWebView, pageIndex: Int, insets: UIEdgeInsets) {
        self.chapter = chapter
        self.pageIndex = pageIndex
        self.insets = insets
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = true
        clip.clipsToBounds = true
        clip.isUserInteractionEnabled = false
        addSubview(clip)

        chapter.retain()
        chapter.onReady = { [weak self] pages in
            guard let self else { return }
            self.onPageCount?(pages)
            self.showColumn()
        }
        chapter.load()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        isMounted = window != nil
        if isMounted {
            showColumn()
        } else {
            // Hand the shared web view back the moment this page leaves the
            // screen. Two pages both holding it meant the second one tore it
            // out of the first, and a turn showed one blank page.
            releaseColumn()
        }
    }

    /// Detaches the shared web view and keeps the last frame, so a page that
    /// is still fading out does not go blank when its neighbour takes over.
    private func releaseColumn() {
        guard chapter.webView.superview === clip else { return }
        let still = chapter.webView.snapshotView(afterScreenUpdates: false)
        chapter.webView.removeFromSuperview()
        clip.subviews.forEach { $0.removeFromSuperview() }
        if let still {
            still.frame = clip.bounds
            still.isUserInteractionEnabled = false
            clip.addSubview(still)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let web = chapter.webView
        clip.frame = bounds
        // The shared web view keeps its own size; this page offsets it so its
        // column fills the clip exactly.
        let width = bounds.width
        let offsetX = CGFloat(pageIndex) * width
        web.frame = CGRect(
            x: -offsetX, y: 0,
            width: chapter.pageCount > 0 ? width * CGFloat(chapter.pageCount) : width,
            height: bounds.height
        )
        if isMounted { showColumn() }
    }

    func applyPageInsets(_ insets: UIEdgeInsets) {
        if chapter.lastInsets != insets { chapter.lastInsets = insets }
        guard self.insets != insets else { return }
        self.insets = insets
        setNeedsLayout()
    }

    /// Mounts the shared web view in this page and scrolls it to the column.
    /// Moving the view between pages is safe: only one page is on screen at a
    /// time, and the page controller builds the next one after this one has
    /// left.
    private func showColumn() {
        guard window != nil, bounds.width > 1 else { return }
        let web = chapter.webView
        if web.superview !== clip {
            clip.subviews.forEach { $0.removeFromSuperview() }
            clip.addSubview(web)
        }
        setNeedsLayout()
        _ = chapter.moveToPage(pageIndex)
    }
}

#endif
