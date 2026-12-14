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
    /// Views currently showing a slice of this chapter. When it reaches zero
    /// the web view is released instead of lingering behind the cache.
    private var leases = 0
    /// Every live page of this chapter. The count used to be a single closure,
    /// so each page built overwrote it: only the newest one ever heard the
    /// layout result and every earlier page kept its guessed count. 仿真 builds
    /// two pages per turn, which turned that into a counter that never settled.
    private var observers: [ObjectIdentifier: (Int) -> Void] = [:]
    /// The column count once it is known; pages that arrive later need it too.
    private(set) var measuredPages: Int = 0
    /// The side padding the columns were built with. The stylesheet is
    /// generated once per load, so the chapter has to remember which insets it
    /// was given — the page views do not own that geometry.
    var lastInsets: UIEdgeInsets = .zero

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

    func addObserver(_ token: ObjectIdentifier, _ observer: @escaping (Int) -> Void) {
        observers[token] = observer
    }

    func removeObserver(_ token: ObjectIdentifier) {
        observers.removeValue(forKey: token)
    }

    private func reportPageCount(_ pages: Int) {
        measuredPages = pages
        for observer in observers.values { observer(pages) }
    }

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
            self.reportPageCount(pages)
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
        (async function () {
          // WKWebView can briefly retain its temporary viewport after a file
          // navigation. Wait for the final UIKit-sized viewport before the
          // multi-column layout is measured.
          var viewportWidth = window.innerWidth;
          var viewportHeight = window.innerHeight;
          for (var attempt = 0; attempt < 40; attempt++) {
            if (Math.abs(window.innerWidth - viewportWidth) < 1 &&
                Math.abs(window.innerHeight - viewportHeight) < 1) break;
            await new Promise(function (resolve) { setTimeout(resolve, 50); });
          }
          if (Math.abs(window.innerWidth - viewportWidth) >= 1 ||
              Math.abs(window.innerHeight - viewportHeight) >= 1) {
            throw new Error('EPUB viewport has not settled');
          }

          var style = document.getElementById('vreader-page-css');
          if (!style) {
            style = document.createElement('style');
            style.id = 'vreader-page-css';
            document.head.appendChild(style);
          }
          style.textContent = \(Self.jsString(css + Self.paginationCSS()));

          // A final 1px extent keeps WebKit from clamping scrollTo at the
          // trailing column boundary, where the last page would otherwise be
          // unreachable or measured short.
          var extent = document.getElementById('vreader-epub-extent');
          if (!extent) {
            extent = document.createElement('div');
            extent.id = 'vreader-epub-extent';
            extent.setAttribute('aria-hidden', 'true');
            document.body.appendChild(extent);
          }
        })();
        """
        webView.evaluateJavaScript(userScript) { [weak self] _, _ in
            self?.moveToPage(0)
        }
    }

    /// Horizontal page columns: the chapter is laid out as N screen-wide
    /// columns and each page view scrolls to its own. `column-count: 1` used to
    /// force a single tall column, so every chapter measured as one page.
    /// The chapter does not know the reading band until a page lays it out.

    static func paginationCSS() -> String { paginationCSSTemplate }

    private static let paginationCSSTemplate = """
    html, body { margin: 0; padding: 0; }
    html { height: 100%; overflow: hidden; direction: ltr; }
    body {
      min-height: 0;
      max-height: 100%;
      height: 100%;
      box-sizing: border-box;
      /* One column is exactly the reading band. The web view already sits
         inside it (the page view insets the band by the same margins), so 100%
         is the band width; subtracting the margins again made every column
         narrower than the viewport and broke the page offsets. */
      column-width: 100%;
      column-gap: 0;
      column-fill: auto;
      column-rule: none;
      overflow: visible;
      writing-mode: horizontal-tb;
    }
    /* A one-pixel terminal column prevents WebKit from clamping the last
       programmatic horizontal scroll to the preceding column. */
    #vreader-epub-extent {
      width: 1px;
      min-width: 1px;
      height: 1px;
      min-height: 1px;
      break-before: column;
      break-inside: avoid;
      pointer-events: none;
      visibility: hidden;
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
    /// The page's own picture, laid over the live column while the system
    /// curls it. See `freezeForCurl`.
    private var still: UIView?
    /// Set by the source right after this view is built, which is why the
    /// already-measured count cannot be replayed from `init`.
    var onPageCount: ((Int) -> Void)? {
        didSet {
            // A chapter that laid out for an earlier page never reports again,
            // so its count has to be handed over the moment the callback lands.
            if let count = onPageCount, chapter.measuredPages > 0 {
                count(chapter.measuredPages)
            }
        }
    }

    /// The host returns the lease explicitly on every path that drops the
    /// page. No `deinit` fallback: under Swift 6 strict concurrency a
    /// `@MainActor` deinit may not touch actor-isolated state.
    private var didRelease = false

    func releaseChapterIfNeeded() {
        guard !didRelease else { return }
        didRelease = true
        chapter.removeObserver(ObjectIdentifier(self))
        chapter.release()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    init(chapter: EPUBChapterWebView, pageIndex: Int, insets: UIEdgeInsets, pageBackground: UIColor) {
        self.chapter = chapter
        self.pageIndex = pageIndex
        self.insets = insets
        super.init(frame: .zero)
        // The page must be opaque. The system curl renders the turning leaf as a
        // half-transparent mirror of the page texture: a clear page let the
        // text on the back bleed through and the peel looked like frosted glass
        // instead of paper.
        backgroundColor = pageBackground
        isOpaque = true
        clipsToBounds = true
        clip.clipsToBounds = true
        clip.isUserInteractionEnabled = false
        addSubview(clip)

        chapter.retain()
        chapter.addObserver(ObjectIdentifier(self)) { [weak self] pages in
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
            // The curtain is only there to be curled. Left up after the turn,
            // the page shows a bitmap of what it looked like BEFORE — stale
            // after any live redraw, which is the "next page shows blurry
            // text" report. Leaving the window is the moment it stops being
            // the curled sheet.
            unfreezeAfterCurl()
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
        // Park the web view on THIS page's column before photographing it:
        // during a curl the neighbour may already have scrolled it elsewhere,
        // and `afterScreenUpdates: false` then captured the wrong page.
        // The column width is the BAND, not the sheet: the web view is laid
        // out inside `clip`, so measuring against `bounds` would park it on a
        // column that does not exist and photograph the neighbour's text.
        let width = clip.bounds.width
        if width > 1 {
            chapter.webView.frame = CGRect(
                x: -CGFloat(pageIndex) * width,
                y: 0,
                width: chapter.pageCount > 0 ? width * CGFloat(chapter.pageCount) : width,
                height: clip.bounds.height
            )
        }
        let still = chapter.webView.snapshotView(afterScreenUpdates: false)
        chapter.webView.removeFromSuperview()
        clip.subviews.forEach { $0.removeFromSuperview() }
        if let still {
            still.frame = clip.bounds
            still.isUserInteractionEnabled = false
            clip.addSubview(still)
        }
    }

    /// Freezes this page to a still, before the system curl starts.
    ///
    /// `UIPageViewController(.pageCurl)` renders the two pages as one texture
    /// and drives them frame by frame. A live `WKWebView` draws out of process,
    /// so its surface is not ready on every frame of a curl and the page peels
    /// back blank or shows the neighbour. An image always is. The web view
    /// stays alive and is simply covered — the community's rule is to snapshot
    /// first, then hand the page over, never to detach one mid-turn.
    func freezeForCurl() {
        guard still == nil, bounds.width > 1 else { return }
        guard let image = chapter.webView.snapshotView(afterScreenUpdates: false) else { return }
        image.frame = bounds
        image.isUserInteractionEnabled = false
        image.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(image)
        still = image
    }

    /// Thaws after a cancelled turn: nothing should stay frozen on the page
    /// the reader is still looking at.
    func unfreezeAfterCurl() {
        still?.removeFromSuperview()
        still = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let web = chapter.webView
        // The sheet fills the window; the columns live in the band inside it.
        // Making the web view the whole sheet would have put its first line
        // under the status bar and broken the column width against the band.
        clip.frame = bounds.inset(by: insets)
        let width = clip.bounds.width
        let offsetX = CGFloat(pageIndex) * width
        web.frame = CGRect(
            x: -offsetX,
            y: 0,
            width: chapter.pageCount > 0 ? width * CGFloat(chapter.pageCount) : width,
            height: clip.bounds.height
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
