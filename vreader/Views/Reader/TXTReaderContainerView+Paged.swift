// Purpose: TXT paged-mode rendering + cross-chapter page advance.
// A chapter index is required for real TXT pagination. Chapterless TXT remains
// continuous scroll so the UI never claims an unavailable page model.

#if canImport(UIKit)
import SwiftUI
import UIKit

extension TXTReaderContainerView {

    /// Real TXT pagination is chapter-based. A chapterless document deliberately
    /// stays in continuous scroll; it must not display an inert paged surface.
    var isPagedChapterMode: Bool {
        isPagedMode && hasChapterDisplayForPaged
    }

    private var hasChapterDisplayForPaged: Bool {
        viewModel.chapterIndex != nil && viewModel.currentChapterText != nil
    }


    /// 仿真 reader: the system page-curl controller IS the surface, laid out
    /// edge to edge so the sheet folds from the top of the display. Kept out of
    /// the paged VStack on purpose — anything inside a stack is constrained to
    /// the text box and the curl would start at the chrome line again.
    @MainActor
    func curlPagedReaderContent(
        text: String,
        attributedText: NSAttributedString,
        scheme: ColorScheme
    ) -> some View {
        // The curl surface needs the same repagination triggers the sliding
        // paged surface has. Without them the navigator was never built, so
        // this branch sat on its spinner forever and pagination mode was
        // unreachable with curl selected.
        GeometryReader { proxy in
            curlPagedSurface(text: text, attributedText: attributedText, scheme: scheme)
                .onAppear {
                    schedulePagedRepagination(
                        attributedText: attributedText,
                        viewportSize: Self.paginatorViewportSize(
                            proxy: proxy.size,
                            chromeVisible: isChromeVisible
                        )
                    )
                }
                .onChange(of: proxy.size) { _, newSize in
                    schedulePagedRepagination(
                        attributedText: attributedText,
                        viewportSize: Self.paginatorViewportSize(
                            proxy: newSize,
                            chromeVisible: isChromeVisible
                        )
                    )
                }
                .onChange(of: isChromeVisible) { _, newValue in
                    schedulePagedRepagination(
                        attributedText: attributedText,
                        viewportSize: Self.paginatorViewportSize(
                            proxy: proxy.size,
                            chromeVisible: newValue
                        )
                    )
                }
                .onChange(of: ObjectIdentifier(attributedText)) { _, _ in
                    schedulePagedRepagination(
                        attributedText: attributedText,
                        viewportSize: Self.paginatorViewportSize(
                            proxy: proxy.size,
                            chromeVisible: isChromeVisible
                        )
                    )
                }
        }
        .accessibilityIdentifier("txtReaderCurlContent")
    }

    /// Mirrors the page readout into the relay the settings card reads.
    private func publishPagePosition(_ nav: NativeTextPageNavigator) {
        guard nav.totalPages > 0 else {
            PagePositionRelay.shared.text = nil
            return
        }
        let page = min(max(uiState.pagedCurrentPage, 0), nav.totalPages - 1) + 1
        PagePositionRelay.shared.text = String(
            format: L10n.text("reader.txt.page.progress %lld %lld", comment: ""),
            page,
            nav.totalPages
        )
    }

    private func curlPagedSurface(
        text: String,
        attributedText: NSAttributedString,
        scheme: ColorScheme
    ) -> some View {
        ZStack(alignment: .bottom) {
            if let nav = uiState.pageNavigator {
                CurlPagedTextView(
                    navigator: nav,
                    fullAttributedText: attributedText,
                    fullText: text,
                    config: settingsStore?.txtViewConfig(for: scheme) ?? TXTViewConfig(),
                    currentPage: uiState.pagedCurrentPage,
                    isCurl: settingsStore?.pageTurnAnimation == .curl,
                    topInset: Self.pagedTopPadding(chromeVisible: isChromeVisible),
                    // Equal to what the paginator reserved, indicator included:
                    // a page that fits one line more than it was cut for shows
                    // that line twice on the next page.
                    bottomInset: Self.pagedBottomPadding(chromeVisible: isChromeVisible)
                        + (chrome.bottomBarVisible ? 0 : Self.pageIndicatorHeight),
                    onPageChanged: { newPage in
                        // The navigator's own cursor must move with the paper.
                        // Left behind, every later notification-driven turn
                        // (side tap, auto-turn, chapter wrap) computed from the
                        // stale index and yanked the page back.
                        nav.jumpToPage(newPage)
                        uiState.pagedCurrentPage = newPage
                        if let range = nav.charRange(page: newPage) {
                            viewModel.updateScrollPosition(charOffsetUTF16: range.location)
                        }
                    }
                )
                // The transition style is fixed when the page controller is
                // created, so switching 平移 ↔ 仿真 has to recreate the whole
                // representable rather than update it in place.
                .id(settingsStore?.pageTurnAnimation)
                .ignoresSafeArea()
                // The readout moved out of the bottom bar and into the settings
                // card; publish it for that card to read.
                .onChange(of: uiState.pagedCurrentPage) { _, _ in publishPagePosition(nav) }
                .onChange(of: nav.totalPages) { _, _ in publishPagePosition(nav) }
                .onAppear { publishPagePosition(nav) }
                .onDisappear { PagePositionRelay.shared.text = nil }

            } else {
                ProgressView()
                    .accessibilityIdentifier("txtPaginationLoading")
            }
        }
    }

