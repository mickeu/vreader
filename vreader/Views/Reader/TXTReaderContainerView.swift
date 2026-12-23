// Purpose: SwiftUI container for the TXT reader. Composes the TXTTextViewBridge
// (small files) or TXTChunkedReaderBridge (large files) with loading/error overlays.
// Supports chapter-based display when a TXTChapterIndex is available (WI-6).
//
// Key decisions:
// - Owns TXTReaderViewModel lifecycle (open on appear, close on disappear).
// - Delegates scroll/selection events from bridge to ViewModel.
// - Shows loading spinner during file open.
// - Shows error message on failure.
// - Passes theme config to bridge (font size, line spacing).
// - Builds NSAttributedString on a background thread to avoid blocking the main
//   thread for large files. The bridge receives the pre-built attributed string.
// - Files over `largeFileThreshold` UTF-16 code units use chunked rendering
//   (UITableView) to avoid TextKit 1 glyph storage blowup.
// - Chapter-based display: when currentChapterText is available, displays just
//   the current chapter via TXTTextViewBridge (fast — chapter is ~5-50KB).
//   Falls back to full-text path when no chapter index is available.
// - Book-level progress shown in bottom overlay using ChapterProgressCalculator.
//
// @coordinates-with: TXTReaderViewModel.swift, TXTTextViewBridge.swift,
//   TXTChunkedReaderBridge.swift, TXTTextChunker.swift, TXTAttributedStringBuilder.swift,
//   ChapterProgressCalculator.swift, TXTChapterIndex.swift

#if canImport(UIKit)
import SwiftUI
import SwiftData
import UIKit

/// Container view for the TXT reader screen.
struct TXTReaderContainerView: View {
    let fileURL: URL
    let viewModel: TXTReaderViewModel
    var settingsStore: ReaderSettingsStore?
    var modelContainer: ModelContainer?
    var ttsService: TTSService?
    /// TOC entries from regex detection — used for chapter progress in legacy mode (bug #31).
    var tocEntries: [TOCEntry] = []

    @Environment(\.scenePhase) private var scenePhase
    /// Drives attributed-string rebuild on Light/Dark switch so the body text
    /// recolors (dark: white, light: black) immediately.
    @Environment(\.colorScheme) private var colorScheme
    /// Mirrors ReaderContainerView's chrome toggle so the bottom overlay hides with the nav bar.
    /// Bug #284: `internal` (was `private`) so `TXTReaderContainerView+Paged.swift`
    /// can read it for the chrome-aware paged viewport + indicator de-dup.
    /// Top chrome belongs to ReaderContainerView and is always retained. This
    /// local flag controls only the TXT bottom reading-settings chrome.
    @State var isChromeVisible = true
    @Environment(ReaderChromeState.self) var chrome
    /// The reading band the paged host last laid out. Kept here because it is
    /// the property the paginator must cut against — one number, one source.
    @State var lastBandSize: CGSize = .zero
    /// Serializes layout changes. The setting can publish more than once while
    /// SwiftUI is reconciling its picker; only the newest canonical offset may
    /// be allowed to reconfigure the renderer.
    @State private var isApplyingLayoutChange = false
    @State private var queuedLayoutChange: EPUBLayoutPreference?
    /// Canonical document-global UTF-16 anchor captured before a renderer swap.
    /// Page numbers are local to a paginator and must never cross this boundary.
    @State private var pendingPageModeSwitchOffset: Int?
    /// Suppresses stale scroll callbacks emitted by the outgoing surface.
    @State private var scrollTrackingSuppressed = false

    /// Files with more UTF-16 code units than this use chunked rendering.
    static let largeFileThreshold = 500_000

    /// Pre-built attributed string for small files, constructed off the main thread.
    @State private var preparedAttrString: NSAttributedString?
    /// True while the attributed string is being built for the first time.
    /// Subsequent rebuilds (e.g., settings changes) keep old content visible.
    @State private var isBuildingInitialAttrString = false
    /// Owns background construction started by this container. A superseding
    /// rebuild and view disappearance both cancel it before new work begins.
    @State private var attributedRebuildTask: Task<Void, Never>?
    /// Pre-split chunks for large files.
    @State private var textChunks: [String]?
    /// Cumulative UTF-16 start offsets per chunk.
    @State private var chunkStartOffsets: [Int]?
    /// Captured scroll position for one-shot restore. Set once after file opens.
    /// Using @State breaks the observation cycle that caused bug #15/#17:
    /// reading viewModel.currentOffsetUTF16 in body created a feedback loop.
    /// Bug #284: `internal` (was `private`) so the paged extension reads it
    /// for first-paginate position restore.
    @State var initialRestoreOffset: Int?
    /// Navigation target from search results. Updated via notification.
    @State private var scrollToOffset: Int?
    // Bug #154 / GH #443: previously declared local @State `highlightRange` and
    // `highlightIsTemporary` were orphans — `ReaderNotificationModifier`'s
    // `.readerNavigateToLocator` handler writes `uiState.highlightRange` /
    // `uiState.highlightIsTemporary` (TextReaderUIState), so the bridge
    // wiring below reads from `uiState` directly. MDReaderContainerView was
    // already correctly wired; only TXT regressed.
    /// Pending annotation info for the "Add Note" flow (bug #44).
    @State private var pendingAnnotationInfo: TextSelectionInfo?
    /// Text input for the annotation note.
    @State private var annotationNoteText: String = ""

    /// Pre-built attributed string for chapter-based display (WI-6).
    /// Bug #284: `internal` (was `private`) so the paged extension paginates it.
    @State var chapterAttrString: NSAttributedString?
    /// `chapterAttrString` 对应的章号；换章文本尚未重建时不把新章的 jump 交给旧页源。
    @State var chapterAttrChapter: Int = -1
    @State private var chapterScrollFraction: Double = 0

    /// Bug #284 / GH #1261: when a paged cross-chapter turn fires, the VM loads
    /// the adjacent chapter asynchronously; this queues which page the
    /// freshly-loaded chapter should land on once it re-paginates. Cleared by
    /// `repaginatePagedChapter`. Nil except during a cross-chapter transition.
    @State var pendingPagedLanding: TXTPagedLanding?

    /// 邻章页表（章号 → 已排好版的页表）：只在临近章界时备好——离章界还有
    /// 两页以上就作废，免得每次翻页都把邻章切一遍。系统那一笔手势在章界
    /// 直接翻进邻章的真实页，页表就这样交过去。
    @State var neighbourSources: [Int: JingyeTextPagedView] = [:]
    /// 备邻章页表时用的输入指纹（章号/版式/转换/双语/阅读带）。变了就全部作废。
    @State var neighbourPlan: String = ""
    /// 页表作废计数：在途的预处理结果对不上就丢掉。
    @State var neighbourPlanGeneration: Int = 0
    /// 正在排版的邻章，避免同一章重复起任务。
    @State var neighbourPreparing: Set<Int> = []
    /// 系统那一笔已经翻进邻章，正在等 viewModel 把那一章装上。
    @State var landingChapterInFlight: Int?
    /// 跨章落地的结算结果（viewModel 是否真的换到了目标章）。写进状态、
    /// 随 representable 更新交给桥：确认了旧页表才撒手，失败则退回旧章。
    @State var chapterLandingSettlement: TXTChapterLandingSettlement?
    /// 结算令牌：同一次加载只结算一次，重复更新不再触发。
    @State var chapterLandingToken: Int = 0

    // MARK: - Shared UI State (Phase R3) + Highlight Coordination (Phase R4)
    @State var uiState = TextReaderUIState()
    @State var highlightRenderer: TextHighlightRenderer?
    @State var highlightCoordinator: HighlightCoordinator?
    @State var ttsHighlightCoordinator: TTSHighlightCoordinator?

    // MARK: - Feature #56 WI-12: bilingual reading state
    //
    // Owned here so SwiftUI's lifecycle frees the VM on container
    // teardown. The actual wiring (lazy init, setup-sheet, More-menu
    // observer) lives in `TXTReaderContainerView+Bilingual.swift`.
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

    /// Feature #56 WI-12b: the current chapter's bilingual display segment
    /// map. Identity when bilingual is off (the rendered string IS the
    /// source string); a non-identity interleaved map when bilingual is on
    /// and the current unit has cached translations. Every TXT display-
    /// offset touchpoint (highlight ranges, scroll-to-offset, selection)
    /// routes through this map via `BilingualOffsetRouter`. Defaults to
    /// identity-zero so an off-mode container still has a well-defined
    /// map for routing.
    @State var bilingualSegmentMap: BilingualDisplaySegmentMap =
        BilingualDisplaySegmentMap.identity(sourceLength: 0)

    /// Feature #56 WI-12b: holds the delegate adapter (when bilingual is
    /// on with a non-identity segment map) that maps display offsets the
    /// bridge reports back to source offsets before forwarding to the
    /// VM. Held here so its lifetime tracks the bridge's; recreated when
    /// `bilingualSegmentMap` changes. `nil` (and the VM is used
    /// directly) when bilingual is effectively off — preserves the
    /// byte-identical pass-through.
    @State var bilingualBridgeDelegate: BilingualTXTBridgeDelegateAdapter?

    /// Whether the loaded text exceeds the large file threshold.
    private var isLargeFile: Bool {
        viewModel.totalTextLengthUTF16 > Self.largeFileThreshold
    }

    /// A cold progressive open may initially hold only a decoded window around
    /// the saved location. It must use the chunked renderer even when that
    /// window is smaller than the legacy large-file threshold.
    private var hasProgressiveWindow: Bool {
        viewModel.continuousLoadedStartUTF16 > 0
    }

    /// Whether the ViewModel has chapter-based display data available.
    private var hasChapterDisplay: Bool {
        viewModel.chapterIndex != nil && viewModel.currentChapterText != nil
    }

    /// A chapter index is the currently implemented unit for genuine TXT page
    /// turns. When it is absent, even with Paged selected, rendering remains
    /// continuous rather than pretending a page navigator exists.
    /// True only when there is TRULY no chapter unit — not while the index is
    /// still being built. Paged with `wantsPagedLayout` set means the index is
    /// on its way; showing the "no chapters" notice for those ~300ms is what
    /// read as the switch being undone, and it won the branch race against
    /// `isPagedChapterMode` below.
    private var isChapterlessPagedFallback: Bool {
        guard settingsStore?.epubLayout == .paged else { return false }
        // Empty file: the index landed and has nothing in it. That is
        // chapterless for real, unlike "the index is still building".
        if let index = viewModel.chapterIndex, index.chapters.isEmpty { return true }
        return viewModel.chapterIndex == nil && !viewModel.wantsPagedLayout
    }

