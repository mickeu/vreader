// Purpose: TXT paged-mode rendering + cross-chapter page advance.
// A chapter index is required for real TXT pagination. Chapterless TXT remains
// continuous scroll so the UI never claims an unavailable page model.

#if canImport(UIKit)
import SwiftUI
import UIKit

/// 一次跨章落地的结算：viewModel 是否真的换到了目标章。由容器写进
/// `@State`，随 representable 的更新传给桥接控制器——不另留控制器引用。
struct TXTChapterLandingSettlement: Equatable {
    let chapter: Int
    let succeeded: Bool
    let token: Int
}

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
        // An empty chapter string still goes through the cut: the paginator
        // returns one blank page for it, same as the post-rebuild request.
        if let attributed = chapterAttrString {
            schedulePagedRepagination(attributedText: attributed, viewportSize: band)
        }
    }

    /// A rebuilt chapter string is the only moment the paged surface has both
    /// fresh text and a known band. Called from the rebuild task, not from the
    /// view body, so the string being cut is the one that will be drawn.
    func requestPagedRepaginationForCurrentChapter(attributedText: NSAttributedString) {
        guard isPagedChapterMode,
              lastBandSize.width > 1,
              lastBandSize.height > 1
        else { return }
        // An empty chapter string still has to reach the cut: the paginator
        // now yields one blank page for it, and skipping here left
        // `pendingPagedLanding` armed forever so every later turn was gated
        // out on `pendingPagedLanding == nil`.
        // The landing offset is armed when the turn is requested and consumed
        // in the chapter fetch (see `loadChapterNavigator`). Nothing to arm
        // here: re-arming would park it on the view model while the surface is
        // still cutting the previous chapter's text.
        schedulePagedRepagination(attributedText: attributedText, viewportSize: lastBandSize)
    }

    // MARK: - 邻章页表（章界翻页）

    /// 邻章页表的输入指纹。任何会改分页或正文显示的输入变了，已备好的邻章
    /// 页表就作废——重切出来的页别的都是这一套输入。
    private func neighbourPlanKey(scheme: ColorScheme) -> String {
        let config = settingsStore?.txtViewConfig(for: scheme) ?? TXTViewConfig()
        let conversion = settingsStore?.chineseConversion ?? .none
        let band = lastBandSize
        return "\(viewModel.currentChapterIdx)|\(config.fontSize)|\(config.fontName ?? "sys")"
            + "|\(config.lineSpacing)|\(config.paragraphSpacing)|\(config.pageMargin)"
            + "|\(config.letterSpacing)|\(config.firstLineIndentCharacters)"
            + "|\(Int(band.width))x\(Int(band.height))|\(conversion.rawValue)|\(bilingualNonce)"
    }

    /// 作废全部邻章页表（换章、离开分页表面、版式变了）。
    @MainActor
    func resetNeighbourSources() {
        neighbourPlanGeneration &+= 1
        neighbourPreparing = []
        if !neighbourSources.isEmpty { neighbourSources = [:] }
    }

    /// 只有临近章界才备邻章：在章末两页内备下一章首屏，在章首两页内备上一章
    /// 末屏；离开这两个窗口就把不再需要的邻章作废。不能用「每次翻页都把上下
    /// 章各切一遍」——那是两遍整章 Core Text 排版。
    @MainActor
    func refreshNeighbourSources(scheme: ColorScheme) {
        guard isPagedChapterMode, landingChapterInFlight == nil,
              let chapters = viewModel.chapterIndex?.chapters else {
            if !neighbourSources.isEmpty { resetNeighbourSources() }
            return
        }
        let plan = neighbourPlanKey(scheme: scheme)
        if plan != neighbourPlan {
            neighbourPlan = plan
            resetNeighbourSources()
        }
        let page = uiState.pagedCurrentPage
        let count = uiState.visiblePageCount
        let current = viewModel.currentChapterIdx
        var wanted: Set<Int> = []
        if count > 0 {
            if page >= count - 2, current + 1 < chapters.count { wanted.insert(current + 1) }
            if page <= 1, current > 0 { wanted.insert(current - 1) }
        }
        if !neighbourSources.allSatisfy({ wanted.contains($0.key) }) {
            neighbourSources = neighbourSources.filter { wanted.contains($0.key) }
        }
        let generation = neighbourPlanGeneration
        for target in wanted.sorted()
        where neighbourSources[target] == nil && !neighbourPreparing.contains(target) {
            neighbourPreparing.insert(target)
            Task { @MainActor in
                await prepareNeighbourChapterSource(
                    target: target, scheme: scheme, generation: generation
                )
            }
        }
    }

    /// 把目标章排成页表备在 `neighbourSources` 里：文本取缓存的章节内容，
    /// 属性串与当前章走同一条 `buildChapterDisplay`，版面由桥接控制器按当前
    /// 阅读带切。
    @MainActor
    private func prepareNeighbourChapterSource(
        target: Int, scheme: ColorScheme, generation: Int
    ) async {
        defer {
            if generation == neighbourPlanGeneration { neighbourPreparing.remove(target) }
        }
        guard generation == neighbourPlanGeneration, isPagedChapterMode,
              let chapters = viewModel.chapterIndex?.chapters,
              chapters.indices.contains(target),
              let loader = viewModel.chapterContentLoader else { return }
        let text: String
        do {
            text = try await loader.loadChapter(chapters[target])
        } catch { return }
        guard generation == neighbourPlanGeneration, !Task.isCancelled else { return }
        let config = settingsStore?.txtViewConfig(for: scheme) ?? TXTViewConfig()
        let conversion = settingsStore?.chineseConversion ?? .none
        guard let display = await buildChapterDisplay(
            chapterText: text,
            chapterIndex: target,
            config: config,
            conversion: conversion
        ) else { return }
        guard generation == neighbourPlanGeneration, !Task.isCancelled else { return }
        // 排版期间章号可能已经动了：只收当前章的相邻章。
        guard abs(target - viewModel.currentChapterIdx) == 1 else { return }
        let source = JingyeTextPagedView(attributed: display.attributed, config: config)
        source.chapterIndex = target
        // 高亮是整书坐标：邻章页表也要知道自己在书里的位置，否则换章到手的
        // 那一页要么不亮，要么亮错字。
        source.chapterGlobalStartUTF16 = chapters[target].globalStartUTF16
        source.chapterLengthUTF16 = display.attributed.length
        neighbourSources[target] = source
    }

    /// 系统那一笔已经翻到邻章的页面上：页表在桥里接管为当前页源了，这里只让
    /// viewModel 跟上目标章与落点页。不排队 landing、不再跳一次——页已经在那，
    /// 那一跳会把刚落的邻章页闪回去重落。
    @MainActor
    func handleLandedChapterTurn(target: Int, page: Int, offset: Int, scheme: ColorScheme) {
        guard isPagedChapterMode,
              target >= 0, target < (viewModel.chapterIndex?.chapters.count ?? 0) else { return }
        pendingPagedLanding = nil
        landingChapterInFlight = target
        neighbourSources = neighbourSources.filter { $0.key != target }
        uiState.pagedCurrentPage = page
        Task { @MainActor in
            await viewModel.navigateToChapter(target, landingLocalUTF16: offset)
            landingChapterInFlight = nil
            let landed = viewModel.currentChapterIdx == target
            if landed {
                viewModel.updateScrollPosition(charOffsetUTF16: offset, immediate: true)
            }
            // 结果随下一帧 representable 更新交给桥：确认了才让旧页表撒手；
            // 章节加载失败时让桥把屏上内容退回旧章并收回新章页表——否则画面
            // 在新章、状态在旧章，位置保存/翻页/邻章预排全按错章走。
            chapterLandingToken &+= 1
            chapterLandingSettlement = TXTChapterLandingSettlement(
                chapter: target, succeeded: landed, token: chapterLandingToken
            )
            refreshNeighbourSources(scheme: scheme)
        }
    }

    /// Mirrors the page readout into the relay the settings card reads.
    /// The page the reader is on, and how many the visible surface has. Both
    /// numbers come from the paginator that DRAWS the pages: the navigator's
    /// own counts are cut by a different engine and need not match, and a
    /// readout that disagrees with the screen is worse than none.
    private func publishPagePosition(pages: Int) {
        PagePositionRelay.shared.bookKey = viewModel.bookFingerprintKey
        guard pages > 0 else {
            PagePositionRelay.shared.text = nil
            return
        }
        let page = min(max(uiState.pagedCurrentPage, 0), pages - 1) + 1
        PagePositionRelay.shared.text = String(
            format: L10n.text("reader.txt.page.progress %lld %lld", comment: ""),
            // %lld is `long long`: an Int would read the wrong width off the
            // varargs list.
            Int64(page),
            Int64(pages)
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
                JingyePagedTextView(
                    navigator: nav,
                    fullAttributedText: attributedText,
                    config: settingsStore?.txtViewConfig(for: scheme) ?? TXTViewConfig(),
                    currentPage: uiState.pagedCurrentPage,
                    isCurl: settingsStore?.pageTurnAnimation == .curl,
                    onPageChanged: { newPage in
                        // The navigator's cursor only feeds persistence and the
                        // readout; the pages on screen are cut by the surface.
                        // It is brought along via the character offset the
                        // surface reports, never by copying a page NUMBER
                        // across two different paginators.
                        uiState.pagedCurrentPage = newPage
                        refreshNeighbourSources(scheme: scheme)
                    },
                    onPageCount: { pages in
                        uiState.visiblePageCount = pages
                        publishPagePosition(pages: pages)
                        refreshNeighbourSources(scheme: scheme)
                    },
                    onOffsetChanged: { offset in
                        // The single source of truth for the saved position:
                        // the offset of the page actually drawn. The pending
                        // jump is NOT cleared here — an offset report can come
                        // from a page turn that was already in flight and would
                        // wipe a jump that has not run yet.
                        viewModel.updateScrollPosition(charOffsetUTF16: offset, immediate: true)
                        nav.jumpToOffset(utf16Offset: offset)
                    },
                    // Same temporary highlight the scrolling surface paints, so
                    // a search hit looks the same in both layouts.
                    highlightRange: uiState.highlightRange,
                    // 新章文本还没替换进来时不要把新章 jump 交给旧章页源：
                    // 那会在旧章里翻页并提前把 pending jump 消费掉。
                    jumpOffset: chapterAttrChapter == viewModel.currentChapterIdx
                        ? viewModel.pendingPagedJumpOffset : nil,
                    jumpToken: chapterAttrChapter == viewModel.currentChapterIdx
                        ? viewModel.pendingPagedJumpToken : 0,
                    onReadingBand: onReadingBand,
                    onJumpLanded: { token in
                        // Clear only the request that actually landed.
                        if token == viewModel.pendingPagedJumpToken {
                            viewModel.pendingPagedJumpOffset = nil
                        }
                    },
                    chapterIndex: chapterAttrChapter,
                    neighbourSources: neighbourSources,
                    chapterStarts: (viewModel.chapterIndex?.chapters ?? []).map(\.globalStartUTF16),
                    onChapterLanded: { target, page, offset in
                        handleLandedChapterTurn(
                            target: target, page: page, offset: offset, scheme: scheme
                        )
                    },
                    chapterLandingSettlement: chapterLandingSettlement
                )
                // No `.id(...)`: the host swaps its own page controller, so a
                // style switch keeps the paginator and its page breaks.
                .ignoresSafeArea()
                // The readout moved out of the bottom bar and into the settings
                // card; publish it for that card to read.
                .onChange(of: uiState.pagedCurrentPage) { _, _ in
                    publishPagePosition(pages: uiState.visiblePageCount)
                }
                .onChange(of: viewModel.currentChapterIdx) { _, _ in
                    // 章号动了（目录/翻章键）：旧的邻接关系作废，按新章重算。
                    resetNeighbourSources()
                    refreshNeighbourSources(scheme: scheme)
                }
                .onAppear {
                    publishPagePosition(pages: uiState.visiblePageCount)
                    refreshNeighbourSources(scheme: scheme)
                }
                // TTS publishes the sentence it is speaking. In paged layout
                // there is no scroll view to follow it, so the reader has to
                // be moved: the sentence's offset becomes a jump request.
                // Only the TTS signal is read here — `scrollToOffset` is also
                // written by TOC and scrubber paths in DOCUMENT coordinates,
                // which are not chapter-local and must not be used directly.
                .onChange(of: ttsService?.currentOffsetUTF16) { _, newOffset in
                    guard isPagedChapterMode, let newOffset else { return }
                    seekPagedSurface(globalOffset: newOffset)
                }
                .onDisappear {
                    PagePositionRelay.shared.text = nil
                    PagePositionRelay.shared.bookKey = nil
                    resetNeighbourSources()
                }

            } else {
                // `JingyePagedTextView` only exists once `pageNavigator` does, and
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
            // And a request queued by the PREVIOUS chapter must not run once
            // the chapter moved on: it would paginate this chapter with the
            // old chapter's text and consume the new chapter's landing.
            guard isPagedChapterMode,
                  viewModel.currentChapterIdx == request.chapterIndex,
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
        let hasPendingAnchor = viewModel.hasPagedRestoreAnchorForCurrentChapter
        let needsFreshNavigator = isFirstNavigator
            || navigatorChapter != viewModel.currentChapterIdx
            || hasPendingAnchor
        let nav = needsFreshNavigator ? NativeTextPageNavigator() : uiState.pageNavigator!
        // Remember where the reader actually was BEFORE the re-flow. Reusing
        // the navigator kept its page NUMBER, so changing the font size jumped
        // the reader to a different place in the text: the number was stable,
        // the words behind it were not.
        // nil means "the old navigator has no page ranges to read a position
        // from" (first layout, or it was just emptied). That is NOT the start
        // of the book, so it must not be coerced to 0 — doing so would send a
        // reader who was mid-chapter back to the first page on a font change.
        // 首次分页（needsFreshNavigator）时，`initialRestoreOffset` 是
        // openAndWireOnAppear 在章节索引还没建好时抓的——那是文档全局偏移，
        // 而分页 surface 吃的是章内局部偏移。章节一旦 adopt，权威值是
        // viewModel.currentChapterLocalUTF16；拿全局值当局部值会让重开落在
        // 章末/错页（用户看到「进度没保存」）。
        let pendingBridgeJump = viewModel.pendingPagedJumpOffset
        let anchorOffset: Int? = needsFreshNavigator
            ? (viewModel.consumePagedRestoreAnchor(chapterIndex: viewModel.currentChapterIdx)
                ?? (viewModel.isChapterMode
                    ? viewModel.currentChapterLocalUTF16
                    : initialRestoreOffset))
            : (pendingBridgeJump ?? viewModel.currentChapterLocalUTF16)
        nav.paginateAttributed(attributedText: attributedText, viewportSize: viewportSize)

        // A fresh navigator is also created after a cross-chapter turn. Only
        // the initial book restore may use the old chapter-local offset;
        // otherwise a nonzero offset from the prior chapter briefly lands the
        // new chapter at that same local position before its edge landing.
        if pendingPagedLanding == nil, let anchorOffset, anchorOffset > 0 {
            nav.jumpToOffset(utf16Offset: anchorOffset)
            if needsFreshNavigator {
                // Reopening a book: land the visible surface by CHARACTER
                // OFFSET, not by this navigator's page number. The navigator
                // (TextKit) cuts the chapter differently from the surface
                // (Core Text) — one page apart — and feeding its page number
                // to the surface reopened the book one page early.
                viewModel.pendingPagedJumpOffset = anchorOffset
                viewModel.pendingPagedJumpToken &+= 1
            }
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
            // Land on an EDGE of the freshly loaded chapter, expressed as a
            // character offset. A page number cannot cross chapter boundaries:
            // the visible surface cuts pages with its own engine, so page 0 and
            // "last page" are its answers, not the navigator's.
            let chapterText = viewModel.currentChapterText ?? ""
            let target: Int
            switch landing.edge {
            case .firstPage:
                target = 0
            case .lastPage:
                target = max(chapterText.utf16.count - 1, 0)
            }
            // The offset was parked on the landing when the turn was asked for;
            // it is handed to the surface only now, when the chapter being cut
            // is the one it belongs to.
            let jump = landing.jumpOffset ?? target
            pendingPagedLanding = nil
            viewModel.pendingPagedJumpOffset = jump
            // A fresh request gets a fresh token: the old value may belong to
            // a TOC jump that was still outstanding, and the bridge clears a
            // pending jump by token.
            viewModel.pendingPagedJumpToken &+= 1
            // 新 navigator 也要落到 landing 页，否则它停在 0 页，后续点「上一页」
            // 会按 navigator 的 page 0 把位置打回章首。
            nav.jumpToOffset(utf16Offset: jump)
            // 仅当位置仍是新章 0 时预置到 landing 目标，避免覆盖用户已翻的新页。
            if viewModel.currentChapterLocalUTF16 == 0 {
                viewModel.updateScrollPosition(charOffsetUTF16: jump, immediate: true)
            }
        }
        // 位置只由 CoreText 页面的 onOffsetChanged 上报；TextKit navigator 的
        // page 号切法不同（常差一页），拿它 sync 会把刚恢复的页打回上一页。
    }

    /// Loads `target` as the next page of a chapter turn. The visible page
    /// count is cleared first — the old chapter's numbers mean nothing for the
    /// new one — but if the load fails it has to come back, or the reader is
    /// left on the old text showing "0 / 0" and unable to turn at all.
    private func crossPagedChapter(to target: Int) {
        let previousPages = uiState.visiblePageCount
        let previousPage = uiState.pagedCurrentPage
        uiState.visiblePageCount = 0
        // Do NOT zero `pagedCurrentPage` here. It is the page of the chapter
        // still on screen; clearing it re-rendered the OLD chapter at its
        // page 0 for a frame — a visible bounce — before the new chapter
        // arrived. The landing offset places the new chapter's page.
        Task {
            if target > viewModel.currentChapterIdx {
                await viewModel.nextChapter()
            } else {
                await viewModel.previousChapter()
            }
            restorePagingIfChapterDidNotLoad(
                target: target, pages: previousPages, page: previousPage
            )
        }
    }

    /// Puts the paging state back when a chapter turn did not land.
    private func restorePagingIfChapterDidNotLoad(
        target: Int, pages: Int? = nil, page: Int? = nil
    ) {
        guard viewModel.currentChapterIdx != target else { return }
        pendingPagedLanding = nil
        // The armed landing offset belongs to the chapter that never loaded;
        // left behind it would jump the old chapter to a foreign position.
        viewModel.pendingPagedJumpOffset = nil
        uiState.visiblePageCount = pages ?? uiState.visiblePageCount
        uiState.pagedCurrentPage = page ?? uiState.pagedCurrentPage
    }

    /// Hands the paged surface the edge it must land on, in the NEW chapter's
    /// local UTF-16 coordinates, before that chapter's text arrives.
    private func armPagedLandingJump(target: Int, edge: TXTPagedLanding.Edge) {
        let length: Int
        if let chapters = viewModel.chapterIndex?.chapters,
           chapters.indices.contains(target), chapters[target].textLengthUTF16 > 0 {
            length = chapters[target].textLengthUTF16
        } else {
            length = 0
        }
        // The offset is parked ON THE LANDING, not in the view model. While the
        // old chapter is still drawn, `viewModel.pendingPagedJumpOffset` is
        // exactly what the paged surface is fed every update — and the surface
        // would park a jump meant for the new chapter onto the old text. It is
        // handed over only once that chapter's text is the one being cut.
        let offset: Int = edge == .firstPage ? 0 : max(length - 1, 0)
        pendingPagedLanding?.jumpOffset = offset
    }

    /// The chapter forward/back buttons. In paged layout a new chapter opens
    /// at an EDGE — the previous chapter's turn should land on the next one's
    /// first page and the other way round — which is the same landing the
    /// gesture path requests. Scrolling mode keeps the plain chapter change.
    func goToAdjacentChapter(by delta: Int) async {
        guard isPagedChapterMode else {
            if delta > 0 { await viewModel.nextChapter() } else { await viewModel.previousChapter() }
            return
        }
        guard pendingPagedLanding == nil else { return }
        let target = viewModel.currentChapterIdx + delta
        guard target >= 0, target < (viewModel.chapterIndex?.chapters.count ?? 0) else { return }
        let edge: TXTPagedLanding.Edge = delta > 0 ? .firstPage : .lastPage
        pendingPagedLanding = TXTPagedLanding(
            targetChapterIndex: target,
            edge: edge
        )
        armPagedLandingJump(target: target, edge: edge)
        // Same rollback bookkeeping as `crossPagedChapter`: a failed load has
        // to hand the old chapter's numbers back, or the surface stays at
        // zero pages and every turn is gated out.
        let previousPages = uiState.visiblePageCount
        let previousPage = uiState.pagedCurrentPage
        uiState.visiblePageCount = 0
        if delta > 0 { await viewModel.nextChapter() } else { await viewModel.previousChapter() }
        restorePagingIfChapterDidNotLoad(
            target: target, pages: previousPages, page: previousPage
        )
    }

    /// Every "go to this place" request arrives in DOCUMENT coordinates —
    /// scrubber, TTS, bookmark — while the paged surface cuts pages per
    /// CHAPTER. This is the one conversion between the two, so all of them
    /// agree on what a page is.
    ///
    /// A target outside the current chapter is ignored: the chapter load owns
    /// crossing, and the next update will land inside the new one.
    func seekPagedSurface(globalOffset: Int) {
        guard isPagedChapterMode,
              let index = viewModel.chapterIndex,
              index.chapters.indices.contains(viewModel.currentChapterIdx) else { return }
        let chapter = index.chapters[viewModel.currentChapterIdx]
        guard chapter.globalStartUTF16 >= 0 else { return }
        let length = viewModel.currentChapterText?.utf16.count ?? 0
        let local = globalOffset - chapter.globalStartUTF16
        guard length > 0, local >= 0, local < length else { return }
        // The same request repeated (TTS republishing, a scrubber frame) must
        // not bump the token: that would re-seat the pager on every tick.
        guard viewModel.pendingPagedJumpOffset != local else { return }
        viewModel.pendingPagedJumpOffset = local
        viewModel.pendingPagedJumpToken &+= 1
    }

    /// A page turn past the last page of this chapter. The pager reports it as
    /// the same `.readerNextPage` a text reader posts, so it is answered here:
    /// the next chapter, at its first page. Same shape as the EPUB paged
    /// reader's `turnChapter(by:)`: decide by the chapter on screen, never by
    /// the page count the chapter turn itself just cleared.
    func turnChapter(by delta: Int) {
        // 上一次换章还在路上时忽略第二次边界上报，否则 target 会按已推进的
        // chapterIdx 再 +1 连跳一章；landing 落页时清空。
        guard isPagedChapterMode, delta != 0, pendingPagedLanding == nil else { return }
        let current = viewModel.currentChapterIdx
        let target = current + delta
        guard target >= 0, target < (viewModel.chapterIndex?.chapters.count ?? 0) else { return }
        pendingPagedLanding = TXTPagedLanding(
            targetChapterIndex: target,
            edge: delta > 0 ? .firstPage : .lastPage
        )
        // Arm the edge NOW, while the chapter list is still the one that has
        // the target's length. The landing carries the offset through the load
        // so the old chapter on screen is never handed a jump it cannot answer.
        armPagedLandingJump(target: target, edge: delta > 0 ? .firstPage : .lastPage)
        crossPagedChapter(to: target)
        uiState.autoPageTurner?.pause()
    }

    func handlePagedNextPage() {
        // Zero pages means the surface has not cut this chapter yet. Treating
        // that as "the chapter is empty, so this is its edge" jumped a whole
        // chapter on the first tap after opening a book.
        guard isPagedChapterMode, uiState.visiblePageCount > 0,
              pendingPagedLanding == nil else { return }
        // The pages on screen are cut by the surface; the TextKit navigator
        // holds a second, different cut, so the surface's own numbers are used.
        switch TXTPagedChapterAdvance.next(
            currentPage: uiState.pagedCurrentPage,
            totalPages: uiState.visiblePageCount,
            hasNextChapter: viewModel.hasNextChapter
        ) {
        case .withinChapter:
            // 页由 CoreText surface 切：改 page 绑定让其 seat 下一页，再由它
            // 的 onOffsetChanged 回报真实位置。TextKit navigator page 号与它
            // 差一页，不能拿来 sync 或用它算位置。
            let target = min(uiState.pagedCurrentPage + 1, max(uiState.visiblePageCount - 1, 0))
            guard target != uiState.pagedCurrentPage else { break }
            uiState.pagedCurrentPage = target
        case .crossToNextChapter:
            pendingPagedLanding = TXTPagedLanding(targetChapterIndex: viewModel.currentChapterIdx + 1, edge: .firstPage)
            armPagedLandingJump(target: viewModel.currentChapterIdx + 1, edge: .firstPage)
            // The old chapter's page count means nothing for the new one;
            // leaving it behind let a fast second tap judge the boundary by
            // numbers from the chapter the reader just left.
            crossPagedChapter(to: viewModel.currentChapterIdx + 1)
        default:
            break
        }
        uiState.autoPageTurner?.pause()
    }

    func handlePagedPreviousPage() {
        guard isPagedChapterMode, uiState.visiblePageCount > 0,
              pendingPagedLanding == nil else { return }
        switch TXTPagedChapterAdvance.previous(
            currentPage: uiState.pagedCurrentPage,
            totalPages: uiState.visiblePageCount,
            hasPreviousChapter: viewModel.hasPreviousChapter
        ) {
        case .withinChapter:
            let target = max(uiState.pagedCurrentPage - 1, 0)
            guard target != uiState.pagedCurrentPage else { break }
            uiState.pagedCurrentPage = target
        case .crossToPreviousChapter:
            pendingPagedLanding = TXTPagedLanding(targetChapterIndex: viewModel.currentChapterIdx - 1, edge: .lastPage)
            armPagedLandingJump(target: viewModel.currentChapterIdx - 1, edge: .lastPage)
            crossPagedChapter(to: viewModel.currentChapterIdx - 1)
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
