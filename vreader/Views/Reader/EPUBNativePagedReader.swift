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
import SwiftData

struct EPUBNativePagedReader: View {
    let parser: EPUBParser
    let spineItems: [EPUBSpineItem]
    let settingsStore: ReaderSettingsStore
    @Binding var page: Int
    /// 高亮/笔记要落库：容器与书的指纹由宿主（EPUBReaderHost）传进来。
    var modelContainer: ModelContainer? = nil
    var fingerprint: DocumentFingerprint? = nil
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
    /// Publication TOC entries (title + locator href/fragment): the in-page
    /// heading favours a TOC fragment, then h1/h2/h3/role=heading, then
    /// document.title/fallback（依据：规格 §5.3 / 清单项 16）。
    var tocEntries: [TOCEntry] = []

    /// The page now on screen, as (spine, page in chapter, pages in chapter).
    /// The container keeps it so leaving can persist the real position even
    /// when the surface is already being torn down, and so the bottom bar can
    /// show "Page N of M" instead of a chapter number.
    @State private var onScreen: (spine: Int, pageInChapter: Int, pageCount: Int)?
    /// 页内当前章节标题（0x1009b4020）；切章清空，等新页的回调。
    @State private var pageHeading: String?
    /// Whether the bottom bar is showing. Toggled by a centre tap, like every
    /// other reader surface.
    @Environment(ReaderChromeState.self) private var chrome
    /// Scrubber binding for the chrome; paged EPUB is driven by pages, so the
    /// bar only reflects position until a seek arrives.
    @State private var chromeProgress: Double = 0

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var chapterURLs: [URL] = []
    @State private var readRoot: URL = URL(fileURLWithPath: "/")
    @State private var css: String = ""
    @State private var loadFailed = false
    /// A pending TOC jump. SwiftUI cannot reach the coordinator directly, so
    /// the request rides a state value the bridge observes.
    @State private var jumpRequest: (chapter: Int, progression: Double)?
    /// 长按选词的 token 缓存：`TextSelectionInfo` 带不了 EPUB 的 DOM 路径锚点，
    /// 真实事件在这里等 popover 的动作把 token 带回来（与滚动 EPUB 同一套）。
    @State private var selectionTokenCache = EPUBSelectionTokenCache()
    /// 本书已落库的高亮（分页页上画高亮的数据源）。
    @State private var highlightRecords: [HighlightRecord] = []
    /// 笔记动作待输入的那次选择。
    @State private var pendingNoteEvent: ReaderSelectionEvent?
    @State private var noteText = ""
    @State private var showNoteSheet = false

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
        // 页内标题优先（规格 §5.3 / 清单项 16）。
        if let pageHeading, !pageHeading.isEmpty {
            return pageHeading
        }
        // Indexed, never compactMap'd: dropping untitled entries would shift
        // every later title onto the wrong chapter.
        if spineItems.indices.contains(spine),
           let title = spineItems[spine].title, !title.isEmpty {
            return title
        }
        return "\(spine + 1) / \(chapterURLs.count)"
    }

    /// Href → spine 下标：与 EPUBScrollAnchorResolver 同一套容错匹配（去
    /// #fragment、路径后缀、百分号编码）。精确相等会漏掉带 fragment 的
    /// locator，TOC/书签跳转与高亮静默失效。
    private func spineIndex(forHref href: String) -> Int? {
        EPUBScrollAnchorResolver.matchIndex(
            forStoredHref: href,
            spineHrefs: spineItems.map { $0.href }
        )
    }

    /// 每章的 TOC 条目：按 spine href 对到章节，fragment 取 locator.href 的
    /// `#` 之后（依据：规格 §5.3 / 清单项 16）。
    private var chapterHeadingEntries: [[JingyeEPUBHeadingEntry]] {
        spineItems.map { item in
            let target = item.href
            return tocEntries.compactMap { entry -> JingyeEPUBHeadingEntry? in
                guard let href = entry.locator.href else { return nil }
                let parts = href.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                let path = String(parts[0])
                guard path == target || path.hasSuffix("/" + target)
                    || target.hasSuffix("/" + path) else { return nil }
                let fragment = parts.count > 1 ? String(parts[1]) : ""
                return JingyeEPUBHeadingEntry(
                    title: entry.title,
                    fragment: fragment.isEmpty ? nil : fragment
                )
            }
        }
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
                    // 底栏是浮层：显隐不能改分页版面，否则点屏开关底栏会重排、
                    // 页数跳变（34↔29）并"跳/闪"。留白恒定为底栏高度，既
                    // 不重排也不让底栏盖住末行。
                    bottomInset: ReaderBottomChrome.textBottomReserve,
                    pageMargin: settingsStore.typography.pageMargin,
                    jumpRequest: jumpRequest,
                    onJumpApplied: { jumpRequest = nil },
                    onPageChanged: { newPage in
                        page = newPage
                    },
                    onChapterChanged: { spine, pageInChapter, pageCount in
                        if onScreen?.spine != spine { pageHeading = nil }
                        onScreen = (spine, pageInChapter, pageCount)
                        // pageCount == 0：章页数尚未测量，只更新当前章显示，
                        // 不写进度（避免把未测量章存成第 0 页）。
                        if pageCount > 0 {
                            onChapterChanged?(spine, pageInChapter, pageCount)
                        }
                    },
                    onWordSelected: { hit, chapter in
                        handleWordSelection(hit, chapter: chapter)
                    },
                    chapterHighlights: chapterHighlights,
                    chapterHeadings: chapterHeadingEntries,
                    onPageHeading: { pageHeading = $0 }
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
                  let spine = spineIndex(forHref: href)
            else { return }
            jumpToChapter(spine, progression: locator.progression ?? 0)
        }
        .onDisappear {
            // The last page the reader actually saw. Reconstructing it from
            // the local `page` counter would report a page index as if it were
            // a chapter-local position; `onScreen` is written by every turn
            // and by the initial jump.
            if let seen = onScreen, seen.pageCount > 0 {
                onChapterChanged?(seen.spine, seen.pageInChapter, seen.pageCount)
            }
            onLeave?()
        }
        // 切后台就立刻落盘：翻页后的 2s 去抖保存会在 App 挂起前丢掉。
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            if let seen = onScreen, seen.pageCount > 0 {
                onChapterChanged?(seen.spine, seen.pageInChapter, seen.pageCount)
            }
            onLeave?()
        }
        .onChange(of: settingsStore.typography) { _, _ in rebuildCSS() }
        // The paper colour is part of what the pages read; a scheme change
        // rebuilds the stylesheet, and the rebuilt `JingyeEPUBPagedView` hands
        // the new colour to every page it mounts.
        .onChange(of: colorScheme) { _, _ in rebuildCSS() }
        .selectionPopoverPresenter(
            theme: settingsStore.effectiveTheme(for: colorScheme),
            onDismiss: { selectionTokenCache.clear() }
        )
        .task { await loadHighlights() }
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRequested)) { note in
            guard let event = selectionTokenCache.resolve(
                token: note.userInfo?["selectionRequestToken"] as? UUID
            ) else { return }
            createHighlight(
                from: event,
                color: resolveHighlightColor(from: note),
                note: nil
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationRequested)) { note in
            guard let event = selectionTokenCache.resolve(
                token: note.userInfo?["selectionRequestToken"] as? UUID
            ) else { return }
            pendingNoteEvent = event
            noteText = ""
            showNoteSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRemoved)) { note in
            guard let idString = note.object as? String,
                  let highlightId = UUID(uuidString: idString) else { return }
            removeHighlight(highlightId)
        }
        .sheet(isPresented: $showNoteSheet) { noteInputSheet }
    }

    /// 落库的高亮 → 每章要画的列表。锚点是 `.epub(href, cfi, range)`：href 对上
    /// spine 下标即可；没有 DOM 路径范围的（滚动引擎的 Readium 高亮）在分页页
    /// 上画不了，跳过。
    private var chapterHighlights: [Int: [JingyeEPUBHighlight]] {
        var map: [Int: [JingyeEPUBHighlight]] = [:]
        for record in highlightRecords {
            guard case .epub(let href, _, let range)? = record.anchor,
                  !range.startContainerPath.isEmpty,
                  let chapter = spineIndex(forHref: href)
            else { continue }
            map[chapter, default: []].append(
                JingyeEPUBHighlight(
                    id: record.highlightId.uuidString,
                    range: range,
                    color: record.color
                )
            )
        }
        return map
    }

    private func loadHighlights() async {
        guard let container = modelContainer, let fingerprint else { return }
        let persistence = PersistenceActor(modelContainer: container)
        if let records = try? await persistence.fetchHighlights(
            forBookWithKey: fingerprint.canonicalKey
        ) {
            highlightRecords = records
        }
    }

    /// 卡片的高亮/笔记动作 → 落库；`highlightRecords` 一变，页面的高亮随之重画。
    @MainActor
    private func createHighlight(
        from event: ReaderSelectionEvent,
        color: String,
        note: String?
    ) {
        guard let container = modelContainer, let fingerprint else { return }
        guard case .epub(let href, _, _) = event.anchor else { return }
        let locator = Locator(
            bookFingerprint: fingerprint,
            href: href,
            progression: nil,
            totalProgression: nil,
            cfi: "",
            page: nil,
            charOffsetUTF16: nil,
            charRangeStartUTF16: nil,
            charRangeEndUTF16: nil,
            textQuote: event.selectedText,
            textContextBefore: nil,
            textContextAfter: nil
        )
        let anchor = event.anchor
        let selectedText = event.selectedText
        let bookKey = fingerprint.canonicalKey
        Task { @MainActor in
            let persistence = PersistenceActor(modelContainer: container)
            guard let saved = try? await persistence.addHighlight(
                locator: locator,
                anchor: anchor,
                selectedText: selectedText,
                color: color,
                note: note,
                toBookWithKey: bookKey
            ) else { return }
            highlightRecords.append(saved)
        }
    }

    @MainActor
    private func removeHighlight(_ highlightId: UUID) {
        guard let container = modelContainer else { return }
        highlightRecords.removeAll { $0.highlightId == highlightId }
        Task { @MainActor in
            let persistence = PersistenceActor(modelContainer: container)
            try? await persistence.removeHighlight(highlightId: highlightId)
        }
    }

    @ViewBuilder
    private var noteInputSheet: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let event = pendingNoteEvent {
                    Text(event.selectedText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                }
                TextEditor(text: $noteText)
                    .frame(minHeight: 100)
                    .padding(.horizontal)
                Spacer()
            }
            .padding(.top)
            .navigationTitle(Text(L10n.text("annotations.add.note")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.text("backup.cancel")) {
                        showNoteSheet = false
                        pendingNoteEvent = nil
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.text("booksource.save")) {
                        guard let event = pendingNoteEvent else {
                            showNoteSheet = false
                            return
                        }
                        createHighlight(
                            from: event,
                            color: "yellow",
                            note: noteText.isEmpty ? nil : noteText
                        )
                        showNoteSheet = false
                        pendingNoteEvent = nil
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    /// 长按选中的词 → 弹出同款小卡片（颜色 / 笔记 / 翻译 / 问 AI / 阅读）。
    /// 锚点用 DOM 路径（与 EPUB 高亮同一套 XPath），经 token 缓存交给动作端；
    /// `TextSelectionInfo` 的 UTF-16 偏移只是占位（卡片只显示文本）。
    @MainActor
    private func handleWordSelection(_ hit: JingyeEPUBWordSelection, chapter: Int) {
        let href = spineItems.indices.contains(chapter) ? spineItems[chapter].href : ""
        let anchor = AnnotationAnchor.epub(href: href, cfi: "", serializedRange: hit.range)
        let event = ReaderSelectionEvent(
            selectedText: hit.text,
            anchor: anchor,
            sourceRect: hit.rect
        )
        let token = selectionTokenCache.store(event)
        let info = TextSelectionInfo(
            selectedText: hit.text,
            startUTF16: 0,
            endUTF16: hit.text.utf16.count
        )
        SelectionPopoverRequest.post(selection: info, requestToken: token)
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