    /// Coalesce same-run-loop geometry / chrome / attributed-text changes, then
    /// debounce layout-affecting slider updates for 150 ms. This keeps the first
    /// open immediate while allowing rapid font/spacing/theme changes to settle
    /// before one synchronous TextKit pagination pass.
    func schedulePagedRepagination(attributedText: NSAttributedString, viewportSize: CGSize) {
        guard isPagedChapterMode else { return }
        let request = TXTPaginationRequest(
            chapterIndex: viewModel.currentChapterIdx,
            textIdentity: ObjectIdentifier(attributedText),
            viewportSize: viewportSize
        )
        let hasPendingRequest = uiState.scheduledPaginationRequest != nil
        guard uiState.schedulePagination(request) else { return }
        let delay: DispatchTimeInterval = uiState.pageNavigator == nil && !hasPendingRequest
            ? .milliseconds(0)
            : .milliseconds(150)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            // The latest-request token prevents stale geometry/text work from
            // running. Re-check the active layout too: a queued paged request
            // may outlive a Paged → Scroll switch or this view's teardown.
            guard isPagedChapterMode,
                  uiState.takeScheduledPagination(request) else { return }
            repaginatePagedChapter(attributedText: attributedText, viewportSize: viewportSize)
        }
    }

    /// Paginates only the latest coalesced request. The navigator is retained so
    /// a reflow preserves its approximate position; the initial restore and a
    /// cross-chapter landing each apply at most once.
    func repaginatePagedChapter(attributedText: NSAttributedString, viewportSize: CGSize) {
        guard isPagedChapterMode else { return }
        // A chapter change has a different local UTF-16 coordinate space. Do
        // not reuse the previous chapter's navigator: its current page can be
        // out of range after pagination and its retained page state prevents
        // the pending cross-chapter landing from being applied correctly.
        let navigatorChapter = uiState.pageNavigatorChapterIndex
        let isFirstNavigator = uiState.pageNavigator == nil
        let needsFreshNavigator = isFirstNavigator || navigatorChapter != viewModel.currentChapterIdx
        let nav = needsFreshNavigator ? NativeTextPageNavigator() : uiState.pageNavigator!
        // Remember where the reader actually was BEFORE the re-flow. Reusing
        // the navigator kept its page NUMBER, so changing the font size jumped
        // the reader to a different place in the text: the number was stable,
        // the words behind it were not.
        // nil means "the old navigator has no page ranges to read a position
        // from" (first layout, or it was just emptied). That is NOT the start
        // of the book, so it must not be coerced to 0 — doing so would send a
        // reader who was mid-chapter back to the first page on a font change.
        let anchorOffset: Int? = needsFreshNavigator
            ? initialRestoreOffset
            : nav.charRange(page: nav.currentPage)?.location
        nav.paginateAttributed(attributedText: attributedText, viewportSize: viewportSize)

        // A fresh navigator is also created after a cross-chapter turn. Only
        // the initial book restore may use the old chapter-local offset;
        // otherwise a nonzero offset from the prior chapter briefly lands the
        // new chapter at that same local position before its edge landing.
        if pendingPagedLanding == nil, let anchorOffset, anchorOffset > 0 {
            nav.jumpToOffset(utf16Offset: anchorOffset)
        }
        uiState.pageNavigator = nav
        uiState.pageNavigatorChapterIndex = viewModel.currentChapterIdx

        // A navigator replacement invalidates the timer's old navigator
        // reference. Rebind it after every re-pagination (including a
        // cross-chapter turn), otherwise auto page turn keeps advancing the
        // discarded navigator and the newly displayed chapter stops moving.
        uiState.updateAutoPageTurner(
            enabled: settingsStore?.autoPageTurn ?? false,
            isPagedMode: isPagedMode,
            interval: settingsStore?.autoPageTurnInterval ?? 5.0
        )

        if let landing = pendingPagedLanding,
           landing.targetChapterIndex == viewModel.currentChapterIdx {
            switch landing.edge {
            case .firstPage:
                nav.jumpToPage(TXTPagedChapterAdvance.landingPageForwardCross(newTotalPages: nav.totalPages))
            case .lastPage:
                nav.jumpToPage(TXTPagedChapterAdvance.landingPageBackwardCross(newTotalPages: nav.totalPages))
            }
            pendingPagedLanding = nil
        }

        if let offset = uiState.syncPagedState() {
            viewModel.updateScrollPosition(charOffsetUTF16: offset)
        }
    }

    func handlePagedNextPage() {
        guard isPagedChapterMode else { return }
        let nav = uiState.pageNavigator
        switch TXTPagedChapterAdvance.next(
            currentPage: nav?.currentPage ?? 0,
            totalPages: nav?.totalPages ?? 0,
            hasNextChapter: viewModel.hasNextChapter
        ) {
        case .withinChapter:
            nav?.nextPage()
            if let offset = uiState.syncPagedState() { viewModel.updateScrollPosition(charOffsetUTF16: offset) }
        case .crossToNextChapter:
            pendingPagedLanding = TXTPagedLanding(targetChapterIndex: viewModel.currentChapterIdx + 1, edge: .firstPage)
            Task { await viewModel.nextChapter() }
        default:
            break
        }
        uiState.autoPageTurner?.pause()
    }

    func handlePagedPreviousPage() {
        guard isPagedChapterMode else { return }
        let nav = uiState.pageNavigator
        switch TXTPagedChapterAdvance.previous(
            currentPage: nav?.currentPage ?? 0,
            totalPages: nav?.totalPages ?? 0,
            hasPreviousChapter: viewModel.hasPreviousChapter
        ) {
        case .withinChapter:
            nav?.previousPage()
            if let offset = uiState.syncPagedState() { viewModel.updateScrollPosition(charOffsetUTF16: offset) }
        case .crossToPreviousChapter:
            pendingPagedLanding = TXTPagedLanding(targetChapterIndex: viewModel.currentChapterIdx - 1, edge: .lastPage)
            Task { await viewModel.previousChapter() }
        default:
            break
        }
        uiState.autoPageTurner?.pause()
    }

    /// Height the paged text must leave free above it. The chrome is an overlay
    /// drawn over the content, so without this the first line sat under the
    /// title bar; the safe-area inset alone is not enough because the custom
    /// chrome adds its own bar on top of it.
    /// Distance from the TOP OF THE SCREEN to the first line, in points.
    ///
    /// Measured from a screenshot: the glass's lower edge sits at 107pt on a
    /// Dynamic Island device, so 110 puts the first line just under it. This is
    /// a total distance, not an inset to be added to anything — the page view is
    /// positioned at this offset rather than padded by it.
    @MainActor static func pagedTopPadding(chromeVisible: Bool) -> CGFloat {
        ReaderTextMetrics.firstLineTop
    }

    /// Height the paged text must leave free below it. When the chrome is
    /// hidden only the page readout and the home indicator remain — the old
    /// flat 56pt left a quarter-screen of black under the last line.
    @MainActor static func pagedBottomPadding(chromeVisible: Bool) -> CGFloat {
        guard chromeVisible else {
            // With the bottom bar away the readout below carries the
            // home-indicator room itself (`pageIndicatorHeight`), so adding it
            // again here would leave a gap the paginator counts twice.
            return 28
        }
        // The bar's measured content plus the safe-area pad the bar draws
        // itself (never less than the 28pt design baseline). The flat 136 this
        // used to be was 30pt more than the bar actually occupies, which is the
        // band of empty page the reader saw under the last line.
        // Same pad the bar itself draws, so the reserved room and the bar
        // always agree.
        return ReaderBottomChrome.contentHeight + ReaderBottomChrome.bottomInset
    }

    /// Footprint of the page readout shown under the text when the bottom bar
    /// is away. The paginator subtracts exactly this, and the readout occupies
    /// exactly this, so a page never ends with a clipped or repeated line.
    @MainActor static var pageIndicatorHeight: CGFloat {
        UIFont.preferredFont(forTextStyle: .caption1).lineHeight
            + ReaderSafeAreaResolver.windowSafeAreaBottom + 4
    }

    @MainActor static func paginatorViewportSize(proxy: CGSize, chromeVisible: Bool) -> CGSize {
        let indicatorHeight: CGFloat = chromeVisible ? 0 : pageIndicatorHeight
        let inset = ReaderTextMetrics.textInset
        return CGSize(
            width: max(proxy.width - 2 * inset, 1),
            // Vertical space is top and bottom padding only: those values are
            // already total distances from the screen edges, and the curl page
            // uses them verbatim. Subtracting the 16pt text inset here as well
            // cut every page for less height than it is drawn in.
            height: max(
                proxy.height
                    - pagedTopPadding(chromeVisible: chromeVisible)
                    - pagedBottomPadding(chromeVisible: chromeVisible)
                    - indicatorHeight,
                1
            )
        )
    }
}

/// Small value key for TXT pagination request coalescing.
struct TXTPaginationRequest: Equatable {
    let chapterIndex: Int
    let textIdentity: ObjectIdentifier
    let viewportSize: CGSize
}
#endif
