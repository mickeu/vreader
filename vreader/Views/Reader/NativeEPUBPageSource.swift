// Purpose: the page list behind the native EPUB paged reader — the Apple
// Books model, where a book is a flat list of (chapter, page) pairs and each
// page is a view the system page controller can curl.
//
// Why a flat list: `UIPageViewController` asks "what comes before this page",
// once per turn, and a format-specific tree inside that answer is how the
// neighbours ended up disagreeing on the last page of a chapter. A flat array
// answers the same question for every position, including the seams.
//
// Page counts are only known after each chapter has laid out, so the source
// starts optimistic (one page per chapter) and grows as chapters report in.
//
// @coordinates-with: NativeEPUBPageView.swift, PagedHostViewController.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

/// One addressable page of an EPUB.
struct EPUBPageRef: Hashable, Sendable {
    let chapter: Int
    let page: Int
}

@MainActor
final class NativeEPUBPageSource: PagedPageSource {
    let chapters: [URL]
    /// The book's extracted root: every page grants read access here so
    /// cross-directory images and styles load.
    let readRoot: URL
    let css: String
    private var pageCounts: [Int?]
    var onRelayout: (() -> Void)?
    private var cells: [EPUBPageRef] = []
    /// One live web view per chapter, shared by every page of it. The
    /// previous shape built a web view per page, so a chapter was parsed once
    /// per page it happened to have.
    private var chapterViews: [Int: EPUBChapterWebView] = [:]
    /// Where the reader actually is, as (chapter, page) rather than a flat
    /// index. A flat index is not stable: when an earlier chapter turns out to
    /// be five pages instead of the one assumed, every later page shifts and
    /// the reader would land somewhere else in the book.
    private(set) var anchor: EPUBPageRef = EPUBPageRef(chapter: 0, page: 0)
    /// Bumped whenever `cells` is rebuilt. A flat index means something else
    /// after a rebuild, so the host has to drop its cached pages and re-seat
    /// the anchor — comparing `pageCount` cannot see this, because it is read
    /// after the rebuild either way.
    private(set) var layoutGeneration = 0

    var pageCount: Int { cells.count }

    /// The theme's page colour, resolved live so a theme switch repaints
    /// without rebuilding the page list. The container asks for it on every
    /// page it builds; nil would leave a white strip in dark mode.
    let pageBackground: UIColor

    init(
        chapterURLs: [URL],
        readRoot: URL,
        css: String,
        pageBackground: UIColor,
        startChapter: Int = 0,
        startProgression: Double = 0,
        onRelayout: (() -> Void)? = nil
    ) {
        self.chapters = chapterURLs
        self.readRoot = readRoot
        self.css = css
        self.pageBackground = pageBackground
        self.onRelayout = onRelayout
        // Until a chapter has laid out it is assumed to be one page, so the
        // reader can open and turn immediately instead of waiting for a
        // whole-book measurement it does not need to show page one.
        pageCounts = Array(repeating: nil, count: chapterURLs.count)
        rebuildCells()
        // Opening lands on the stored point inside the chapter, not its top:
        // a book left mid-chapter used to reopen at the first line of it.
        let pages = max(pageCounts[max(startChapter, 0)] ?? 1, 1)
        let pageInChapter = min(max(Int(startProgression * Double(pages)), 0), pages - 1)
        anchor = EPUBPageRef(chapter: max(startChapter, 0), page: pageInChapter)
    }

    func pageView(at index: Int) -> PagedPageView? {
        guard index >= 0, index < cells.count else { return nil }
        let cell = cells[index]
        let chapterView = chapterViews[cell.chapter] ?? {
            let created = EPUBChapterWebView(
                chapterURL: chapters[cell.chapter],
                readRoot: readRoot,
                css: css
            )
            chapterViews[cell.chapter] = created
            trimChapterViews(keeping: cell.chapter)
            return created
        }()
        let view = NativeEPUBPageView(
            chapter: chapterView,
            pageIndex: cell.page,
            insets: .zero,
            pageBackground: pageBackground
        )
        let chapter = cell.chapter
        view.onPageCount = { [weak self] pages in
            guard let self else { return }
            // A chapter reporting the same count again (a re-flow at the same
            // size) must not rebuild the list: every rebuild moves the anchor.
            guard self.pageCounts[chapter] != pages else { return }
            self.pageCounts[chapter] = pages
            self.rebuildCells()
            self.onRelayout?()
        }
        return view
    }

