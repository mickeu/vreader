// Purpose: the Swiss-army View that puts an EPUB's chapters through the
// native paged reader — Apple Books' shape (one page, one view) with the
// platform's own turn.
//
// It is a container rather than a replacement for `EPUBReaderHost`, because
// the host owns the parser, the session and the position store. This file only
// maps those to what `JingyeEPUBPagedView` needs: a list of chapter file URLs
// and the theme's stylesheet.
//
// Paged only. Scroll keeps the existing engine; scroll has no page unit, which
// is the whole reason this exists.
//
// @coordinates-with: JingyeEPUBPagedView.swift, EPUBReaderHost,
//   ReaderPalette+EPUBCSS.swift, ReaderTextMetrics.swift

#if canImport(UIKit)
import SwiftUI

struct EPUBNativePagedReader: View {
    let parser: EPUBParser
    let spineItems: [EPUBSpineItem]
    let settingsStore: ReaderSettingsStore
    @Binding var page: Int
    /// Chapter the book was left on; the reader opens there, not at page one.
    var startChapter: Int = 0
    /// Position inside that chapter (0…1), as the store saved it.
    var startProgression: Double = 0
    /// Writes the CURRENT page's position to the store before the reader
    /// leaves. The debounced save only fires on a page turn, so leaving from
    /// the middle of a page — or right after a turn — used to resume at the
    /// book's old position. Called from the host's `.onDisappear`, which still
    /// has the page index in hand.
    var onLeave: (() -> Void)? = nil
    /// The spine index of the page now on screen. The position store records a
    /// chapter, not a flat page, so this is what persistence consumes.
    var onChapterChanged: ((_ spine: Int, _ pageInChapter: Int, _ pageCount: Int) -> Void)? = nil
    /// Book identity for per-book settings. Without it the bottom bar's
    /// readout (pages vs. time left) cannot be remembered per book.
    var fingerprintKey: String? = nil

    /// The page now on screen, as (spine, page in chapter, pages in chapter).
    /// The container keeps it so leaving can persist the real position even
    /// when the surface is already being torn down, and so the bottom bar can
    /// show "Page N of M" instead of a chapter number.
    @State private var onScreen: (spine: Int, pageInChapter: Int, pageCount: Int)?
    /// Whether the bottom bar is showing. Toggled by a centre tap, like every
    /// other reader surface.
    @Environment(ReaderChromeState.self) private var chrome
    /// Scrubber binding for the chrome; paged EPUB is driven by pages, so the
    /// bar only reflects position until a seek arrives.
    @State private var chromeProgress: Double = 0

    @Environment(\.colorScheme) private var colorScheme
    @State private var chapterURLs: [URL] = []
    @State private var readRoot: URL = URL(fileURLWithPath: "/")
    @State private var css: String = ""
    @State private var loadFailed = false
    /// A pending TOC jump. SwiftUI cannot reach the coordinator directly, so
    /// the request rides a state value the bridge observes.
    @State private var jumpRequest: (chapter: Int, progression: Double)?

    var body: some View {
        ZStack {
            // Behind the pages for the frame between a theme switch and the
            // next repaint: a transparent web view over a system-white root is
            // exactly what "dark mode has no background" looked like.
            Color(settingsStore.effectiveTheme(for: colorScheme).backgroundColor)
                .ignoresSafeArea()
            content
        }
    }

    /// The same bottom card the scroll engine shows: position readout, chapter
    /// title with previous/next, and the toolbar.
    @ViewBuilder
    private var bottomChrome: some View {
        ReaderBottomChrome(
            theme: settingsStore.effectiveTheme(for: colorScheme),
            progress: $chromeProgress,
            onSeek: { _ in },
            leadingLabel: chapterPositionLabel,
            trailingLabel: chapterPageLabel,
            chapterLine: chapterLine,
            bookFingerprintKey: fingerprintKey,
            perBookBaseURL: PerBookSettingsStore.baseURL
        )
    }

    /// "第 3 页 / 共 12 页" for the chapter on screen.
    private var chapterPageLabel: String {
        guard let onScreen, onScreen.pageCount > 0 else { return "" }
        return String(
            format: "%lld / %lld",
            Int64(min(onScreen.pageInChapter + 1, onScreen.pageCount)),
            Int64(onScreen.pageCount)
        )
    }

