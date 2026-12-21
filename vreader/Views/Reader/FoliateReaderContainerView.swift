// Purpose: SwiftUI container for the Foliate-js reader (AZW3/MOBI, later EPUB).
// Composes FoliateViewBridge (WKWebView) with loading/error overlays, reading
// progress, and navigation controls.
//
// Key decisions:
// - Follows EPUBReaderContainerView pattern: ZStack with loading/error/content layers.
// - ViewModel passed as non-optional let (SwiftUI observes via @Observable).
// - Error display driven by viewModel.errorMessage via .onChange + @State showError.
// - Pure logic extracted to FoliateContainerErrorLogic, FoliateSelectionMapper,
//   FoliateNavigationHelper for testability.
// - Chrome toggle via .readerContentDoubleTapped notification (same as EPUB/PDF/TXT).
// - Bookmark via .readerBookmarkRequested notification.
// - FoliateViewBridge wired with all bridge callbacks routed to ViewModel/handlers.
// - lastLocationCFI passed from host for position restore on book-ready.
//
// @coordinates-with: FoliateReaderViewModel.swift, FoliateViewBridge.swift,
//   FoliateTypes.swift, FoliateReaderContainerView+Highlights.swift,
//   FoliateReaderContainerView+Navigation.swift,
//   ReaderFormatHosts.swift

#if canImport(UIKit)
import SwiftUI
import SwiftData
import UIKit

/// Container view for the Foliate-js reader screen (AZW3/MOBI formats).
struct FoliateReaderContainerView: View {
    @Environment(\.colorScheme) private var colorScheme

    let fileURL: URL
    let viewModel: FoliateReaderViewModel
    var settingsStore: ReaderSettingsStore?
    var modelContainer: ModelContainer?
    var ttsService: TTSService?
    /// Saved CFI to restore on book-ready. Passed from FoliateReaderHost after loading position.
    var lastLocationCFI: String?

