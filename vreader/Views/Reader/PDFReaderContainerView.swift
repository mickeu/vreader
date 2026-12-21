// Purpose: SwiftUI container for the PDF reader. Composes the PDFViewBridge
// with loading/error/password overlays, reading progress bar, session chrome,
// and PDF text selection / highlight annotation pipeline.
//
// Key decisions:
// - Owns PDFReaderViewModel lifecycle (close on disappear).
// - Bridge calls ViewModel directly (no delegate protocol needed).
// - Bridge is always mounted; loading/password/error are overlays.
// - Shows password prompt overlay for encrypted PDFs.
// - ReadingProgressBar wired via PDFProgressHelper for page-level scrubbing.
// - Page indicator and session time overlay at bottom.
// - Observes .readerTextSelected for PDF annotation creation via PDFAnnotationBridge.
// - Text selection triggers confirmationDialog with Highlight/Note/Copy actions.
// - "Add Note" opens a TextEditor sheet and persists highlight with note text.
// - Highlights stored in SwiftData (non-destructive — not written into the PDF file).
// - After persisting a highlight, passes anchor to bridge for visible annotation creation.
// - On document open, fetches saved highlights and passes to bridge for restoration.
// - Posts .readerPositionDidChange notification for AI panel live locator.
//
// @coordinates-with: PDFReaderViewModel.swift, PDFViewBridge.swift,
//   PDFPasswordPromptView.swift, ReadingProgressBar.swift, PDFProgressHelper.swift,
//   PDFAnnotationBridge.swift, HighlightPersisting.swift, PDFPageNavigator.swift

#if canImport(UIKit)
import SwiftUI
import SwiftData
import PDFKit
import UIKit

/// Container view for the PDF reader screen.
struct PDFReaderContainerView: View {
    let fileURL: URL
    let viewModel: PDFReaderViewModel
    var modelContainer: ModelContainer?
    var ttsService: TTSService?
    /// Bug #198: settings store threaded so the PDFView gutter background can
    /// flip to match the current reader theme (Feature #60 WI-11: the
    /// 5-theme `ReaderPalette` — Paper / Sepia / Dark / OLED / Photo).
    /// Optional to preserve source-compatibility for existing callers; nil
    /// means the bridge falls back to PDFKit's default gutter color.
    var settingsStore: ReaderSettingsStore?