    /// Whether the ViewModel is rendering chaptered TXT as one continuous
    /// scrollable surface (Bug #180 re-scoped fix). Drives the `body` branch.
    private var isContinuousChaptered: Bool {
        // `isPagedMode` first: while the reader is switching to paged and the
        // chapter index is still building, `isContinuousMode` is still true
        // (that is the surface on screen) and this branch would win the race
        // against the paged one — the switch appeared to do nothing and then
        // land back in scrolling.
        !isPagedMode
            && viewModel.isContinuousMode
            && viewModel.continuousChunks != nil
            && viewModel.continuousChunkStartOffsets != nil
    }

    /// Decides whether a chaptered TXT file opens as one continuous scroll
    /// surface (Bug #180) or the legacy single-chapter Paged path.
    /// Scroll layout (and the no-settings default) → continuous.
    static func shouldOpenContinuous(epubLayout: EPUBLayoutPreference?) -> Bool {
        epubLayout != .paged
    }

    /// Composite key that triggers attributed string rebuild when text or config changes.
    /// Uses totalTextLengthUTF16 + totalWordCount (O(1)) instead of text.hashValue (O(n)).
    /// Includes theme colors so theme changes trigger rebuild (bug #29).
    /// Includes currentChapterIdx so chapter navigation triggers rebuild (WI-6).
    /// Includes chineseConversion so conversion changes trigger rebuild (feature #28 WI-A).
    /// Feature #56 WI-12b: includes bilingual on/off + the current unit's
    /// translation-count nonce so a bilingual toggle or fresh translation
    /// landing fires a rebuild of the chapter attrString.
    private var attrStringKey: String {
        let cfg = settingsStore?.txtViewConfig(for: colorScheme) ?? TXTViewConfig()
        return Self.makeAttrStringKey(
            hasText: viewModel.textContent != nil,
            textLen: viewModel.totalTextLengthUTF16,
            wordCount: viewModel.totalWordCount,
            chIdx: viewModel.currentChapterIdx,
            chCount: viewModel.totalChapterCount,
            config: cfg,
            chineseConversion: settingsStore?.chineseConversion ?? .none,
            headingLineLength: viewModel.currentChapterHeadingLineLength,
            bilingualNonce: bilingualNonce,
            appearance: colorScheme == .dark ? "dark" : "light"
        )
    }

    /// Feature #56 WI-12b: a string that changes when bilingual on/off
    /// flips or the current unit's translation count changes. Drives the
    /// `attrStringKey` rebuild so the chapter attrString re-renders the
    /// moment a prefetch lands.
    /// 邻章页表预处理（Paged 扩展）也要读它来算作废指纹。
    var bilingualNonce: String {
        guard let vm = bilingualViewModel, vm.isEnabled else { return "off" }
        // Look up the unit by current chapter index — matches the TXT
        // adapter's identity.
        let unitValue = String(viewModel.currentChapterIdx)
        let unit = TranslationUnitID(kind: .txtChapterIndex, value: unitValue)
        let count = vm.translations(for: unit)?.count ?? 0
        return "on-\(unitValue)-\(count)"
    }

    /// Extracted for testability (feature #28 WI-A). Internal so
    /// `TXTReaderContainerViewChineseConversionTests` can call directly.
    ///
    /// Feature #68: `config.accentColor` / `config.chapterHeadingColor`
    /// are hashed in so a theme switch that changes only those re-fires
    /// the `.task(id:)` and rebuilds the chapter (live theme switching).
    /// `headingLineLength` is included so two chapters that share an
    /// index value across a re-open still rebuild.
    internal static func makeAttrStringKey(
        hasText: Bool,
        textLen: Int,
        wordCount: Int,
        chIdx: Int,
        chCount: Int,
        config: TXTViewConfig,
        chineseConversion: ChineseConversionDirection,
        headingLineLength: Int = 0,
        bilingualNonce: String = "off",
        appearance: String = "light"
    ) -> String {
        // Every color the attributed string ITSELF paints with is in the key.
        // Leaving them out is why a theme change kept the old page until the
        // book was reopened.
        // Only the three colors the attributed string itself paints with.
        // `backgroundColor` is deliberately absent: it is the view's paper, a
        // texture is a `UIColor(patternImage:)` that resolves no RGBA, and a
        // non-RGBA fallback in the key would make it flutter on every pass —
        // the repagination loop `dynamicReaderColor` documents. The paper is
        // re-applied by the views themselves (`JingyePagedTextView` compares the
        // whole config, the bridge re-applies the background on config change).
        let palette = "\(Self.colorComponent(config.textColor))"
            + "/\(Self.colorComponent(config.accentColor))"
            + "/\(Self.colorComponent(config.chapterHeadingColor))"
        return "\(hasText)-\(textLen)-\(wordCount)-ch\(chIdx)/\(chCount)-\(config.fontSize)-\(config.fontName ?? "sys")-\(config.lineSpacing)-\(config.paragraphSpacing)-\(config.pageMargin)-\(config.letterSpacing)-\(config.firstLineIndentCharacters)-hl\(headingLineLength)-\(chineseConversion.rawValue)-bi\(bilingualNonce)-app\(appearance)-pl\(palette)"
    }