    @State private var showError = false
    /// Controls whether the bottom overlay is visible (mirrors chrome toggle).
    /// Pending text selection event for the selection card actions.
    @State var pendingSelectionEvent: FoliateSelectionEvent?
    /// 长按选字的 token：卡片只带文本，CFI 事件靠这个 token 在动作回调里取回。
    @State var selectionToken: UUID?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ReaderChromeState.self) private var chrome
    /// Optimistic scrub position. The renderer confirms the landing position
    /// through a relocate event; until it does, this keeps the thumb under the
    /// user's finger instead of letting the binding snap back to the old value.
    @State private var scrubPreview: Double?

    var body: some View {
        ZStack {
            if viewModel.isLoading {
                loadingView
            } else if viewModel.errorMessage != nil {
                errorView(message: viewModel.errorMessage ?? L10n.text("error.unexpected"))
            } else {
                readerContent
            }

            // Bottom navigation overlay
            if !viewModel.isLoading, viewModel.errorMessage == nil,
               chrome.bottomBarVisible,
               (ttsService?.state ?? .idle) == .idle {
                VStack(spacing: 0) {
                    Spacer()
                    bottomOverlay
                }
            }
        }
        .alert(L10n.text("ui.error"), isPresented: $showError) {
            Button(L10n.text("ui.ok")) { }
        } message: {
            Text(viewModel.errorMessage ?? L10n.text("error.unexpected"))
        }
        .onChange(of: viewModel.errorMessage) { _, newValue in
            showError = newValue != nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerBookmarkRequested)) { _ in
            guard let locator = viewModel.currentLocator(),
                  let container = modelContainer else { return }
            let persistence = PersistenceActor(modelContainer: container)
            Task {
                try? await persistence.addBookmark(
                    locator: locator,
                    title: nil,
                    toBookWithKey: viewModel.bookFingerprintKey
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNavigateToLocator)) { notification in
            guard let locator = notification.object as? Locator,
                  let cfi = locator.cfi else { return }
            navigateToSearchResult(cfi: cfi)
        }
        .task {
            await viewModel.open()
        }
        .onDisappear {
            // The WebView stays warm with the book still parsed inside it, so
            // re-entry shows the page that was already rendered.
            FoliateWebSessionCache.shared.setActiveBook(nil)
            FoliateWebSessionCache.shared.releaseDeferred()
            // A cached book stays open so re-entry renders immediately. When
            // the cache no longer holds it, closing here releases the reader.
            let staysCached = BookOpenCache.shared.contains(viewModel.bookFingerprintKey)
            if staysCached {
                // Leaving a warm book takes the early return below, which used
                // to mean the last position was never written at all.
                let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
                Task {
                    await viewModel.persistPositionNow()
                    if bgTaskID != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTaskID)
                    }
                }
                return
            }
            let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
            Task {
                await viewModel.close()
                if bgTaskID != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskID)
                }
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
        .selectionPopoverPresenter(
            theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
            onDismiss: {
                selectionToken = nil
                pendingSelectionEvent = nil
            }
        )
        .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRequested)) { note in
            guard let event = pendingSelectionEvent,
                  let token = note.userInfo?["selectionRequestToken"] as? UUID,
                  token == selectionToken else { return }
            selectionToken = nil
            // CFI 锚点的高亮创建沿用原有实现（与旧弹窗按钮同一路径）。
            _ = FoliateHighlightRenderer.addAnnotationJS(
                cfi: event.cfi,
                color: resolveHighlightColor(from: note)
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationRequested)) { note in
            guard let token = note.userInfo?["selectionRequestToken"] as? UUID,
                  token == selectionToken else { return }
            selectionToken = nil
            pendingSelectionEvent = nil
        }
        .accessibilityIdentifier("foliateReaderContainer")
    }

    // MARK: - Subviews

    @ViewBuilder
    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(L10n.text("reader.opening.book.u.2026"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("foliateReaderLoading")
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .accessibilityIdentifier("foliateReaderError")
    }

    @ViewBuilder
    private var readerContent: some View {
        FoliateViewBridge(
            bookURL: fileURL,
            bookFormat: viewModel.bookFingerprint.format.rawValue,
            fingerprintKey: viewModel.bookFingerprintKey,
            readerToken: nil,
            lastLocationCFI: lastLocationCFI,
            themeCSS: settingsStore.map { store in
                FoliateStyleMapper.themeCSS(
                    fontSize: Int(store.typography.fontSize),
                    lineHeight: Double(store.typography.lineSpacing),
                    fontFamily: nil,
                    textColor: Self.cssColor(store.effectiveTheme(for: colorScheme).inkColor, in: colorScheme),
                    backgroundColor: Self.cssColor(store.effectiveTheme(for: colorScheme).paperColor, in: colorScheme),
                    // Feature #68: the chapter-start drop-cap accent for
                    // AZW3/MOBI — the theme's oxblood token. Re-injected
                    // on a live theme change with the rest of the blob.
                    accentColor: Self.cssColor(store.effectiveTheme(for: colorScheme).accentColor, in: colorScheme),
                    // Paged layout keeps the same first-line rule as every other
                    // format; scrolling text runs under the glass instead.
                    topPaddingPoints: store.epubLayout == .paged
                        ? Int(ReaderTextMetrics.firstLineTop)
                        : 0,
                    // The four typography controls EPUB and TXT already
                    // honour; without them AZW3/MOBI is the one format where
                    // those sliders do nothing. Tracking uses the EPUB
                    // conversion: points → em against the reader's font size,
                    // with the CJK default.
                    letterSpacingEm: Double(
                        store.typography.characterSpacing > 0
                            ? store.typography.characterSpacing / store.typography.fontSize
                            : (store.typography.cjkSpacing ? 0.05 : 0)
                    ),
                    paragraphSpacingEm: Double(store.typography.paragraphSpacing),
                    pageMarginPoints: Double(store.typography.pageMargin),
                    firstLineIndentEm: Double(store.typography.firstLineIndentCharacters)
                )
            },
            layoutFlow: FoliateLayoutFlowMapper.layoutFlow(for: settingsStore?.epubLayout),
            onRelocate: { event in
                viewModel.handleRelocate(event)
                // The renderer has confirmed the position, so the optimistic
                // scrub value stops overriding the real progress.
                scrubPreview = nil
                notifyPositionChanged()
            },
            onSelection: { event in handleSelection(event) },
            onBookReady: { info in viewModel.handleBookReady(info.title, sections: info.sections) },
            onCreateOverlay: { index in handleCreateOverlay(sectionIndex: index) },
            onError: { msg in viewModel.handleError(msg) },
            onTap: { },
            onAnnotationShow: { cfi in handleAnnotationShow(cfi: cfi) },
            onExternalLink: { urlString in
                guard let url = URL(string: urlString),
                      let scheme = url.scheme?.lowercased(),
                      ["http", "https", "mailto"].contains(scheme) else { return }
                UIApplication.shared.open(url)
            }
        )
        .ignoresSafeArea(edges: .bottom)
        .accessibilityIdentifier("foliateReaderContent")
    }

    @ViewBuilder
    var bottomOverlay: some View {
        ReaderBottomChrome(
            theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
            progress: Binding(
                get: { scrubPreview ?? viewModel.currentProgress },
                set: { newValue in
                    let clamped = max(0, min(1, newValue))
                    // Hold the thumb where the user dragged until the renderer
                    // reports the new position back through a relocate event.
                    scrubPreview = clamped
                    NotificationCenter.default.post(
                        name: .foliateRequestSeekFraction,
                        object: nil,
                        userInfo: [
                            "fraction": clamped,
                            "fingerprintKey": viewModel.bookFingerprintKey,
                        ]
                    )
                }
            ),
            onSeek: { fraction in
                let clamped = max(0, min(1, fraction))
                scrubPreview = clamped
                NotificationCenter.default.post(
                    name: .foliateRequestSeekFraction,
                    object: nil,
                    userInfo: [
                        "fraction": clamped,
                        "fingerprintKey": viewModel.bookFingerprintKey,
                    ]
                )
            },
            leadingLabel: viewModel.currentTOCLabel ?? String(format: "%.0f%%", viewModel.currentProgress * 100),
            trailingLabel: String(format: "%.0f%%", viewModel.currentProgress * 100),
            timeTrailingLabel: viewModel.sessionTimeDisplay,
            chapterLine: foliateChapterLine,
            bookFingerprintKey: viewModel.bookFingerprintKey,
            perBookBaseURL: PerBookSettingsStore.baseURL,
        )
        .accessibilityIdentifier("foliateBottomOverlay")
    }

    private var foliateChapterLine: ChapterLine? {
        // Foliate reports the current spine section but does not expose a stable
        // chapter-level previous/next API here; whole-book fraction seeks map to
        // adjacent sections and use the renderer's existing navigation channel.
        guard viewModel.currentSectionTotal > 0 else { return nil }
        let index = viewModel.currentSectionIndex
        let total = viewModel.currentSectionTotal
        return ChapterLine(
            percent: String(format: "%.0f%%", viewModel.currentProgress * 100),
            pages: "第 \(index + 1) 节 / 共 \(total) 节",
            title: viewModel.currentTOCLabel ?? "第 \(index + 1) 节",
            onPrevious: { requestFoliateSection(index - 1, total: total) },
            onNext: { requestFoliateSection(index + 1, total: total) },
            canGoPrevious: index > 0,
            canGoNext: index + 1 < total
        )
    }

    private func requestFoliateSection(_ index: Int, total: Int) {
        guard index >= 0, index < total else { return }
        NotificationCenter.default.post(
            name: .foliateRequestSeekFraction,
            object: nil,
            userInfo: [
                "fraction": Double(index) / Double(total),
                "fingerprintKey": viewModel.bookFingerprintKey,
            ]
        )
    }

    // MARK: - Helpers

    /// Converts a UIColor to a CSS rgb() string for Foliate-js style injection.
    private static func cssColor(_ color: UIColor, in scheme: ColorScheme) -> String {
        // Dynamic system colours report no components until resolved against a
        // trait collection; read raw they are black in every scheme. The CSS
        // this feeds is injected once and does not follow the system by itself,
        // so resolve against the scheme the sheet is actually rendering in.
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        return "rgb(\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255)))"
    }
}