    /// Re-flows every measured chapter when the text box changes size: a page
    /// count measured for the old width is wrong for the new one.
    /// Width of the reading band, reported by the host. The chapter CSS cuts
    /// one column to exactly this width.
    private var lastBandWidth: CGFloat = 0

    /// Re-flows every measured chapter when the text box changes size: a page
    /// count measured for the old width is wrong for the new one.
    func invalidateLayout(bandWidth: CGFloat) {
        guard abs(bandWidth - lastBandWidth) > 0.5 else { return }
        lastBandWidth = bandWidth
        for index in pageCounts.indices {
            if pageCounts[index] != nil { pageCounts[index] = nil }
        }
        rebuildCells()
    }

    private func rebuildCells() {
        layoutGeneration &+= 1
        cells = pageCounts.enumerated().flatMap { chapter, count in
            (0..<max(count ?? 1, 1)).map { EPUBPageRef(chapter: chapter, page: $0) }
        }
    }

    /// The flat index currently holding `anchor`, clamping the page number
    /// when the chapter turned out shorter than the anchor claimed.
    func index(of anchor: EPUBPageRef) -> Int {
        let candidates = cells.enumerated().filter { $0.element.chapter == anchor.chapter }
        guard let last = candidates.last else { return min(max(anchor.page, 0), max(cells.count - 1, 0)) }
        let clamped = min(anchor.page, last.offset - candidates.first!.offset)
        return candidates.first!.offset + clamped
    }

    /// Flat index of `chapter` at `progression` (0…1 within the chapter).
    func index(ofChapter chapter: Int, progression: Double) -> Int {
        let pages = pageCountInChapter(chapter)
        let page = min(max(Int(progression * Double(pages)), 0), pages - 1)
        return index(of: EPUBPageRef(chapter: chapter, page: page))
    }

    /// Records where the reader is, so a re-measurement keeps them there.
    /// One web view per chapter is already far cheaper than one per page, but
    /// a 300-chapter book would still keep every parsed chapter alive. Only the
    /// live chapter and its neighbours survive.
    private func trimChapterViews(keeping chapter: Int) {
        let survivors = Set([chapter - 1, chapter, chapter + 1])
        for key in chapterViews.keys where !survivors.contains(key) {
            let dropped = chapterViews.removeValue(forKey: key)
            // A dropped chapter's web view must not keep loading or holding
            // its WebContent process. Pages may still hold it mid-turn, so it
            // tears down when the last lease goes, not here.
            dropped?.isEvicted = true
            dropped?.stop()
        }
    }

    /// (chapter, page within chapter) of the page at `index`, for persistence.
    func chapterRef(at index: Int) -> EPUBPageRef? {
        guard index >= 0, index < cells.count else { return nil }
        return cells[index]
    }

    /// How many pages a chapter currently measures as.
    func pageCountInChapter(_ chapter: Int) -> Int {
        guard chapter >= 0, chapter < pageCounts.count else { return 1 }
        return max(pageCounts[chapter] ?? 1, 1)
    }

    func setAnchor(index: Int) {
        guard index >= 0, index < cells.count else { return }
        anchor = cells[index]
    }
}

// MARK: - SwiftUI bridge

/// The native paged EPUB surface: Apple Books' shape, the platform's turn.
struct NativeEPUBPagedView: UIViewControllerRepresentable {
    let chapterURLs: [URL]
    let readRoot: URL
    let css: String
    /// Live-resolved theme page colour: dark-mode adaptivity and the full-bleed
    /// background both come from this one value.
    let pageBackground: UIColor
    /// The chapter the book was left on. Opening on page 0 is only correct the
    /// first time a book is read.
    let startChapter: Int
    let startProgression: Double
    let isCurl: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    let currentPage: Int
    let pageMargin: CGFloat
    /// A chapter to jump to (TOC / bookmark). Consumed once, then cleared by
    /// the container; the bridge moves the page controller itself.
    let jumpRequest: (chapter: Int, progression: Double)?
    let onPageChanged: (Int) -> Void
    /// The chapter (spine index) of the page now on screen. Persistence stores
    /// a chapter, so a turn has to report one — a flat page index would be
    /// meaningless after the next re-measure.
    var onChapterChanged: ((_ spine: Int, _ pageInChapter: Int, _ pageCount: Int) -> Void)? = nil

    private var insets: UIEdgeInsets {
        UIEdgeInsets(
            top: topInset,
            left: pageMargin,
            bottom: bottomInset,
            right: pageMargin
        )
    }

