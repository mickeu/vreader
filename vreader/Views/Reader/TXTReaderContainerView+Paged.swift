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

    /// Paged needs a chapter index AND chapter text. During a live switch the
    /// index is still building (`wantsPagedLayout` true, `chapterIndex` nil):
    /// without this the view fell through to the scrolling branch and the
    /// reader saw the switch silently undone. The paged surface then shows its
    /// own spinner until the index lands, and `adoptChapterIndex` publishes the
    /// chapter into it.
    private var hasChapterDisplayForPaged: Bool {
        guard viewModel.chapterIndex != nil else {
            return viewModel.wantsPagedLayout
        }
        return viewModel.currentChapterText != nil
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
        // The page host reports the reading band it actually laid out, and the
        // paginator cuts with exactly that. Measuring a GeometryReader instead
        // meant the cut and the drawing came from two different numbers that
        // only happened to agree on a full-screen phone.
        curlPagedSurface(
            text: text,
            attributedText: attributedText,
            scheme: scheme,
            onReadingBand: { size in
                lastBandSize = size
                schedulePagedRepagination(attributedText: attributedText, viewportSize: size)
            }
        )
        // The chapter text arrives AFTER this surface is first laid out (the
        // paged branch is entered on the intent alone, so it can draw before
        // the attrString exists). `curlPagedSurface` shows a spinner until
        // `pageNavigator` exists, and the navigator is only built by a
        // pagination request. The request cannot come from an onChange of the
        // build key (that fires before the async rebuild lands, cutting the
        // previous chapter) nor from the string's object identity (new every
        // redraw), so the rebuild itself asks — see
        // `requestPagedRepaginationForCurrentChapter(attributedText:)`.
        .accessibilityIdentifier("txtReaderCurlContent")
    }

    /// Band for a cold entry, measured from the spinner the surface shows
    /// before any page host exists. Accepted only while no navigator exists —
    /// once one does, this surface is gone and the host's own report is the
    /// authority, so this can never fight it. Within that window every size
    /// counts, including a rotation before the first cut.
    fileprivate func bootstrapPagedBand(_ size: CGSize, scheme: ColorScheme) {
        guard uiState.pageNavigator == nil else { return }
        let margin = settingsStore?.txtViewConfig(for: scheme).pageMargin ?? 16
        let band = CGSize(
            width: max(size.width - margin * 2, 1),
            height: max(size.height - Self.pagedTopPadding() - Self.pagedBottomPadding(), 1)
        )
        guard band.width > 1, band.height > 1 else { return }
        lastBandSize = band
        // The string may already have been rebuilt while no band existed; in
        // that case the rebuild's own request was dropped and this is the only
        // chance to cut pages.
        if let attributed = chapterAttrString, !attributed.string.isEmpty {
            schedulePagedRepagination(attributedText: attributed, viewportSize: band)
        }
    }

    /// A rebuilt chapter string is the only moment the paged surface has both
    /// fresh text and a known band. Called from the rebuild task, not from the
    /// view body, so the string being cut is the one that will be drawn.
    func requestPagedRepaginationForCurrentChapter(attributedText: NSAttributedString) {
        guard isPagedChapterMode,
              lastBandSize.width > 1,
              lastBandSize.height > 1,
              !attributedText.string.isEmpty
        else { return }
        schedulePagedRepagination(attributedText: attributedText, viewportSize: lastBandSize)
    }

    /// Mirrors the page readout into the relay the settings card reads.
    private func publishPagePosition(_ nav: NativeTextPageNavigator) {
        PagePositionRelay.shared.bookKey = viewModel.bookFingerprintKey
        guard nav.totalPages > 0 else {
            PagePositionRelay.shared.text = nil
            return
        }
        let page = min(max(uiState.pagedCurrentPage, 0), nav.totalPages - 1) + 1
        PagePositionRelay.shared.text = String(
            format: L10n.text("reader.txt.page.progress %lld %lld", comment: ""),
            // %lld is `long long`: an Int would read the wrong width off the
            // varargs list.
            Int64(page),
            Int64(nav.totalPages)
        )
    }

    fileprivate func curlPagedSurface(
        text: String,
        attributedText: NSAttributedString,
        scheme: ColorScheme,
        onReadingBand: @escaping (CGSize) -> Void
    ) -> some View {
        ZStack(alignment: .bottom) {
            if let nav = uiState.pageNavigator {
                CurlPagedTextView(
                    navigator: nav,
                    fullAttributedText: attributedText,
                    config: settingsStore?.txtViewConfig(for: scheme) ?? TXTViewConfig(),
                    currentPage: uiState.pagedCurrentPage,
                    isCurl: settingsStore?.pageTurnAnimation == .curl,
                    topInset: Self.pagedTopPadding(),
                    // Exactly what the paginator reserved: a page that fits one
                    // line more than it was cut for repeats it on the next page.
                    bottomInset: Self.pagedBottomPadding(),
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
                    },
                    onReadingBand: onReadingBand
                )
                // No `.id(...)`: the host swaps its own page controller, so a
                // style switch keeps the paginator and its page breaks.
                .ignoresSafeArea()
                // The readout moved out of the bottom bar and into the settings
                // card; publish it for that card to read.
                .onChange(of: uiState.pagedCurrentPage) { _, _ in publishPagePosition(nav) }
                .onChange(of: nav.totalPages) { _, _ in publishPagePosition(nav) }
                .onAppear { publishPagePosition(nav) }
                .onDisappear {
                    PagePositionRelay.shared.text = nil
                    PagePositionRelay.shared.bookKey = nil
                }

            } else {
                // `CurlPagedTextView` only exists once `pageNavigator` does, and
                // the navigator only exists once a band is known — so on a cold
                // entry nothing would ever ask and the spinner stayed forever.
                // The spinner still owns the whole screen, so its own size is
                // the honest geometry for that first request; the host reports
                // the real band moments later and its report re-cuts on it.
                GeometryReader { geo in
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onAppear { bootstrapPagedBand(geo.size, scheme: scheme) }
                        .onChange(of: geo.size) { _, size in
                            bootstrapPagedBand(size, scheme: scheme)
                        }
                }
                // The page host below ignores the safe area, so the band it
                // reports is measured against the full screen. Measuring the
                // spinner inside the safe area would cut the first round of
                // pages against a shorter, narrower band and re-flow a moment
                // later.
                .ignoresSafeArea()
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
    /// Top of the text block, in points from the top of the screen. Constant.
    ///
    /// The chrome floats over the page, so showing or hiding it must not change
    /// the layout box — a changing box re-paginates the chapter and the text
    /// visibly jumps. The first line stays where the reader set it either way.
    @MainActor static func pagedTopPadding() -> CGFloat {
        ReaderTextMetrics.firstLineTop
    }

    /// Height the paged text must leave free below it. When the chrome is
    /// hidden only the page readout and the home indicator remain — the old
    /// flat 56pt left a quarter-screen of black under the last line.
    /// Space reserved under the last line — and it does NOT depend on the bar.
    ///
    /// The bottom bar is an overlay: showing it must not shrink the page and
    /// re-flow the text, which is what "the text gets pushed up" was. Reserving
    /// only a small breath means the bar simply floats over the last lines, the
    /// same way the top glass already floats over the first.
    @MainActor static func pagedBottomPadding() -> CGFloat {
        ReaderBottomChrome.textBottomReserve
    }

    /// Footprint of the page readout shown under the text when the bottom bar
    /// is away. The paginator subtracts exactly this, and the readout occupies
    /// exactly this, so a page never ends with a clipped or repeated line.
}

/// Small value key for TXT pagination request coalescing.
struct TXTPaginationRequest: Equatable {
    let chapterIndex: Int
    let textIdentity: ObjectIdentifier
    let viewportSize: CGSize
}
#endif