// MARK: - Pure Logic Extracts (for testability)

/// Pure logic for error display decisions.
enum FoliateContainerErrorLogic {
    /// Whether an error alert should be shown based on the error message.
    static func shouldShowError(errorMessage: String?) -> Bool {
        errorMessage != nil
    }
}

/// Maps Foliate-js selection events to notification payloads.
enum FoliateSelectionMapper {
    /// Converts a FoliateSelectionEvent to a TextSelectionInfo for notifications.
    /// Foliate uses CFI-based positions, so UTF-16 offsets are set to 0.
    static func notificationPayload(from event: FoliateSelectionEvent) -> TextSelectionInfo {
        TextSelectionInfo(
            selectedText: event.text,
            startUTF16: 0,
            endUTF16: 0
        )
    }
}

/// Pure validation logic for navigation targets.
enum FoliateNavigationHelper {
    /// Whether a CFI string is valid for navigation.
    static func isValidNavigationTarget(cfi: String?) -> Bool {
        guard let cfi, !cfi.trimmingCharacters(in: .whitespaces).isEmpty else {
            return false
        }
        return true
    }
}

/// Maps the user's reading-mode preference to the layoutFlow string Foliate-js expects.
/// `.paged` → "paginated", `.scroll` and nil → "scrolled". Exhaustive switch so a
/// future enum case forces a compile-time update here (Bug #189 regression guard).
/// Mirrors the EPUB host's `isPaged` derivation; bridges' `updateUIView` change
/// detection handles live-toggle without extra wiring.
enum FoliateLayoutFlowMapper {
    static func layoutFlow(for preference: EPUBLayoutPreference?) -> String {
        guard let preference else { return "scrolled" }
        switch preference {
        case .paged: return "paginated"
        case .scroll: return "scrolled"
        }
    }
}

#endif