    func makeUIViewController(context: Context) -> PagedHostViewController {
        let host = PagedHostViewController(isCurl: isCurl)
        context.coordinator.host = host
        context.coordinator.insets = insets
        // Installed before the first `apply`: the host reports its band from
        // its first layout pass, and a source built without that width sizes
        // every column to one character.
        host.onReadingBand = { [weak host] size in
            guard let host, size.width > 1 else { return }
            context.coordinator.source?.invalidateLayout(bandWidth: size.width)
        }
        host.onPageChanged = { index in
            // The flat index moves whenever a chapter re-measures; the anchor
            // is what survives that, so it is recorded on every turn.
            context.coordinator.source?.setAnchor(index: index)
            onPageChanged(index)
            if let ref = context.coordinator.source?.chapterRef(at: index) {
                onChapterChanged?(ref.chapter, ref.page, context.coordinator.source?.pageCountInChapter(ref.chapter) ?? 1)
            }
        }
        let source = makeSource(context: context)
        let startPage = source.index(of: source.anchor)
        host.apply(source: source, textInsets: insets, page: startPage)
        // The opening page is a real position too: without this, opening a book
        // and leaving without turning a page saved nothing.
        if let ref = source.chapterRef(at: startPage) {
            onChapterChanged?(ref.chapter, ref.page, source.pageCountInChapter(ref.chapter))
        }
        return host
    }

    func updateUIViewController(_ host: PagedHostViewController, context: Context) {
        // The style is fixed when the controller is created, so the host swaps
        // the controller itself — keeping this source, and with it every
        // chapter's measured column count.
        host.setPageTurnStyle(isCurl: isCurl)

        context.coordinator.host = host
        context.coordinator.insets = insets
        host.onPageChanged = { index in
            context.coordinator.source?.setAnchor(index: index)
            onPageChanged(index)
            if let ref = context.coordinator.source?.chapterRef(at: index) {
                onChapterChanged?(ref.chapter, ref.page, context.coordinator.source?.pageCountInChapter(ref.chapter) ?? 1)
            }
        }
        let source = makeSource(context: context)
        source.invalidateLayout(bandWidth: host.readingBandInWindow.width)
        // A non-nil request is always fresh: the container clears it the
        // moment the jump lands (inside `onPageChanged`). Comparing chapters
        // here let a second tap on the SAME entry do nothing.
        if let jump = jumpRequest {
            let target = source.index(ofChapter: jump.chapter, progression: jump.progression)
            source.setAnchor(index: target)
            host.apply(source: source, textInsets: insets, page: target)
            onPageChanged(target)
            return
        }
        host.apply(source: source, textInsets: insets, page: source.index(of: source.anchor))
    }

    static func dismantleUIViewController(_ host: PagedHostViewController, coordinator: Coordinator) {
        host.tearDown()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// One source per representable lifetime: rebuilding it every update would
    /// throw away every page count the chapters have already reported.
    private func makeSource(context: Context) -> NativeEPUBPageSource {
        if let existing = context.coordinator.source,
           existing.chapters == chapterURLs,
           existing.css == css,
           existing.pageBackground == pageBackground {
            existing.onRelayout = { [weak coordinator = context.coordinator] in
                guard let coordinator, let host = coordinator.host,
                      let source = coordinator.source else { return }
                // Re-measure finished for a chapter: jump back to the page the
                // reader was on, not to the front of the book.
                host.apply(
                    source: source,
                    textInsets: coordinator.insets,
                    page: source.index(of: source.anchor)
                )
            }
            return existing
        }
        let source = NativeEPUBPageSource(
            chapterURLs: chapterURLs,
            readRoot: readRoot,
            css: css,
            pageBackground: pageBackground,
            startChapter: startChapter,
            startProgression: startProgression,
            onRelayout: { [weak coordinator = context.coordinator] in
                guard let coordinator, let host = coordinator.host,
                      let source = coordinator.source else { return }
                host.apply(
                    source: source,
                    textInsets: coordinator.insets,
                    page: source.index(of: source.anchor)
                )
            }
        )
        context.coordinator.source = source
        return source
    }

    final class Coordinator {
        var source: NativeEPUBPageSource?
        var insets: UIEdgeInsets = .zero
        weak var host: PagedHostViewController?
        /// The chapter of the last consumed jump, so a re-render does not
        /// re-apply the same TOC tap and fight the reader's next turn.

    }
}

#endif