    /// How far through the whole book the reader is, as a percentage.
    private var chapterPositionLabel: String {
        guard !chapterURLs.isEmpty else { return "" }
        let spine = onScreen?.spine ?? startChapter
        let within = onScreen.map { $0.pageCount > 0
            ? Double($0.pageInChapter) / Double($0.pageCount)
            : 0
        } ?? 0
        let fraction = (Double(spine) + within) / Double(chapterURLs.count)
        return "\(Int((fraction * 100).rounded()))%"
    }

    private var chapterLine: ChapterLine? {
        guard !chapterURLs.isEmpty else { return nil }
        let spine = onScreen?.spine ?? startChapter
        return ChapterLine(
            percent: chapterPositionLabel,
            pages: chapterPageLabel,
            title: chapterTitle(at: spine),
            onPrevious: { turnChapter(by: -1) },
            onNext: { turnChapter(by: 1) },
            canGoPrevious: spine > 0,
            canGoNext: spine + 1 < chapterURLs.count
        )
    }

    /// The chapter's own heading, from the publication's TOC order, falling
    /// back to its position in the spine.
    private func chapterTitle(at spine: Int) -> String {
        // Indexed, never compactMap'd: dropping untitled entries would shift
        // every later title onto the wrong chapter.
        if spineItems.indices.contains(spine),
           let title = spineItems[spine].title, !title.isEmpty {
            return title
        }
        return "\(spine + 1) / \(chapterURLs.count)"
    }