    @State var password: String = ""
    @State var submittedPassword: String?
    @State var passwordAttemptId: Int = 0
    @State var restoredPage: Int?
    @State var readingProgress: Double = 0
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) var colorScheme
    @Environment(ReaderChromeState.self) var chrome
    /// Pending PDF text selection event for highlight action menu.
    @State var pendingSelectionEvent: ReaderSelectionEvent?
    /// 长按选字的 token 缓存：卡片只带文本，真实事件（含 PDF 锚点）在这里等动作
    /// 把 token 带回来（与 EPUB 同一套 `EPUBSelectionTokenCache` 形状）。
    @State private var selectionTokenCache = EPUBSelectionTokenCache()
    /// Saved highlights to restore as visible annotations when the document loads.
    @State var savedHighlightRecords: [HighlightRecord]?
    /// Pending highlight to create as a visible annotation after persist.
    @State var pendingHighlightPayload: PDFHighlightNotificationPayload?
    /// Incremented each time a new highlight is persisted, triggers updateUIView.
    @State var pendingHighlightId: Int = 0
    /// Whether the note input sheet is visible.
    @State var showNoteSheet = false
    /// Phase R4: highlight renderer and coordinator.
    ///
    /// Internal (not `private`) so the DEBUG-only `pdf-highlight` verification
    /// observer in `PDFReaderContainerView+DebugBridgePDFHighlight.swift` can
    /// read the renderer's `document` — the live, already-unlocked
    /// `PDFDocument` the reader is showing — to derive the selected text under
    /// a rect (Codex Gate-4 round-2 MEDIUM 1) instead of reloading from URL.
    @State var highlightRenderer = PDFHighlightRenderer()
    @State var highlightCoordinator: HighlightCoordinator?
    /// Text input for the note being added.
    @State var noteText = ""
    /// Temporary search highlight text quote for navigating to search results (bug #43).
    /// Set when receiving .readerNavigateToLocator with textQuote, cleared after display.
    @State private var searchHighlightText: String?
    /// Page navigator for tap zone integration (WI-B09).
    @State private var pageNavigator = PDFPageNavigator()

    // MARK: - Feature #56 WI-13: bilingual reading state
    //
    // The PDF below-page bilingual translation panel — the entire
    // user-visible bilingual surface for PDF (PDF can't reflow page
    // glyphs, so the interlinear renderer used by EPUB/Foliate/TXT/MD
    // doesn't apply). State threading mirrors TXT/MD/EPUB containers.
    //
    // The actual lifecycle, helpers, and `.safeAreaInset` panel
    // composition live in `PDFReaderContainerView+Bilingual.swift`.

    @State var bilingualViewModel: BilingualReadingViewModel?
    @State var showBilingualSetupSheet: Bool = false
    @State var bilingualSetupState: BilingualSetupSheetState = .defaultValue
    /// Feature #99 WI-4: the setup sheet's frame (first-enable vs
    /// edit) + the edit frame's cached-language inputs + the
    /// generation-stamped fetch (a superseded presentation's completion
    /// is dropped).
    @State var bilingualSetupMode: BilingualSetupSheetMode = .firstEnable
    @State var bilingualCachedLanguages: Set<String> = []
    @State var bilingualCachedLanguagesFetcher = BilingualCachedLanguagesFetcher()
    /// Per-session collapsed presentation of the panel — false means
    /// the body is visible. Resets on book re-open (not persisted).
    @State var bilingualPanelCollapsed: Bool = false

    var body: some View {
        ZStack {
            // Bug #214 / GH #834: scope `pdfReaderContainer` to the PDF
            // content bridge ONLY. A container `.accessibilityIdentifier`
            // propagates onto every descendant accessibility element;
            // applied to the whole `body` ZStack it clobbered
            // `ReaderBottomChrome`'s toolbar buttons (`readerDisplayButton`
            // / `readerNotesButton`). Scoped to just the bridge it must
            // also NOT reach the password / loading / error overlays —
            // those carry their own identifiers (`pdfPasswordField`,
            // `pdfReaderLoading`, `pdfReaderError`, …) and stay separate
            // ZStack siblings. Same fix as Bug #209 / GH #804 Cause B for
            // TXT/MDReaderContainerView.
            Group {
                // Bridge is always mounted so PDFDocument stays loaded
                PDFViewBridge(
                    url: fileURL,
                    restorePage: restoredPage,
                    password: submittedPassword,
                    passwordAttemptId: passwordAttemptId,
                    viewModel: viewModel,
                    highlightRecords: savedHighlightRecords,
                    pendingHighlight: pendingHighlightPayload,
                    pendingHighlightId: pendingHighlightId,
                    searchHighlightText: searchHighlightText,
                    highlightRenderer: highlightRenderer,
                    theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
                    // Bug #239 — gate side-tap → page-turn dispatch in the
                    // bridge's tap recognizer on the current layout. PDF's
                    // singlePageContinuous display means scroll is the
                    // default mode; in `.paged` layout the left/right
                    // zones produce `.readerNextPage` / `.readerPreviousPage`
                    // (PDFPageNavigator's observer turns the PDFKit page).
                    layout: settingsStore?.epubLayout,
                    pageTurnAnimation: settingsStore?.pageTurnAnimation ?? .slide
                )
                .ignoresSafeArea(edges: .bottom)
                .accessibilityIdentifier("pdfReaderContent")
            }
            .accessibilityIdentifier("pdfReaderContainer")
            // Feature #56 WI-13: PDF below-page bilingual translation panel.
            // PDFKit's `autoScales = true` reflows the page rendering for
            // the new available height automatically.
            .safeAreaInset(edge: .bottom) {
                bilingualPanelInset
            }

            // Overlays on top of the bridge — separate ZStack siblings so
            // `pdfReaderContainer` does not propagate onto their own
            // identifiers (Bug #214).
            if viewModel.needsPassword {
                passwordOverlay
            }

            if viewModel.isLoading {
                loadingOverlay
            }

            if let errorMessage = viewModel.errorMessage, !viewModel.isDocumentLoaded {
                errorOverlay(message: errorMessage)
            }

            // Feature #60 WI-6b: shared bottom chrome (scrubber +
            // labels + toolbar). Hidden when TTS is active to avoid
            // overlap (bug #97).
            if viewModel.isDocumentLoaded && chrome.bottomBarVisible
                && (ttsService?.state ?? .idle) == .idle {
                bottomOverlay
            }
        }
        // Feature #64 WI-7: a tap on a persisted PDF highlight annotation
        // opens the unified cross-format highlight-action popover (color /
        // note / copy / share / delete) — superseding feature #55's note
        // preview and feature #53's long-press delete `UIMenu`. `mutating`
        // is the PDF `HighlightCoordinator`.
        .unifiedHighlightPopoverPresenterIfAvailable(
            modelContainer: modelContainer,
            bookFingerprintKey: viewModel.bookFingerprintKey,
            mutating: highlightCoordinator,
            theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default
        )
        .task {
            viewModel.beginLoading()
            BookOpenCache.shared.setActiveBook(viewModel.bookFingerprintKey)
        }
        .onDisappear {
            // A cached book stays loaded so re-entry renders immediately.
            // Only close when the cache no longer holds this book; the cache
            // closes it on eviction.
            let isCached = BookOpenCache.shared.contains(viewModel.bookFingerprintKey)
            guard !isCached else { return }
            let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
            Task {
                await viewModel.close()
                // `close()` releases the reader's document; a cached book has
                // to keep it, or re-entry pays the parse again.
                if !isCached { viewModel.dropCachedDocument() }
                if bgTaskID != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskID)
                }
            }
        }
        .onDisappear {
            BookOpenCache.shared.clearActiveBook(ifMatching: viewModel.bookFingerprintKey)
            BookOpenCache.shared.releaseDeferred(for: viewModel.bookFingerprintKey)
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background, .inactive:
                let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
                Task {
                    await viewModel.onBackground()
                    if bgTaskID != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTaskID)
                    }
                }
            case .active:
                viewModel.onForeground()
            @unknown default:
                break
            }
        }
        .task(id: viewModel.isDocumentLoaded) {
            if viewModel.isDocumentLoaded {
                // PERF: Restore position first (needed for display), defer the rest
                restoredPage = await viewModel.restorePosition()
                pageNavigator.totalPages = viewModel.totalPages
                if let page = restoredPage {
                    pageNavigator.syncCurrentPage(page)
                }
                // Defer: session, lastOpened, highlights — don't block content
                Task {
                    try? viewModel.startSession()
                    await viewModel.updateLastOpened()
                    if let container = modelContainer {
                        let persistence = PersistenceActor(modelContainer: container)
                        highlightCoordinator = HighlightCoordinator(
                            renderer: highlightRenderer,
                            persistence: persistence,
                            bookFingerprintKey: viewModel.bookFingerprintKey
                        )
                        let records = try? await persistence.fetchHighlights(
                            forBookWithKey: viewModel.bookFingerprintKey
                        )
                        if let records, !records.isEmpty {
                            savedHighlightRecords = records
                        }
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerBookmarkRequested)) { _ in
            guard let container = modelContainer, viewModel.isDocumentLoaded else { return }
            let persistence = PersistenceActor(modelContainer: container)
            let locator = viewModel.makeCurrentLocator()
            Task {
                do {
                    try await persistence.addBookmark(
                        locator: locator,
                        title: nil,
                        toBookWithKey: viewModel.bookFingerprintKey
                    )
                    HapticFeedbackProvider().triggerLightImpact()
                } catch {}
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNextPage)) { _ in
            guard viewModel.isDocumentLoaded else { return }
            pageNavigator.nextPage()
            let page = pageNavigator.currentPage
            restoredPage = page
            viewModel.pageDidChange(to: page)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerPreviousPage)) { _ in
            guard viewModel.isDocumentLoaded else { return }
            pageNavigator.previousPage()
            let page = pageNavigator.currentPage
            restoredPage = page
            viewModel.pageDidChange(to: page)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNavigateToLocator)) { notification in
            guard let locator = notification.object as? Locator,
                  let page = locator.page else { return }
            restoredPage = page
            viewModel.pageDidChange(to: page)
            // Show search highlight at the match location (bug #43)
            if let textQuote = locator.textQuote,
               !textQuote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                searchHighlightText = textQuote
            }
        }
        .onChange(of: viewModel.currentPageIndex) { _, newPage in
            readingProgress = PDFProgressHelper.progressForPage(
                currentPageIndex: newPage,
                totalPages: viewModel.totalPages
            )
            // Keep page navigator in sync with PDFView scroll (WI-B09)
            pageNavigator.syncCurrentPage(newPage)
            // Notify ReaderContainerView of the live position for AI panel.
            let locator = viewModel.makeCurrentLocator()
            NotificationCenter.default.post(
                name: .readerPositionDidChange, object: locator
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerTextSelected)) { notification in
            guard let event = notification.object as? ReaderSelectionEvent else { return }
            pendingSelectionEvent = event
            // 选字 → 同款小卡片（颜色 / 笔记 / 翻译 / 问 AI / 阅读），不用系统
            // confirmationDialog。锚点在 token 缓存里，动作靠 token 取回。
            let token = selectionTokenCache.store(event)
            let info = TextSelectionInfo(
                selectedText: event.selectedText,
                startUTF16: 0,
                endUTF16: event.selectedText.utf16.count
            )
            SelectionPopoverRequest.post(selection: info, requestToken: token)
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRequested)) { note in
            guard let event = selectionTokenCache.resolve(
                token: note.userInfo?["selectionRequestToken"] as? UUID
            ) else { return }
            pendingSelectionEvent = event
            if let container = modelContainer {
                handleHighlightAction(
                    event: event,
                    container: container,
                    color: resolveHighlightColor(from: note)
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationRequested)) { note in
            guard let event = selectionTokenCache.resolve(
                token: note.userInfo?["selectionRequestToken"] as? UUID
            ) else { return }
            pendingSelectionEvent = event
            noteText = ""
            showNoteSheet = true
        }
        // Bug #88: re-render highlights after annotation import
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightsDidImport)) { _ in
            if let coordinator = highlightCoordinator {
                Task { await coordinator.restoreAll() }
            }
        }
        // Phase R4b: delegate highlight removal to coordinator (fixes bug #87)
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRemoved)) { notification in
            guard let idString = notification.object as? String,
                  let highlightId = UUID(uuidString: idString) else { return }
            if let coordinator = highlightCoordinator {
                Task { await coordinator.handleRemoval(highlightId: highlightId) }
            } else {
                // Fallback: direct renderer removal
                highlightRenderer.remove(id: highlightId)
            }
            savedHighlightRecords?.removeAll { $0.highlightId == highlightId }
        }
        .selectionPopoverPresenter(
            theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
            onDismiss: { selectionTokenCache.clear() }
        )
        .sheet(isPresented: $showNoteSheet) {
            pdfNoteInputSheet
        }
        // Feature #56 WI-13: lazy bilingual VM construction, More-menu
        // toggle observer, retry / open-AI-tab observers, setup-sheet
        // presentation. See `PDFReaderContainerView+Bilingual.swift`.
        .modifier(bilingualSurfacesModifier)
        // Feature #99 WI-4: keyed re-entry — present the edit-framed
        // translation-settings sheet.
        .bilingualTranslationSettingsObserver(
            bookFingerprintKey: viewModel.bookFingerprintKey
        ) { handleTranslationSettingsRequest(bookTitle: $0) }
        // Feature #17: DEBUG-only `pdf-highlight` verification-harness observer.
        // Release builds get an `EmptyModifier` stub (see
        // `PDFReaderContainerView+DebugBridgePDFHighlight.swift`).
        .modifier(debugBridgePDFHighlightObserverModifier)
    }

}
#endif