    /// Stable `UIColor` → key-component conversion. `UIColor.hashValue` is not
    /// a render identity (two equal colors can hash apart across passes, and
    /// `description` embeds a pointer for pattern colors), so only the resolved
    /// RGBA in 1/1000 steps is used. A color that resolves no RGBA collapses to
    /// one constant: the key must NEVER contain a per-pass varying string, or
    /// the `.task(id:)` rebuild fires forever.
    internal static func colorComponent(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        // Resolve first: an unresolved dynamic colour would key every scheme
        // as "0.0.0.0" and the rebuild never fires when the scheme flips.
        guard color.resolvedColor(with: UITraitCollection.current)
            .getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return "pattern"
        }
        let f = { (v: CGFloat) in Int((v * 1000).rounded()) }
        return "\(f(r)).\(f(g)).\(f(b)).\(f(a))"
    }

    var body: some View {
        // Bug #284: split into the content stack + presenter modifiers
        // (`decoratedContentStack`) and the trailing notification/lifecycle
        // modifier chain (here) so neither expression alone exceeds the Swift
        // type-checker's complexity budget. Adding the paged-chapter branch to
        // the previously-monolithic `body` pushed it over the limit; splitting
        // the chain at this seam keeps both halves type-checkable.
        contentWithLifecycle
        // Bug #132: wire TTS sentence highlight + auto-scroll. Coordinator
        // is instantiated in `.task` above; this observation drives its
        // entry point.
        .onChange(of: ttsService?.currentOffsetUTF16) { _, newOffset in
            guard let newOffset, let coordinator = ttsHighlightCoordinator else { return }
            if let text = viewModel.textContent {
                coordinator.ensureConfigured(text: text)
            }
            coordinator.updateHighlight(offset: newOffset)
        }
        .onChange(of: ttsService?.state) { _, newState in
            if newState == .idle {
                ttsHighlightCoordinator?.clearHighlight()
            }
        }
        .readerNotificationHandlers(
            deps: makeNotificationDeps(),
            uiState: uiState,
            highlightCoordinator: highlightCoordinator ?? makeNoOpCoordinator()
        )
    }

    // MARK: - Lifecycle-decorated content

    /// `decoratedContentStack` plus the open/rebuild `.task`s, `.onDisappear`
    /// close, and the scroll-progress / scene-phase / page-turn / auto-page-turn
    /// event handlers. Split from `body` (Bug #284) so the trailing TTS +
    /// `.readerNotificationHandlers` modifiers in `body` type-check as a
    /// separate, leaner expression.
    private var contentWithLifecycle: some View {
        decoratedContentStack
            .task {
                await openAndWireOnAppear()
            }
            .task(id: attrStringKey) {
                attributedRebuildTask?.cancel()
                let task = Task { @MainActor in
                    await rebuildAttributedStringForCurrentKey()
                }
                attributedRebuildTask = task
                await task.value
            }
            .onDisappear {
                attributedRebuildTask?.cancel()
                attributedRebuildTask = nil
                // Invalidate any queued 150 ms paged-layout request. A delayed
                // closure must not paginate a detached reader after navigation.
                uiState.scheduledPaginationRequest = nil
                // The turner's Task is not SwiftUI-owned. Stop it explicitly
                // before this container can leave the hierarchy, otherwise its
                // timer may continue advancing/persisting a no-longer-visible
                // reader until the asynchronous ViewModel close completes.
                uiState.autoPageTurner?.stop()
                uiState.onAutoAdvancePersist = nil
                let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
                Task {
                    await viewModel.close()
                    if bgTaskID != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTaskID)
                    }
                }
            }
            // Wire scroll progress to the ReadingProgressBar scrubber (bug #31).
            .onChange(of: viewModel.currentOffsetUTF16) { _, _ in
                updateChapterScrollFraction()
            }
            .onChange(of: viewModel.currentChapterIdx) { _, newValue in
                updateChapterScrollFraction()
                // 从别处（目录/书签/TTS）跳到别的章后，之前排队的换章 landing
                // 已经作废；留着会永远卡住后续切章（守卫按 pendingPagedLanding == nil 拦）。
                if let landing = pendingPagedLanding,
                   landing.targetChapterIndex != newValue {
                    pendingPagedLanding = nil
                }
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
            .onReceive(NotificationCenter.default.publisher(for: .readerContentDoubleTapped)) { _ in
                // The parent owns the always-visible top bar. Ordinary taps
                // retain their normal routing (center chrome handling or page
                // turns) and must not independently toggle TXT bottom chrome.
                // The centre third is the only tap a scrolling TXT surface
                // reports, so pausing here covers both layouts.
                uiState.autoPageTurner?.pause()
            }
            .onReceive(NotificationCenter.default.publisher(for: .readerNextPage)) { _ in
                guard isPagedMode else { return }
                if isPagedChapterMode {
                    turnChapter(by: 1)
                } else {
                    handlePagedNextPage()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .readerPreviousPage)) { _ in
                guard isPagedMode else { return }
                if isPagedChapterMode {
                    turnChapter(by: -1)
                } else {
                    handlePagedPreviousPage()
                }
            }
            .onChange(of: settingsStore?.autoPageTurn) { _, newValue in
                // Bug #131: live-apply the autoPageTurn toggle.
                uiState.updateAutoPageTurner(
                    enabled: newValue ?? false,
                    isPagedMode: isPagedMode,
                    interval: settingsStore?.autoPageTurnInterval ?? 5.0
                )
            }
            .onChange(of: settingsStore?.autoPageTurnInterval) { _, _ in
                // Bug #131: re-apply interval changes for an already-running turner.
                guard settingsStore?.autoPageTurn == true else { return }
                uiState.updateAutoPageTurner(
                    enabled: true,
                    isPagedMode: isPagedMode,
                    interval: settingsStore?.autoPageTurnInterval ?? 5.0
                )
            }
            .onChange(of: settingsStore?.epubLayout) { _, newLayout in
                // Layout switches must take effect without leaving the reader.
                // The open path picks continuous-vs-chapter ONCE, so re-open in
                // the new mode and restore the reading position.
                Task { await applyLayoutChange(newLayout) }
            }
    }

    /// Re-opens the book in the layout the user just picked, keeping the
    /// current reading position. Mirrors the `open()` branch on
    /// `shouldOpenContinuous(epubLayout:)`.
    @MainActor
    private func applyLayoutChange(_ newLayout: EPUBLayoutPreference?) async {
        // Coalesce SwiftUI's repeated settings publications. A queued switch
        // captures its own offset only after the active handoff has released the
        // old renderer, preventing stale callbacks from overwriting it.
        guard !isApplyingLayoutChange else {
            queuedLayoutChange = newLayout
            return
        }
        isApplyingLayoutChange = true
        defer {
            isApplyingLayoutChange = false
            if let queued = queuedLayoutChange {
                queuedLayoutChange = nil
                Task { await applyLayoutChange(queued) }
            }
        }

        let wantContinuous = Self.shouldOpenContinuous(epubLayout: newLayout)
        DiagLog.write("layout switch want=\(wantContinuous) current=\(viewModel.isContinuousMode)")

        guard viewModel.textContent != nil else {
            DiagLog.write("layout switch skipped: no book loaded yet")
            return
        }
        guard wantContinuous != viewModel.isContinuousMode else { return }

        // Canonical UTF-16 document offset is the sole handoff currency. For
        // paged mode the VM translates it through the chapter index into a
        // chapter-local offset; for scrolling it remains document-global.
        let canonicalOffset = viewModel.currentOffsetUTF16
        pendingPageModeSwitchOffset = canonicalOffset
        scrollTrackingSuppressed = true
        defer { scrollTrackingSuppressed = false }

        guard let result = viewModel.switchPageMode(
            to: newLayout, atCanonicalOffset: canonicalOffset
        ) else { return }
        switch result {
        case .rebuilt:
            if wantContinuous {
                // 离开分页：丢弃旧 navigator，切回分页时必须按新锚点重建。
                uiState.autoPageTurner?.stop()
                uiState.pageNavigator = nil
                uiState.pageNavigatorChapterIndex = nil
                uiState.pagedCurrentPage = 0
                uiState.visiblePageCount = 0
                uiState.scrollToOffset = canonicalOffset
            }
            pendingPageModeSwitchOffset = nil
        case .indexPending:
            // The paged surface will consume currentOffsetUTF16 after the
            // background index arrives; keep the canonical anchor intact.
            break
        case .unavailable:
            pendingPageModeSwitchOffset = nil
            DiagLog.write("layout switch: paged rebuild unavailable")
        }
    }

    // MARK: - Content Stack

    /// The ZStack content (selector + overlays) decorated with the
    /// selection-popover / highlight-popover / bilingual / DebugBridge
    /// presenter modifiers. Split out of `body` (Bug #284) so the body's
    /// trailing lifecycle/notification modifier chain type-checks as a
    /// separate expression.
    private var decoratedContentStack: some View {
        ZStack {
            // Bug #209 / GH #804: scope the `txtReaderContainer` identifier to
            // the content subtree so it does not clobber `ReaderBottomChrome`'s
            // toolbar button identifiers (a sibling ZStack child).
            readerContentGroup
                .accessibilityIdentifier("txtReaderContainer")
                .accessibilityValue(readerAccessibilityValue)
                .accessibilityHint(chapterlessPagedFallbackAccessibilityHint ?? "")

            chapterTitleOverlay
            bottomChromeOverlay
        }
        // Feature #60 WI-7c2: present `SelectionPopoverView` (WI-7a) when a
        // long-press selection finishes. Theme falls back to `.paper` when no
        // settings store is wired (preview / tests).
        .selectionPopoverPresenter(theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default)
        // Feature #64 WI-6: a tap on a highlight opens the unified
        // highlight-action popover. `mutating` is the TXT `HighlightCoordinator`.
        .unifiedHighlightPopoverPresenterIfAvailable(
            modelContainer: modelContainer,
            bookFingerprintKey: viewModel.bookFingerprintKey,
            mutating: highlightCoordinator,
            theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default
        )
        // Feature #56 WI-12: bilingual reading surfaces (separate extension).
        .modifier(bilingualSurfacesModifier)
        // Feature #99 WI-4: keyed re-entry — present the edit-framed
        // translation-settings sheet.
        .bilingualTranslationSettingsObserver(
            bookFingerprintKey: viewModel.bookFingerprintKey
        ) { handleTranslationSettingsRequest(bookTitle: $0) }
        // Bug #237 — DebugBridge highlight-driver observer (DEBUG-only).
        .modifier(debugBridgeHighlightObserverModifier)
    }

    // MARK: - Content Selector

    /// The multi-branch content selector for the TXT reader (loading / error /
    /// continuous / paged-chapter / scroll-chapter / chunked / small-file).
    /// Extracted from `body` (Bug #284) so the branch logic and the body's
    /// modifier chain are type-checked as separate expressions — adding the
    /// paged-chapter branch otherwise pushed the combined `body` expression
    /// past the Swift type-checker's complexity limit.
    @ViewBuilder
    private var readerContentGroup: some View {
        if (viewModel.isLoading && viewModel.textContent == nil) || isBuildingInitialAttrString {
            loadingView
        } else if let errorMessage = viewModel.errorMessage,
                  viewModel.textContent == nil && viewModel.currentChapterText == nil {
            errorView(message: errorMessage)
        } else if isContinuousChaptered,
                  let chunks = viewModel.continuousChunks,
                  let offsets = viewModel.continuousChunkStartOffsets {
            // Bug #180: chaptered TXT in Scroll layout renders as one
            // continuous scrollable surface (the chunked UITableView fed the
            // whole book). Chapter awareness is layered via
            // TXTChapterOffsetIndex; chapter boundaries are invisible in the
            // scroll flow.
            continuousChapteredReaderContent(chunks: chunks, offsets: offsets)
        } else if isChapterlessPagedFallback {
            // Paged TXT needs a chapter index for a real navigator. Preserve
            // readable continuous content until chapterless pagination exists.
            chapterlessPagedFallbackView
        } else if isPagedChapterMode {
            // One paged surface for BOTH animations: 仿真 and 平移 differ only
            // in the page controller's transition style. Two separate paged
            // implementations is what made "switch mode" fragile.
            //
            // No `chapterText` unwrap here: mid-switch the index is still
            // building, so the text does not exist yet. Requiring it dropped
            // the reader back into scrolling for the ~300ms the index took.
            // The surface draws its own spinner when it has no pages yet.
            curlPagedReaderContent(
                text: viewModel.currentChapterText ?? "",
                attributedText: chapterAttrString ?? NSAttributedString(string: ""),
                scheme: colorScheme
            )

        } else if let chapterText = viewModel.currentChapterText,
                  let attrStr = chapterAttrString {
            // Chapter-based display (WI-6) — scroll single-chapter path.
            chapterReaderContent(text: chapterText, attributedText: attrStr)
        } else if viewModel.currentChapterText != nil {
            // Chapter text available but attributed string still building
            loadingView
        } else if viewModel.textContent != nil && (isLargeFile || hasProgressiveWindow) {
            // Large file / cold progressive window → chunked renderer (fallback when no chapter index)
            if let chunks = textChunks, let offsets = chunkStartOffsets {
                chunkedReaderContent(chunks: chunks, offsets: offsets)
            } else {
                loadingView
            }
        } else if let text = viewModel.textContent, let attrStr = preparedAttrString {
            // Legacy: small file → single UITextView (fallback when no chapter index)
            readerContent(text: text, attributedText: attrStr)
        } else if viewModel.textContent != nil {
            loadingView
        } else {
            Color.clear
        }
    }

    /// Chapterless TXT has no safe page-boundary model yet. Keep its existing
    /// continuous reader visible and explain the fallback instead of yielding a
    /// blank/inert paged canvas.
    @ViewBuilder
    private var chapterlessPagedFallbackView: some View {
        // The notice floats OVER the text instead of sitting above it in a
        // VStack: as a sibling it pushed the first line down by its own height,
        // so this fallback was the one surface that ignored the fixed first-line
        // position.
        ZStack(alignment: .top) {
            if viewModel.textContent != nil && isLargeFile,
               let chunks = textChunks, let offsets = chunkStartOffsets {
                chunkedReaderContent(chunks: chunks, offsets: offsets)
            } else if let text = viewModel.textContent, let attrStr = preparedAttrString {
                readerContent(text: text, attributedText: attrStr)
            } else {
                loadingView
            }

            Text(L10n.text("reader.txt.no.chapters.continuous.notice"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
                .padding(.horizontal, 12)
                .glassEffect(.regular, in: Capsule())
                .padding(.top, ReaderTextMetrics.firstLineTop)
                .allowsHitTesting(false)
                .accessibilityIdentifier("txtPagedFallbackNotice")
        }
    }

    // MARK: - Overlays
    //
    // Extracted from `body`'s ZStack (Bug #284) so the ZStack stays a small
    // three-child expression and the long trailing modifier chain has type-
    // checker budget to spare.

    /// Top overlay: chapter title (WI-6).
    @ViewBuilder
    private var chapterTitleOverlay: some View {
        if hasChapterDisplay, let title = viewModel.currentChapterTitle, !title.isEmpty {
            VStack {
                ChapterTitleOverlay(title: title, settingsStore: settingsStore)
                Spacer()
            }
        }
    }

    /// Bottom overlay for session time, progress, and scrubber (bug #33,
    /// WI-004b). Shown when text or chapter text is loaded and TTS is idle
    /// (bug #97). Feature #60 WI-6b: the shared `ReaderBottomChrome`.
    @ViewBuilder
    private var bottomChromeOverlay: some View {
        if (viewModel.textContent != nil || viewModel.currentChapterText != nil)
            && !viewModel.isLoading && chrome.bottomBarVisible
            && (ttsService?.state ?? .idle) == .idle {
            if hasChapterDisplay {
                ReaderBottomChrome(
                    theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
                    progress: $chapterScrollFraction,
                    onSeek: { seekValue in
                        guard let chapters = viewModel.chapterIndex?.chapters,
                              viewModel.currentChapterIdx < chapters.count else { return }
                        let chapter = chapters[viewModel.currentChapterIdx]
                        // Bug #312: a scrubber seek pins its landing line to the
                        // top edge, like a TOC/chapter jump — not the search headroom.
                        uiState.scrollSnapToTop = true
                        let target = Self.chapterScrubberGlobalOffset(
                            seekValue: seekValue, chapter: chapter
                        )
                        uiState.scrollToOffset = target
                        // Paged layout has no scroll view to move: the same
                        // destination has to be handed to the visible pager as
                        // a chapter-local page jump.
                        seekPagedSurface(globalOffset: target)
                    },
                    // Real chapters only: the reader's index also carries
                    // synthetic splits, so counting it here said "21" for a
                    // book whose Contents lists 9. The TOC is the single
                    // source of truth for what a chapter IS.
                    leadingLabel: realChapterLabel,
                    // Feature #101: the trailing slot is the pages readout
                    // (chapter-local page in paged mode, scroll percent
                    // otherwise); session time lives inside the time readout.
                    trailingLabel: chapterPagesReadout,
                    timeTrailingLabel: viewModel.timeReadoutDisplay,
                    chapterLine: txtChapterLine,
                    bookFingerprintKey: viewModel.bookFingerprintKey,
                    perBookBaseURL: PerBookSettingsStore.baseURL,
                )
            } else {
                ReaderBottomChrome(
                    theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
                    progress: $chapterScrollFraction,
                    onSeek: { seekValue in
                        // Bug #312: a scrubber seek pins its landing line to the
                        // top edge, like a TOC/chapter jump — not the search headroom.
                        uiState.scrollSnapToTop = true
                        // If TOC entries exist, seek within current chapter
                        if tocChapterProgress != nil {
                            let chapterLen = tocChapterLength
                            let localTarget = Int(seekValue * Double(chapterLen))
                            let globalTarget = tocChapterStartOffset + localTarget
                            uiState.scrollToOffset = globalTarget
                            seekPagedSurface(globalOffset: globalTarget)
                        } else {
                            let charOffset = ScrollProgressHelper.charOffsetFromProgress(
                                progress: seekValue,
                                totalLengthUTF16: viewModel.totalTextLengthUTF16
                            )
                            uiState.scrollToOffset = charOffset
                        }
                    },
                    leadingLabel: ScrollProgressHelper.readingProgressLabel(chapterScrollFraction),
                    // Feature #101: book-level percent as the pages readout
                    // (the leading shows the TOC-chapter fraction when TOC
                    // entries exist); session time moved into the time readout.
                    // Scroll layout: the real page position when the paginator
                    // could measure the chapter, otherwise the book percentage.
                    trailingLabel: (isPagedMode
                        ? nil
                        : scrollPageReadout)
                        ?? ScrollProgressHelper.readingProgressLabel(
                            viewModel.totalProgression ?? 0),
                    timeTrailingLabel: viewModel.timeReadoutDisplay,
                    chapterLine: txtChapterLine,
                    bookFingerprintKey: viewModel.bookFingerprintKey,
                    perBookBaseURL: PerBookSettingsStore.baseURL,
                )
            }
        }
    }

    /// Feature #101: the chapter-mode readout for the trailing chrome slot.
    /// Paged TXT shows the chapter-local page position; scrolling TXT shows a
    /// human-readable read percentage (or the completed state).
    /// Scroll layout has no paginator of its own, so the page readout is
    /// derived from where the reader is: paginate the chapter once at the
    /// current text size and viewport, then find the page that holds the
    /// top-of-screen offset. Cleared whenever either input changes.
    @State private var scrollPageSample: (charsPerPage: Int, total: Int)?
    @State private var scrollPageReadout: String?


    private var chapterPagesReadout: String {
        // 以屏上分页器（Core Text）的页数为准：TextKit navigator 的切页不同，
        // 它的 totalPages 常多一页/差一页（底栏显示 6 页而实际 5 页的来源）。
        if isPagedMode, uiState.visiblePageCount > 0 {
            return String(
                format: L10n.text("reader.txt.page.progress %lld %lld", comment: ""),
                // %lld reads a `long long` off the varargs list; an Int does not.
                Int64(min(uiState.pagedCurrentPage + 1, uiState.visiblePageCount)),
                Int64(uiState.visiblePageCount)
            )
        }
        return ScrollProgressHelper.readingProgressLabel(chapterScrollFraction)
    }

    // MARK: - On-Appear Open + Wiring

    /// Opens the file (continuous or chapter-based), captures the restore
    /// offset, and wires the highlight renderer / coordinator + TTS coordinator.
    /// Extracted from the body's `.task` closure (Bug #284) so the body's
    /// modifier chain stays within the Swift type-checker's complexity budget.
    /// Behavior is unchanged.
    @MainActor
    private func openAndWireOnAppear() async {
        // Bug #258 / GH #1125: install the auto-page-turn position-persist
        // side-effect before pagination creates the turner.
        uiState.onAutoAdvancePersist = { [weak viewModel] offset in
            guard let offset, let viewModel, !scrollTrackingSuppressed else { return }
            viewModel.updateScrollPosition(charOffsetUTF16: offset, immediate: true)
        }
        // PERF: open already called by TXTReaderHost — skip if content loaded.
        if viewModel.textContent == nil && viewModel.currentChapterText == nil {
            // A book reopened while its first load is still running shares the
            // cached model. Waiting here keeps the second reader from driving
            // a second open against the same instance.
            guard !viewModel.isOpening else { return }
            // Bug #180: Scroll layout opens continuous; Paged keeps the legacy
            // single-chapter open path (now wired for cross-chapter paging).
            // Text first, chapter index in the background: the reader is
            // readable from the moment the decode lands, instead of waiting for
            // a whole-book TOC scan it does not need to draw the first line.
            await viewModel.openProgressive(
                url: fileURL, layout: settingsStore?.epubLayout
            )
        }
        // Bug #180 / GH #30: continuous restores a document-global offset;
        // chapter (Paged) mode captures the chapter-LOCAL offset.
        if viewModel.isContinuousMode {
            initialRestoreOffset = viewModel.currentOffsetUTF16
        } else if viewModel.isChapterMode {
            initialRestoreOffset = viewModel.currentChapterLocalUTF16
        } else {
            initialRestoreOffset = viewModel.currentOffsetUTF16
        }
        // Bug #160: wire the renderer + HighlightCoordinator so gesture-driven
        // highlights reach the real PersistenceActor (mirrors MD).
        let renderer = TextHighlightRenderer(uiState: uiState)
        highlightRenderer = renderer
        if let tts = ttsService, ttsHighlightCoordinator == nil {
            ttsHighlightCoordinator = TTSHighlightCoordinator(ttsService: tts, uiState: uiState)
        }
        if let container = modelContainer {
            let persistence = PersistenceActor(modelContainer: container)
            let coordinator = HighlightCoordinator(
                renderer: renderer,
                persistence: persistence,
                bookFingerprintKey: viewModel.bookFingerprintKey
            )
            highlightCoordinator = coordinator
            await coordinator.restoreAll()
        }
    }

    // MARK: - Attributed String Rebuild

    /// 把一章正文排成显示用属性串（章节起始排版 + 简繁转换 + 双语合成）。
    /// 当前章的重建与邻章页表预处理共用这一条路径：两边拿到的字符串逐字
    /// 相同，换章接管页表之后 SwiftUI 那一帧的文本比对才会判定「没变」，
    /// 不会把刚接管的邻章页表重切一遍。
    @MainActor
    func buildChapterDisplay(
        chapterText: String,
        chapterIndex: Int,
        config: TXTViewConfig,
        conversion: ChineseConversionDirection
    ) async -> (
        attributed: NSAttributedString,
        segmentMap: BilingualDisplaySegmentMap,
        displayText: String
    )? {
        let rawTitle = viewModel.chapterIndex.flatMap { index -> String? in
            index.chapters.indices.contains(chapterIndex) ? index.chapters[chapterIndex].title : nil
        }
        let headingLineLength = TXTReaderViewModel.headingLineLength(
            chapterText: chapterText, chapterTitle: rawTitle
        )
        let typographedAttrString: NSAttributedString
        let displayText: String
        if chapterText.utf16.count < 10_000 {
            // Small chapter: build synchronously. SimpTradTransform is 1:1
            // UTF-16 for BMP CJK; offsets stay valid.
            displayText = conversion != .none
                ? TextMapper.apply(transforms: [SimpTradTransform(direction: conversion)], to: chapterText).text
                : chapterText
            typographedAttrString = TXTAttributedStringBuilder.buildChapterStart(
                text: displayText, config: config,
                headingLineLength: headingLineLength
            )
        } else {
            // The detached closure returns the converted display text
            // alongside the typography result so the #1218 debug post can
            // run on the main actor after the cancel check.
            let result = await Task.detached(priority: .userInitiated) { () -> (wrapped: SendableAttributedString, displayText: String)? in
                guard !Task.isCancelled else { return nil }
                let converted = conversion != .none
                    ? TextMapper.apply(transforms: [SimpTradTransform(direction: conversion)], to: chapterText).text
                    : chapterText
                guard !Task.isCancelled else { return nil }
                let wrapped = TXTAttributedStringBuilder.buildChapterStartSendable(
                    text: converted, config: config,
                    headingLineLength: headingLineLength
                )
                return Task.isCancelled ? nil : (wrapped, converted)
            }.value
            guard !Task.isCancelled, let result else { return nil }
            typographedAttrString = result.wrapped.value
            displayText = result.displayText
        }
        // Feature #56 WI-12b: interleave bilingual translation runs when on
        // for this chapter. Off-mode is a byte-identical identity pass-through.
        let unit = TranslationUnitID(kind: .txtChapterIndex, value: String(chapterIndex))
        let composed = BilingualDisplayPipeline.compose(
            sourceAttributed: typographedAttrString,
            unit: unit,
            viewModel: bilingualViewModel
        )
        guard !Task.isCancelled else { return nil }
        return (composed.attributedString, composed.segmentMap, displayText)
    }

    /// Rebuilds the rendered attributed string for the current `attrStringKey`
    /// (chapter text / config / conversion / bilingual nonce). Extracted from
    /// the `.task(id:)` closure (Bug #284) so the body's modifier chain stays
    /// within the Swift type-checker's complexity budget. Behavior is unchanged.
    @MainActor
    private func rebuildAttributedStringForCurrentKey() async {
        guard !Task.isCancelled else { return }
        // Bug #180: in continuous mode the chunked UITableView builds per-cell
        // attributed strings lazily; no whole-document or per-chapter
        // NSAttributedString is built here.
        if viewModel.isContinuousMode {
            // Bug #1218 / #1230: surface the converted joined chunk text to the
            // DebugBridge probe (per-chunk conversion matches the rendered cells).
            #if DEBUG
            let conv = settingsStore?.chineseConversion ?? .none
            let rendered = (viewModel.continuousChunks ?? [])
                .map { TXTChunkedReaderBridge.renderedChunkText($0, conversion: conv) }
                .joined()
            postRenderedTextForDebug(rendered)
            #endif
            return
        }

        let config = settingsStore?.txtViewConfig(for: colorScheme) ?? TXTViewConfig()
        let conversion = settingsStore?.chineseConversion ?? .none

        // Chapter-based path (WI-6): build attributed string for current chapter only.
        if let chapterText = viewModel.currentChapterText {
            let isInitial = chapterAttrString == nil
            if isInitial { isBuildingInitialAttrString = true }
            defer { if isInitial { isBuildingInitialAttrString = false } }
            guard let display = await buildChapterDisplay(
                chapterText: chapterText,
                chapterIndex: viewModel.currentChapterIdx,
                config: config,
                conversion: conversion
            ) else { return }
            #if DEBUG
            postRenderedTextForDebug(display.displayText)
            #endif
            // The .task(id:) can already be cancelled (chapter or settings
            // moved on while this build ran); writing the stale string and
            // asking for a cut would then land behind the newer one.
            chapterAttrString = display.attributed
            chapterAttrChapter = viewModel.currentChapterIdx
            // The paged surface can only cut pages once this string exists:
            // the surface is entered on the layout intent alone, so a fresh
            // build is the first moment that has both new text and a settled
            // band. Firing from an onChange of the build key would run BEFORE
            // this assignment and paginate the previous chapter.
            requestPagedRepaginationForCurrentChapter(attributedText: display.attributed)
            bilingualSegmentMap = display.segmentMap
            bilingualBridgeDelegate = Self.makeBilingualDelegateIfNeeded(
                map: display.segmentMap, wrapping: viewModel
            )
            return
        }

        // Legacy full-text path (no chapter index)
        guard let rawText = viewModel.textContent else { return }

        if rawText.utf16.count > Self.largeFileThreshold {
            // Large file: split into chunks (no attributed string built here).
            let isInitial = textChunks == nil
            if isInitial { isBuildingInitialAttrString = true }
            defer { if isInitial { isBuildingInitialAttrString = false } }

            let splitResult = await Task.detached(priority: .userInitiated) { () -> ([String], [Int])? in
                guard !Task.isCancelled else { return nil }
                let text = conversion != .none
                    ? TextMapper.apply(transforms: [SimpTradTransform(direction: conversion)], to: rawText).text
                    : rawText
                guard !Task.isCancelled else { return nil }
                let chunks = TXTTextChunker.split(text: text, targetChunkSize: 16384)
                var offsets: [Int] = []
                offsets.reserveCapacity(chunks.count)
                var cumulative = 0
                for chunk in chunks {
                    guard !Task.isCancelled else { return nil }
                    offsets.append(cumulative)
                    cumulative += chunk.utf16.count
                }
                return (chunks, offsets)
            }.value
            guard !Task.isCancelled, let splitResult else { return }
            textChunks = splitResult.0
            chunkStartOffsets = splitResult.1
            #if DEBUG
            postRenderedTextForDebug(splitResult.0.joined())
            #endif
        } else {
            // Small file: build full attributed string.
            let isInitial = preparedAttrString == nil
            if isInitial { isBuildingInitialAttrString = true }
            defer { if isInitial { isBuildingInitialAttrString = false } }

            let built = await Task.detached(priority: .userInitiated) { () -> (wrapped: SendableAttributedString, text: String)? in
                guard !Task.isCancelled else { return nil }
                let text = conversion != .none
                    ? TextMapper.apply(transforms: [SimpTradTransform(direction: conversion)], to: rawText).text
                    : rawText
                guard !Task.isCancelled else { return nil }
                let wrapped = TXTAttributedStringBuilder.buildSendable(text: text, config: config)
                return Task.isCancelled ? nil : (wrapped, text)
            }.value
            guard !Task.isCancelled, let built else { return }
            let wrapped = built.wrapped
            #if DEBUG
            postRenderedTextForDebug(built.text)
            #endif
            // Feature #56 WI-12b: legacy small-file path; nil unit when no
            // chapter index → identity pass-through.
            let unit: TranslationUnitID? = {
                guard viewModel.chapterIndex != nil else { return nil }
                return TranslationUnitID(
                    kind: .txtChapterIndex,
                    value: String(viewModel.currentChapterIdx)
                )
            }()
            let composed = BilingualDisplayPipeline.compose(
                sourceAttributed: wrapped.value,
                unit: unit,
                viewModel: bilingualViewModel
            )
            preparedAttrString = composed.attributedString
            bilingualSegmentMap = composed.segmentMap
            bilingualBridgeDelegate = Self.makeBilingualDelegateIfNeeded(
                map: composed.segmentMap, wrapping: viewModel
            )
        }
    }

    // MARK: - Notification Dependencies

    private func makeNotificationDeps() -> ReaderNotificationDeps {
        let container = modelContainer
        return ReaderNotificationDeps(
            bookFingerprintKey: viewModel.bookFingerprintKey,
            bookFingerprint: viewModel.bookFingerprint,
            bookmarkPersistence: container.map { PersistenceActor(modelContainer: $0) } ?? NoOpBookmarkStore(),
            highlightPersistence: container.map { PersistenceActor(modelContainer: $0) } ?? NoOpHighlightStore(),
            annotationPersistence: container.map { PersistenceActor(modelContainer: $0) } ?? NoOpAnnotationStore(),
            locatorFactory: { [viewModel] fp, start, end, _ in
                // Bug #180 WI-7: in continuous mode the bridge reports
                // document-global selection offsets, so the locator is built
                // with the global `txtRange` branch — no chapter-local hop.
                if viewModel.isContinuousMode {
                    return LocatorFactory.txtRange(
                        fingerprint: fp,
                        charRangeStartUTF16: start,
                        charRangeEndUTF16: end,
                        sourceText: viewModel.textContent
                    )
                }
                let chapters = viewModel.chapterIndex?.chapters ?? []
                let idx = viewModel.currentChapterIdx
                let chapter = idx >= 0 && idx < chapters.count ? chapters[idx] : nil
                return Self.makeLocatorForTXT(
                    fingerprint: fp,
                    localStart: start,
                    localEnd: end,
                    chapterText: viewModel.currentChapterText,
                    chapterGlobalStart: chapter?.globalStartUTF16 ?? 0,
                    isChapterMode: viewModel.isChapterMode
                )
            },
            sourceText: { [viewModel] in viewModel.textContent },
            makeCurrentLocator: { [viewModel] in viewModel.makeLocator() },
            onNavigate: { [viewModel] offset in
                // Bug #180 WI-6: in continuous mode every navigation target is
                // a document-global offset — TOC tap, bookmark, search hit all
                // resolve to a scroll offset. The chapter is derived afterward
                // from where the scroll lands; no text swap.
                if viewModel.isContinuousMode {
                    uiState.scrollToOffset = offset
                } else {
                    // Bug #234: a Paged-mode TOC tap resolves to its chapter by
                    // the tapped entry's unique document-global offset, never by
                    // a chapter-title string match — duplicate / empty TXT
                    // chapter titles made the old title match land on the wrong
                    // chapter.
                    Task { await viewModel.navigateToTOCTap(globalOffsetUTF16: offset) }
                }
            },
            hapticFeedback: HapticFeedbackProvider()
        )
    }

    #if DEBUG
    /// Bug #1218: post the current chapter's rendered (post-Simp→Trad) text on
    /// `.debugBridgeRenderedTextChanged` so the DebugBridge probe can surface
    /// it via the `txt-content` command. iOS 26 SwiftUI flattens the chunked
    /// TXT reader's inner cells into the container, whose accessibility VALUE
    /// is the load-bearing `restoredOffset:…` state probe, so CU-free XCUITest
    /// cannot read the rendered content directly — which blocks Feature #28's
    /// conversion verification. `ReaderContainerView`'s observer writes the
    /// text onto the active probe when the `fingerprintKey` matches. The key is
    /// the VM's `bookFingerprintKey` (== `DocumentFingerprint.canonicalKey`),
    /// matching `book.fingerprintKey` in `ReaderContainerView`.
    private func postRenderedTextForDebug(_ displayText: String) {
        NotificationCenter.default.post(
            name: .debugBridgeRenderedTextChanged,
            object: nil,
            userInfo: [
                "fingerprintKey": viewModel.bookFingerprintKey,
                "text": displayText
            ]
        )
    }
    #endif

    // MARK: - Subviews

    @ViewBuilder
    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(L10n.text("reader.loading.u.2026"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("txtReaderLoading")
    }

    private func errorView(message: String) -> some View {
        // Field diag: the reader's error banner has to leave a trace, otherwise
        // "it says it cannot open" cannot be told apart from a stuck spinner.
        let _ = DiagLog.write(
            "txt ERROR VIEW shown msg=\(message) loading=\(viewModel.isLoading) text=\(viewModel.textContent != nil) chapter=\(viewModel.currentChapterText != nil)"
        )
        return VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .accessibilityIdentifier("txtReaderError")
    }

    @ViewBuilder
    private func readerContent(text: String, attributedText: NSAttributedString) -> some View {
        // Feature #56 WI-12b: route source-domain offsets through the
        // bilingual segment map for the legacy small-file path. Identity
        // map (bilingual off) is a byte-identical pass-through.
        let bilingualScroll: Int? = {
            guard let raw = uiState.scrollToOffset ?? scrollToOffset else { return nil }
            return BilingualOffsetRouter.displayOffset(forSourceOffset: raw, map: bilingualSegmentMap)
        }()
        // Codex Gate-4 H1: restore-offset is a source-domain position —
        // route through the segment map so a reopen lands on the
        // display position of the saved source paragraph rather than
        // jumping to the same numeric offset (which lands wrong when a
        // synthetic translation block precedes the saved position).
        let bilingualRestore: Int? = initialRestoreOffset.map {
            BilingualOffsetRouter.displayOffset(forSourceOffset: $0, map: bilingualSegmentMap)
        }
        let bilingualTemp = Self.routeNSRange(uiState.highlightRange, map: bilingualSegmentMap)
        let bilingualPersisted = Self.routePersisted(uiState.persistedHighlightRanges, map: bilingualSegmentMap)
        let bilingualLookup = Self.routeLookup(uiState.persistedHighlightLookup, map: bilingualSegmentMap)
        // Bug #179: the bridge sums a top safe-area inset into
        // `textContainerInset.top` so the first line clears the Dynamic Island
        // / status bar. The parent `ReaderContainerView` applies
        // `.ignoresSafeArea(edges: .top)` for chrome-overlay layout, so
        // `proxy.safeAreaInsets.top` from a GeometryReader nested here is
        // unreliable — it returns 0 momentarily on first render before
        // layout measures (REOPENED scenario A) and stays 0 across the
        // chapter-nav rebuild (REOPENED scenario B) until SwiftUI has
        // measured the new view identity. `ReaderSafeAreaResolver` reads
        // the device-level truth from `UIWindow.safeAreaInsets.top` and
        // takes the larger of the two — bridging the GeometryReader race
        // without over-insetting when the device actually has a 0 top
        // safe area (landscape, non-DI device).
        GeometryReader { proxy in
            TXTTextViewBridge(
                text: text,
                attributedText: attributedText,
                config: settingsStore?.txtViewConfig(for: colorScheme) ?? TXTViewConfig(),
                restoreOffset: bilingualRestore,
                scrollToOffset: bilingualScroll,
                snapToTop: uiState.scrollSnapToTop,
                highlightRange: bilingualTemp,
                highlightIsTemporary: uiState.highlightIsTemporary,
                highlightNonce: uiState.highlightNonce,
                persistedHighlights: bilingualPersisted,
                persistedHighlightLookup: bilingualLookup,
                onTemporaryHighlightCleared: { [uiState] in
                    // Bug #154 / GH #443 (Codex audit): the bridge expired the
                    // temporary search highlight — drop it from the model too
                    // so a later font/theme re-render can't re-paint it.
                    uiState.highlightRange = nil
                },
                safeAreaTopInset: ReaderSafeAreaResolver.topInsetWithFallback(proxy.safeAreaInsets.top),
                // Feature #56 WI-12b: when bilingual is on, route the
                // bridge's display-domain delegate calls through the
                // adapter back to source domain so the VM persists
                // positions in document source coordinates. Off-mode
                // returns nil and the VM is used directly.
                delegate: bilingualBridgeDelegate ?? viewModel,
                // Codex Gate-4 H2: selection-action notifications
                // (Highlight / Note / Define / Translate) need
                // routing from display-domain to source-domain. The
                // bridge threads this map into TXTBridgeShared so
                // every posted `TextSelectionInfo` carries source-
                // domain offsets even with bilingual on.
                bilingualSegmentMap: bilingualSegmentMap,
                // Bug #239 — gate side-tap → page-turn dispatch in the
                // bridge's tap recognizer on the current layout. Paged
                // surfaces produce `.readerNextPage` / `.readerPreviousPage`
                // for left/right zones; on scroll surfaces the side zones are
                // inert and only the centre column toggles the chrome.
                layout: settingsStore?.epubLayout
            )
        }
        .ignoresSafeArea(edges: .bottom)
        .accessibilityIdentifier("txtReaderContent")
    }

    // MARK: - Chapter-Based Content (WI-6)

    /// Renders the current chapter text via TXTTextViewBridge.
    /// Same bridge as full-text mode — just receives chapter text instead of full file.
    @ViewBuilder
    private func chapterReaderContent(
        text: String,
        attributedText: NSAttributedString
    ) -> some View {
        let highlights = Self.chapterLocalHighlightRanges(
            persistedGlobalRanges: uiState.persistedHighlightRanges,
            tempGlobalRange: uiState.highlightRange,
            chapterIndex: viewModel.currentChapterIdx,
            chapters: viewModel.chapterIndex?.chapters ?? []
        )
        // Bug #202: chapter mode also needs the UUID-keyed lookup, translated
        // to chapter-local offsets. Without this the bridge's
        // `handleContentTap` hit-test always returns nil and the tap falls
        // through to chrome-toggle instead of opening the inline edit/delete
        // menu (Feature #53 acceptance criterion (a) for TXT).
        let chapterLookup = TXTChapterHighlightHelper.lookupForChapter(
            chapterIndex: viewModel.currentChapterIdx,
            chapters: viewModel.chapterIndex?.chapters ?? [],
            globalLookup: uiState.persistedHighlightLookup
        )
        let chapters = viewModel.chapterIndex?.chapters ?? []
        let localScrollOffset = Self.chapterLocalScrollOffset(
            globalOffset: uiState.scrollToOffset,
            chapterIndex: viewModel.currentChapterIdx,
            chapters: chapters
        )
        // Feature #56 WI-12b: route every source-domain offset through
        // `BilingualOffsetRouter` so the bridge receives display-domain
        // offsets when bilingual is on. Identity-map mode (bilingual off)
        // is a byte-identical pass-through.
        let bilingualScroll = localScrollOffset.map {
            BilingualOffsetRouter.displayOffset(forSourceOffset: $0, map: bilingualSegmentMap)
        }
        // Codex Gate-4 H1: restore-offset is also a source-domain
        // position — route it through the segment map so reopen lands
        // on the right paragraph in display coordinates.
        let bilingualRestore: Int? = initialRestoreOffset.map {
            BilingualOffsetRouter.displayOffset(forSourceOffset: $0, map: bilingualSegmentMap)
        }
        let bilingualTemp = Self.routeNSRange(highlights.temp, map: bilingualSegmentMap)
        let bilingualPersisted = Self.routePersisted(highlights.persisted, map: bilingualSegmentMap)
        let bilingualLookup = Self.routeLookup(chapterLookup, map: bilingualSegmentMap)
        // Bug #179: see readerContent above. The chapter-nav rebuild path
        // (REOPENED scenario B) was a primary repro for this — when
        // `chapterAttrString = nil` swaps to `loadingView` then back to the
        // bridge, SwiftUI creates a fresh `TXTTextViewBridge` whose first
        // `makeUIView` call runs before the GeometryReader has measured.
        // `ReaderSafeAreaResolver.topInsetWithFallback` keeps the inset
        // correct across that race.
        GeometryReader { proxy in
            TXTTextViewBridge(
                text: text,
                attributedText: attributedText,
                config: settingsStore?.txtViewConfig(for: colorScheme) ?? TXTViewConfig(),
                restoreOffset: bilingualRestore,
                scrollToOffset: bilingualScroll,
                snapToTop: uiState.scrollSnapToTop,
                highlightRange: bilingualTemp,
                highlightIsTemporary: uiState.highlightIsTemporary,
                highlightNonce: uiState.highlightNonce,
                persistedHighlights: bilingualPersisted,
                persistedHighlightLookup: bilingualLookup,
                onTemporaryHighlightCleared: { [uiState] in
                    // Bug #154 / GH #443 (Codex audit): the bridge expired the
                    // temporary search highlight — drop it from the model too
                    // so a later font/theme re-render can't re-paint it.
                    uiState.highlightRange = nil
                },
                safeAreaTopInset: ReaderSafeAreaResolver.topInsetWithFallback(proxy.safeAreaInsets.top),
                // Feature #56 WI-12b: see readerContent — route the
                // bridge's display-domain delegate calls through the
                // adapter when bilingual is on.
                delegate: bilingualBridgeDelegate ?? viewModel,
                bilingualSegmentMap: bilingualSegmentMap,
                // Bug #239 — see readerContent: gate side-tap → page-turn
                // dispatch on the current paged/scroll layout.
                layout: settingsStore?.epubLayout
            )
        }
        .ignoresSafeArea(edges: .bottom)
        .accessibilityIdentifier("txtReaderChapterContent")
    }

    // MARK: - Bilingual offset routing helpers (Feature #56 WI-12b)
    //
    // The router/adapter/delegate helpers live in
    // `TXTReaderContainerView+Bilingual.swift` to keep this file under
    // the file-size budget (rule 50 §9). See that file for the routing
    // functions called by the bridge-config sites above.

    // MARK: - Legacy Subviews

    @ViewBuilder
    private func chunkedReaderContent(chunks: [String], offsets: [Int]) -> some View {
        let chunkIdx = Self.chunkIndex(for: initialRestoreOffset ?? 0, in: offsets)
        let intraFraction: CGFloat? = {
            guard let idx = chunkIdx, let offset = initialRestoreOffset else { return nil }
            let chunkStart = offsets[idx]
            let nextStart = idx + 1 < offsets.count ? offsets[idx + 1] : viewModel.totalTextLengthUTF16
            let chunkLen = nextStart - chunkStart
            guard chunkLen > 0 else { return nil }
            return CGFloat(offset - chunkStart) / CGFloat(chunkLen)
        }()

        // Bug #179: lift the first chunk below the Dynamic Island. See
        // readerContent above — same fallback applies to the chunked bridge
        // (large-file path) for the same GeometryReader-vs-makeUIView race.
        GeometryReader { proxy in
            TXTChunkedReaderBridge(
                chunks: chunks,
                config: settingsStore?.txtViewConfig(for: colorScheme) ?? TXTViewConfig(),
                restoreChunkIndex: chunkIdx,
                restoreIntraChunkOffset: intraFraction,
                delegate: viewModel,
                chunkStartOffsets: offsets,
                scrollToOffset: uiState.scrollToOffset ?? scrollToOffset,
                scrollSnapToTop: uiState.scrollSnapToTop,
                highlightRange: uiState.highlightRange,
                highlightIsTemporary: uiState.highlightIsTemporary,
                highlightNonce: uiState.highlightNonce,
                persistedHighlights: uiState.persistedHighlightRanges,
                persistedHighlightLookup: uiState.persistedHighlightLookup,
                onTemporaryHighlightCleared: { [uiState] in
                    // Bug #154 / GH #443 (Codex audit): the bridge expired the
                    // temporary search highlight — drop it from the model too
                    // so a later font/theme re-render can't re-paint it.
                    uiState.highlightRange = nil
                },
                safeAreaTopInset: ReaderSafeAreaResolver.topInsetWithFallback(proxy.safeAreaInsets.top),
                // Bug #239 — gate side-tap → page-turn dispatch in the
                // chunked bridge's tap recognizer on the current layout.
                layout: settingsStore?.epubLayout
            )
        }
        .ignoresSafeArea(edges: .bottom)
        .accessibilityIdentifier("txtReaderChunkedContent")
    }

    // MARK: - Continuous Chaptered Content (Bug #180)

    /// Renders chaptered TXT in Scroll layout as one continuous scrollable
    /// surface — the chunked `UITableView` fed the whole book, with the
    /// chapter-offset index layered for progress + chapter derivation.
    ///
    /// WI-7: highlights stay document-global end-to-end. The chunked bridge's
    /// `chunkStartOffsets` ARE document-global, so persisted highlights /
    /// lookup pass straight through with NO chapter-local translation — the
    /// bridge's existing chunk-offset math handles cross-chunk (and therefore
    /// cross-chapter) ranges.
    @ViewBuilder
    private func continuousChapteredReaderContent(
        chunks: [String], offsets: [Int]
    ) -> some View {
        GeometryReader { proxy in
            TXTChunkedReaderBridge(
                chunks: chunks,
                config: settingsStore?.txtViewConfig(for: colorScheme) ?? TXTViewConfig(),
                // Bug #1230 / GH #1230: the scroll-layout / continuous chaptered
                // path is the DEFAULT reading experience — convert the rendered
                // text here so Simplified→Traditional applies (Feature #28).
                chineseConversion: settingsStore?.chineseConversion ?? .none,
                delegate: viewModel,
                chunkStartOffsets: offsets,
                scrollToOffset: uiState.scrollToOffset ?? scrollToOffset,
                scrollSnapToTop: uiState.scrollSnapToTop,
                highlightRange: uiState.highlightRange,
                highlightIsTemporary: uiState.highlightIsTemporary,
                highlightNonce: uiState.highlightNonce,
                persistedHighlights: uiState.persistedHighlightRanges,
                persistedHighlightLookup: uiState.persistedHighlightLookup,
                onTemporaryHighlightCleared: { [uiState] in
                    // Bug #154 / GH #443 (Codex audit): the bridge expired the
                    // temporary search highlight — drop it from the model too
                    // so a later font/theme re-render can't re-paint it.
                    uiState.highlightRange = nil
                },
                safeAreaTopInset: ReaderSafeAreaResolver.topInsetWithFallback(proxy.safeAreaInsets.top),
                chapterOffsetIndex: viewModel.chapterOffsetIndex,
                restoreGlobalOffset: viewModel.continuousRestoreGlobalOffset,
                // Bug #239 — gate side-tap → page-turn dispatch on the
                // current paged/scroll layout (continuous chaptered TXT
                // ships in scroll mode, so its side taps are inert and only
                // the centre column toggles the chrome).
                layout: settingsStore?.epubLayout
            )
        }
        .ignoresSafeArea(edges: .bottom)
        .accessibilityIdentifier("txtReaderContinuousContent")
        // The page readout is a viewport-level fact: it needs the size the
        // text is laid out in and the offset the reader is at, both of which
        // are only known after layout.
        .background {
            GeometryReader { proxy in
                Color.clear
                    // Layout work: only when the text, the type, or the box
                    // changes. Scrolling must never trigger this.
                    .task(id: Self.scrollReadoutLayoutKey(
                        size: proxy.size,
                        config: settingsStore?.txtViewConfig(for: colorScheme),
                        length: viewModel.totalTextLengthUTF16,
                        chromeVisible: chrome.bottomBarVisible
                    )) {
                        scrollPageSample = Self.scrollPageSample(
                            text: viewModel.currentChapterText,
                            config: settingsStore?.txtViewConfig(for: colorScheme),
                            viewport: proxy.size,
                            chromeVisible: chrome.bottomBarVisible
                        )
                        updateScrollPageReadout()
                    }
                    // Lookup only: a page index out of the cached list. The
                    // chrome flip is NOT observed here — it is part of the
                    // task key above, and rebuilding is the only correct
                    // answer to it (the usable height changed).
                    .onChange(of: viewModel.currentOffsetUTF16) { _, _ in
                        updateScrollPageReadout()
                    }
                    .onAppear { updateScrollPageReadout() }
            }
        }
    }

    /// Turns the cached sample rate into "Page N / M" for the current offset.
    /// Cheap enough to run on every scroll tick: one division and a clamp.
    private func updateScrollPageReadout() {
        guard let sample = scrollPageSample else {
            scrollPageReadout = nil
            return
        }
        let page = Self.scrollPageNumber(in: sample, offset: viewModel.currentOffsetUTF16)
        scrollPageReadout = String(
            format: L10n.text("reader.txt.page.progress %lld %lld", comment: ""),
            Int64(min(page + 1, sample.total)),
            Int64(sample.total)
        )
    }

    /// What the scroll page readout's pagination depends on. Deliberately
    /// EXCLUDES the reading offset: laying a whole book out is expensive, and
    /// scrolling reports a new offset ten times a second. The offset only moves
    /// a lookup inside the cached page list.
    static func scrollReadoutLayoutKey(
        size: CGSize, config: TXTViewConfig?, length: Int, chromeVisible: Bool
    ) -> String {
        let cfg = config ?? TXTViewConfig()
        // Chrome visibility is in the key too: it changes the usable height,
        // so the page list has to be rebuilt when the bottom bar comes back.
        return "\(Int(size.width))x\(Int(size.height))|\(cfg.fontName ?? "-")|\(cfg.fontSize)|\(cfg.lineSpacing)|\(cfg.paragraphSpacing)|\(cfg.pageMargin)|\(cfg.letterSpacing)|\(cfg.firstLineIndentCharacters)|\(length)|\(chromeVisible)"
    }

    /// Page readout for the scroll layout, measured on a SMALL sample.
    ///
    /// A whole-book TextKit pass is not an option here: the paginator is
    /// main-actor bound, and a multi-million-character TXT took long enough to
    /// get the app killed by the watchdog before the first screen appeared.
    /// Laying out a few thousand characters gives the characters-per-page rate
    /// for this font and box, and the rest is arithmetic.
    @MainActor static func scrollPageSample(
        text: String?, config: TXTViewConfig?, viewport: CGSize, chromeVisible: Bool
    ) -> (charsPerPage: Int, total: Int)? {
        guard let text, !text.isEmpty, viewport.width > 1, viewport.height > 1 else {
            return nil
        }
        let inset = config?.pageMargin ?? TypographySettings.defaultPageMargin
        // Same vertical rule as the paged surfaces: the paddings are totals,
        // no extra 16pt on top or bottom. Otherwise the scroll readout quoted a
        // smaller page than the reader actually sees.
        let usable = CGSize(
            width: max(viewport.width - 2 * inset, 1),
            height: max(
                viewport.height
                    - pagedTopPadding()
                    - pagedBottomPadding(),
                1
            )
        )
        // 4000 units is a few screens: enough to average over paragraph
        // spacing, short enough to lay out in a single frame. UTF-16 units, the
        // same unit the reading offset is reported in — mixing characters and
        // UTF-16 offsets would skew every page number on emoji/CJK text.
        let ns = text as NSString
        var sampleLength = min(ns.length, 4_000)
        // 4000 can land between the two halves of a surrogate pair (an emoji or
        // a rare CJK glyph). Slicing there yields an ill-formed string, so step
        // back one unit while the cut sits on a high surrogate.
        if sampleLength > 0, sampleLength < ns.length {
            let unit = ns.character(at: sampleLength - 1)
            if unit >= 0xD800, unit <= 0xDBFF { sampleLength -= 1 }
        }
        guard sampleLength > 0 else { return nil }
        let sample = ns.substring(to: sampleLength)
        let navigator = NativeTextPageNavigator()
        navigator.paginateAttributed(
            attributedText: Self.scrollPageAttributedText(text: sample, config: config),
            viewportSize: usable
        )
        let samplePages = navigator.totalPages
        guard samplePages > 0 else { return nil }
        let charsPerPage = max(Int(Double(sampleLength) / Double(samplePages)), 1)
        let total = max(Int(ceil(Double(ns.length) / Double(charsPerPage))), 1)
        return (charsPerPage, total)
    }

    /// Page number for `offset` given the sampled rate.
    static func scrollPageNumber(
        in sample: (charsPerPage: Int, total: Int), offset: Int
    ) -> Int {
        let clamped = max(0, offset)
        return min(clamped / max(sample.charsPerPage, 1), sample.total - 1)
    }

    /// The same font and spacing the paged layout paginates with, so the
    /// sampled rate is measured on the type the reader is actually seeing.
    static func scrollPageAttributedText(text: String, config: TXTViewConfig?) -> NSAttributedString {
        let cfg = config ?? TXTViewConfig()
        let font: UIFont = cfg.fontName.flatMap { UIFont(name: $0, size: cfg.fontSize) }
            ?? UIFont.systemFont(ofSize: cfg.fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = cfg.lineSpacing
        paragraph.paragraphSpacing = cfg.paragraphSpacing
        if cfg.firstLineIndentCharacters > 0 {
            paragraph.firstLineHeadIndent = font.pointSize * cfg.firstLineIndentCharacters
        }
        return NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .paragraphStyle: paragraph,
                .kern: cfg.letterSpacing,
            ]
        )
    }

    /// WI-1: Translates global highlight ranges to chapter-local for TXTTextViewBridge rendering.
    /// Persisted ranges are filtered and clipped to the chapter; the temp range is treated the
    /// same way (wrapped + clipped, unwrapped to a single NSRange or nil).
    /// Returns ([], nil) when chapterIndex is out of bounds — acts as the nil-chapterIndex guard
    /// (chapterReaderContent is only called when chapterIndex != nil, but defensively handled).
    ///
    /// Bug #175: the temp-range path used `tempGlobalRange.flatMap { ... .first }` which
    /// triggered a Swift Testing test-harness hang when this @MainActor-isolated static func
    /// was invoked from a `@Suite struct` test with non-nil `tempGlobalRange`. Rewritten as
    /// an explicit `if let` to bypass the introspection path that triggered the hang.
    /// Behavior is identical (see `TXTChapterHighlightRenderingTests` for the proof).
    static func chapterLocalHighlightRanges(
        persistedGlobalRanges: [PaintedHighlight],
        tempGlobalRange: NSRange?,
        chapterIndex: Int,
        chapters: [TXTChapter]
    ) -> (persisted: [PaintedHighlight], temp: NSRange?) {
        let persisted = TXTChapterHighlightHelper.highlightsForChapter(
            chapterIndex: chapterIndex,
            chapters: chapters,
            persistedGlobalRanges: persistedGlobalRanges
        )
        let temp: NSRange?
        if let tempRange = tempGlobalRange {
            // The temp range is the search/nav highlight — the bridge
            // paints it as its `active` highlight, so the colorName on
            // this throwaway wrapper is never read; only the clipped
            // range is taken. Reuse `highlightsForChapter`'s clip math.
            temp = TXTChapterHighlightHelper.highlightsForChapter(
                chapterIndex: chapterIndex,
                chapters: chapters,
                persistedGlobalRanges: [PaintedHighlight(range: tempRange, colorName: "yellow")]
            ).first?.range
        } else {
            temp = nil
        }
        return (persisted, temp)
    }

    /// WI-2 Part 2a: Computes the global scroll target for the chapter-mode scrubber.
    /// Extracted as a static seam so the pure arithmetic is unit-testable.
    /// Clamped to [globalStart, globalStart + length - 1] so seekValue=1.0 stays inside
    /// the half-open chapter interval used by chapterLocalScrollOffset.
    static func chapterScrubberGlobalOffset(seekValue: Double, chapter: TXTChapter) -> Int {
        let length = chapter.textLengthUTF16
        guard length > 0 else { return chapter.globalStartUTF16 }
        return chapter.globalStartUTF16 + min(Int(seekValue * Double(length)), length - 1)
    }

    /// WI-2 Part 2b: Translates a global scroll offset to chapter-local for bridge delivery.
    /// Returns nil when globalOffset is nil, when chapters is empty, or when the global
    /// offset falls outside the current chapter's range (cross-chapter targets are handled
    /// by the navigation path; the new render cycle handles the post-swap scroll).
    static func chapterLocalScrollOffset(
        globalOffset: Int?,
        chapterIndex: Int,
        chapters: [TXTChapter]
    ) -> Int? {
        guard let global = globalOffset,
              chapterIndex >= 0, chapterIndex < chapters.count else { return nil }
        let chapter = chapters[chapterIndex]
        guard chapter.globalStartUTF16 >= 0, chapter.textLengthUTF16 >= 0 else { return nil }
        let chapterEnd = chapter.globalStartUTF16 + chapter.textLengthUTF16
        guard global >= chapter.globalStartUTF16, global < chapterEnd else { return nil }
        return TXTChapterHighlightHelper.toChapterLocalOffset(
            globalUTF16: global,
            chapterIndex: chapterIndex,
            chapters: chapters
        )
    }

    /// WI-3: Builds a Locator from a selection notification.
    /// In chapter mode, translates chapter-local offsets to global via txtChapterRange.
    /// In continuous mode, delegates directly to txtRange.
    /// Extracted as a static seam for unit testability (mirrors WI-2's chapterScrubberGlobalOffset pattern).
    static func makeLocatorForTXT(
        fingerprint: DocumentFingerprint,
        localStart: Int,
        localEnd: Int,
        chapterText: String?,
        chapterGlobalStart: Int,
        isChapterMode: Bool
    ) -> Locator? {
        if isChapterMode {
            guard let text = chapterText else { return nil }
            return LocatorFactory.txtChapterRange(
                fingerprint: fingerprint,
                chapterLocalStart: localStart,
                chapterLocalEnd: localEnd,
                chapterText: text,
                chapterGlobalStart: chapterGlobalStart
            )
        } else {
            return LocatorFactory.txtRange(
                fingerprint: fingerprint,
                charRangeStartUTF16: localStart,
                charRangeEndUTF16: localEnd
            )
        }
    }

    /// Finds the chunk index containing the given character offset.
    static func chunkIndex(for charOffset: Int, in offsets: [Int]) -> Int? {
        guard charOffset > 0, !offsets.isEmpty else { return nil }
        var lo = 0, hi = offsets.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if offsets[mid] <= charOffset {
                lo = mid
            } else {
                hi = mid - 1
            }
        }
        return lo
    }

    // MARK: - Helpers

    /// Accessibility value for the txtReaderContainer element.
    /// Encodes restore offset and chapter mode so UITests can detect reader state
    /// without relying on inner view identifiers (which are flattened in iOS 26 SwiftUI).
    private var readerAccessibilityValue: String {
        let base = initialRestoreOffset.map { "restoredOffset:\($0)" } ?? "restoredOffset:none"
        guard viewModel.isChapterMode else { return base }
        return "\(base) chapterMode:true chapters:\(viewModel.totalChapterCount)"
    }

    func makeNoOpCoordinator() -> HighlightCoordinator {
        let renderer = highlightRenderer ?? TextHighlightRenderer(uiState: uiState)
        return HighlightCoordinator(
            renderer: renderer,
            persistence: NoOpHighlightStore(),
            bookFingerprintKey: viewModel.bookFingerprintKey
        )
    }

    /// Bug #284 / GH #1261: paged TXT renders chaptered books one page at a
    /// time. `isLargeFile` keeps the >500K-UTF-16 chunked path on scroll
    /// rendering (it has no chapter index to page through). The actual
    /// pagination + cross-chapter advance lives in
    /// `TXTReaderContainerView+Paged.swift` (`repaginatePagedChapter`,
    /// `handlePagedNextPage`, `handlePagedPreviousPage`); the former dead
    /// `updatePaginationIfNeeded()` stub (never called — see bug #157) was
    /// removed when the real renderer was wired.
    var isPagedMode: Bool {
        // A chapter index is the current real pagination model. If detection
        // yields no chapters, keep the existing continuous reader instead of
        // presenting a non-functional paged surface.
        guard settingsStore?.epubLayout == .paged else { return false }
        // A loaded index with no chapters is an empty FILE, not a pending
        // build: waiting for it would spin forever. Only a genuinely absent
        // index counts as "still building".
        if let index = viewModel.chapterIndex, index.chapters.isEmpty {
            return false
        }
        // Mid-switch (index still building) the intent alone is enough: the
        // paged surface shows its own spinner, while falling through to the
        // scrolling branch is what looked like "the switch did nothing".
        return viewModel.wantsPagedLayout || hasChapterDisplay
    }

    /// User-visible explanation for the explicit chapterless fallback. The
    /// value is wired into the accessibility contract so VoiceOver users are
    /// never told a page turn is available when it is not.
    private var chapterlessPagedFallbackAccessibilityHint: String? {
        settingsStore?.epubLayout == .paged && viewModel.chapterIndex == nil
            ? L10n.text("reader.txt.no.chapters.continuous.accessibility.hint")
            : nil
    }

    // MARK: - Chapter Progress (Bug #31)

    /// Current TOC-based chapter progress (nil if no TOC entries).
    /// "Chapter N of M" from the real TOC. Falls back to the reader's own
    /// index only when there is no TOC at all (a book with no detected
    /// titles), where the synthetic split IS the chapter list.
    /// The bottom bar's chapter strip: book percentage and in-chapter page
    /// position over a chapter title flanked by the two chapter actions.
    ///
    /// The title comes from the TOC when the book has one — the reader's own
    /// index also carries synthetic splits, and those are not chapters the
    /// reader can name.
    private var txtChapterLine: ChapterLine {
        let percent = ScrollProgressHelper.readingProgressLabel(
            viewModel.totalProgression ?? 0)
        let title: String = {
            if let cp = tocChapterProgress, cp.chapterIndex < tocEntries.count {
                return tocEntries[cp.chapterIndex].title
            }
            return viewModel.currentChapterTitle ?? realChapterLabel
        }()
        let hasChapters = viewModel.totalChapterCount > 0
        return ChapterLine(
            percent: percent,
            pages: chapterPagesReadout,
            title: title,
            onPrevious: { Task { await goToAdjacentChapter(by: -1) } },
            onNext: { Task { await goToAdjacentChapter(by: 1) } },
            canGoPrevious: hasChapters && viewModel.currentRealChapterNumber > 1,
            canGoNext: hasChapters
                && viewModel.currentRealChapterNumber < viewModel.totalChapterCount
        )
    }

    private var realChapterLabel: String {
        guard !tocEntries.isEmpty, let cp = tocChapterProgress else {
            // No TOC at all: the reader's own index is the chapter list, and
            // its preamble is still not a chapter.
            // An empty book has no real chapters: "第 1 章 / 共 0 章" reads as a
            // broken counter, so the total is floored at 1 and the index with
            // it. Only reachable when the index holds nothing but a preamble.
            let total = max(viewModel.totalChapterCount, 1)
            // %lld is `long long`: an Int would read the wrong width off the
            // varargs list.
            return String(
                format: L10n.text("reader.txt.chapter.progress %lld %lld", comment: ""),
                Int64(min(max(viewModel.currentRealChapterNumber, 1), total)),
                Int64(total)
            )
        }
        return String(
            format: L10n.text("reader.txt.chapter.progress %lld %lld", comment: ""),
            cp.chapterIndex + 1,
            tocEntries.count
        )
    }

    private var tocChapterProgress: TOCChapterProgressResult? {
        TOCChapterProgress.progress(
            currentOffsetUTF16: viewModel.currentOffsetUTF16,
            tocEntries: tocEntries,
            totalTextLengthUTF16: viewModel.totalTextLengthUTF16
        )
    }

    /// Start offset of the current TOC chapter.
    private var tocChapterStartOffset: Int {
        guard let cp = tocChapterProgress, cp.chapterIndex < tocEntries.count else { return 0 }
        return tocEntries[cp.chapterIndex].locator.charOffsetUTF16 ?? 0
    }

    /// Length of the current TOC chapter in UTF-16 units.
    private var tocChapterLength: Int {
        guard let cp = tocChapterProgress, cp.chapterIndex < tocEntries.count else {
            return viewModel.totalTextLengthUTF16
        }
        let start = tocEntries[cp.chapterIndex].locator.charOffsetUTF16 ?? 0
        let end = cp.chapterIndex + 1 < tocEntries.count
            ? (tocEntries[cp.chapterIndex + 1].locator.charOffsetUTF16 ?? viewModel.totalTextLengthUTF16)
            : viewModel.totalTextLengthUTF16
        return max(end - start, 1)
    }

    /// Updates chapterScrollFraction from the appropriate source.
    private func updateChapterScrollFraction() {
        if hasChapterDisplay {
            // Chapter-based mode: use ViewModel's local offset
            chapterScrollFraction = viewModel.chapterScrollFraction
        } else if let cp = tocChapterProgress {
            // Legacy mode with TOC entries: use TOC-based chapter progress
            chapterScrollFraction = cp.fraction
        } else {
            // No chapters at all: fall back to book progress
            chapterScrollFraction = viewModel.totalProgression ?? 0
        }
    }
}
#endif