    @ViewBuilder
    private var content: some View {
        Group {
            if chapterURLs.isEmpty {
                if loadFailed {
                    ContentUnavailableView(
                        L10n.text("reader.epub.pagefail"),
                        systemImage: "exclamationmark.triangle"
                    )
                } else {
                    ProgressView().task { await prepare() }
                }
            } else {
                ZStack(alignment: .bottom) {
                JingyeEPUBPagedView(
                    chapterURLs: chapterURLs,
                    readRoot: readRoot,
                    css: css,
                    // Both the page's own paper and the strip the page
                    // controller leaves around it: the theme colour is what
                    // makes dark mode work and the background run full bleed.
                    pageBackground: settingsStore.effectiveTheme(for: colorScheme).backgroundColor,
                    startChapter: startChapter,
                    startProgression: startProgression,
                    isCurl: settingsStore.pageTurnAnimation == .curl,
                    topInset: ReaderTextMetrics.firstLineTop,
                    // The chrome floats over the page, so when it is up the
                    // text has to clear it: a fixed 12pt reserve put the last
                    // lines of every page underneath the bar.
                    bottomInset: ReaderBottomChrome.textBottomReserve
                        + (chrome.bottomBarVisible ? ReaderBottomChrome.contentHeight + 24 : 0),
                    pageMargin: settingsStore.typography.pageMargin,
                    jumpRequest: jumpRequest,
                    onPageChanged: { newPage in
                        page = newPage
                        // The jump (if any) has landed; a later TOC tap must
                        // be able to move again.
                        jumpRequest = nil
                    },
                    onChapterChanged: { spine, pageInChapter, pageCount in
                        onScreen = (spine, pageInChapter, pageCount)
                        onChapterChanged?(spine, pageInChapter, pageCount)
                    }
                )
                // No `.id(...)`: the host swaps its own page controller, so
                // a style switch keeps every chapter's measured page count.

                // Paged EPUB carries the same chrome as everything else. The
                // scroll engine has its own; without this the reader lost
                // progress and chapter navigation entirely when they switched
                // to paged.
                if chrome.bottomBarVisible {
                    bottomChrome
                }
                }
            }
        }
        // A theme or type change re-dates the stylesheet AND every live page's
        // paper: the pages already mounted keep their colour until told.
        // TOC entry title → href → chapter, then that chapter's flat page.
        // The native surface has no navigator to jump, so it moves its own
        // page index; the source maps the chapter back to a page.
        // The paged surface reports a turn past its last page with the same
        // notification a text reader uses. Nothing else can move the spine,
        // so it is answered here.
        .onReceive(NotificationCenter.default.publisher(for: .readerNextPage)) { _ in
            guard settingsStore.epubLayout == .paged else { return }
            turnChapter(by: 1)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerPreviousPage)) { _ in
            guard settingsStore.epubLayout == .paged else { return }
            turnChapter(by: -1)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNavigateToLocator)) { notification in
            guard let locator = notification.object as? Locator,
                  let href = locator.href,
                  let spine = spineItems.firstIndex(where: { $0.href == href })
            else { return }
            jumpToChapter(spine, progression: locator.progression ?? 0)
        }
        .onDisappear {
            // The last page the reader actually saw. Reconstructing it from
            // the local `page` counter would report a page index as if it were
            // a chapter-local position; `onScreen` is written by every turn
            // and by the initial jump.
            if let seen = onScreen {
                onChapterChanged?(seen.spine, seen.pageInChapter, seen.pageCount)
            }
            onLeave?()
        }
        .onChange(of: settingsStore.typography) { _, _ in rebuildCSS() }
        // The paper colour is part of what the pages read; a scheme change
        // rebuilds the stylesheet, and the rebuilt `JingyeEPUBPagedView` hands
        // the new colour to every page it mounts.
        .onChange(of: colorScheme) { _, _ in rebuildCSS() }
    }

    /// Chapter files and stylesheet, resolved once. The parser hands out its
    /// extracted root, and every spine href is relative to the OPF directory.
    private func prepare() async {
        do {
            let base = try await parser.resourceBaseURL()
            // The reader can be left while this await is in flight; SwiftUI
            // cancels the task, but the parser call still returns.
            guard !Task.isCancelled else { return }
            readRoot = try await parser.extractedRootURL()
            guard !Task.isCancelled else { return }
            let urls = spineItems.map { base.appendingPathComponent($0.href).standardizedFileURL }
            guard !urls.isEmpty else {
                loadFailed = true
                return
            }
            // A chapter is extracted from the ZIP on demand — a page's web
            // view loads it as a file URL, so the file has to exist before
            // the page asks for it. Nothing else on this path calls the
            // parser, which is why every page came up blank.
            for item in spineItems {
                do {
                    _ = try await parser.contentForSpineItem(href: item.href)
                } catch is CancellationError {
                    return
                } catch {
                    // A chapter that cannot be extracted would be a blank
                    // page with no explanation: say the book failed instead.
                    guard !Task.isCancelled else { return }
                    loadFailed = true
                    return
                }
                if Task.isCancelled { return }
            }
            chapterURLs = urls
            rebuildCSS()
        } catch is CancellationError {
            // Left the reader: not a failure, and the view is gone.
            return
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
        }
    }

    /// Moves the page index to a chapter. Resolved through the bridge's
    /// coordinator, because only it holds the live page list.
    private func jumpToChapter(_ chapter: Int, progression: Double) {
        guard chapter >= 0, chapter < chapterURLs.count else { return }
        jumpRequest = (chapter, progression)
    }

    /// A page turn past the last page of this chapter. The curl reports it as
    /// the same `.readerNextPage` a text reader posts, so it is answered here:
    /// the next spine item, at its first page.
    func turnChapter(by delta: Int) {
        // `onScreen` is written by the surface on every turn; before the first
        // report the reader is still on the chapter they opened at, which is
        // the only value that can be right there.
        let current = onScreen?.spine ?? startChapter
        let target = current + delta
        guard target >= 0, target < chapterURLs.count else { return }
        jumpToChapter(target, progression: delta > 0 ? 0 : 1)
    }

    private func rebuildCSS() {
        let theme = settingsStore.effectiveTheme(for: colorScheme)
        css = theme.epubOverrideCSS(
            fontSize: settingsStore.typography.fontSize,
            lineHeight: settingsStore.typography.lineSpacing,
            // Tracking matters as much as size here: the slide layout reuses
            // these pages, and leaving it out made the spacing setting a
            // no-op on the paged surface only.
            letterSpacing: settingsStore.typography.characterSpacing > 0
                ? settingsStore.typography.characterSpacing / settingsStore.typography.fontSize
                : (settingsStore.typography.cjkSpacing ? 0.05 : 0),
            paragraphSpacing: settingsStore.typography.paragraphSpacing,
            pageMargin: settingsStore.typography.pageMargin,
            firstLineIndentCharacters: settingsStore.typography.firstLineIndentCharacters,
            fontFamily: settingsStore.typography.fontFamily
        )
    }
}

#endif
