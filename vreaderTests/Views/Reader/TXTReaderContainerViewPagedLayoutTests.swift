// Purpose: Bug #284 / GH #1261 — unit tests for the TXT paged-mode layout
// helpers (`TXTReaderContainerView+Paged.swift`).
//
// The paged box is CONSTANT on purpose. The bottom bar and the top glass are
// overlays, so showing or hiding either must not change the paginated area —
// a changing box re-paginates the chapter and the text jumps. These tests lock
// that: no helper takes a chrome flag any more, and both reflowable formats
// paginate to the same per-page box.
//
// @coordinates-with: TXTReaderContainerView+Paged.swift, MDReaderContainerView.swift

import Testing
import Foundation
#if canImport(UIKit)
import UIKit
#endif
@testable import vreader

#if canImport(UIKit)
@Suite("TXTReaderContainerView paged layout helpers")
@MainActor
struct TXTReaderContainerViewPagedLayoutTests {

    // MARK: - pagedBottomPadding

    @Test func pagedBottomPadding_isTheFixedTextReserve() {
        #expect(
            TXTReaderContainerView.pagedBottomPadding()
                == ReaderBottomChrome.textBottomReserve
        )
    }

    @Test func pagedTopPadding_isTheFixedFirstLinePosition() {
        #expect(TXTReaderContainerView.pagedTopPadding() == ReaderTextMetrics.firstLineTop)
    }

    // MARK: - paginatorViewportSize

    @Test func paginatorViewportSize_subtractsFixedPaddingsAndInsets() {
        // 400×900 proxy, inset 16/side, top 120, bottom 12:
        // width  = 400 - 32 = 368
        // height = 900 - 120 - 12 = 768
        let proxy = CGSize(width: 400, height: 900)
        let viewport = TXTReaderContainerView.paginatorViewportSize(proxy: proxy)
        #expect(viewport.width == 368)
        #expect(viewport.height == 768)
    }

    @Test func paginatorViewportSize_degenerateProxy_clampsToPositive() {
        let tiny = CGSize(width: 10, height: 10)
        let viewport = TXTReaderContainerView.paginatorViewportSize(proxy: tiny)
        #expect(viewport.width >= 1)
        #expect(viewport.height >= 1)
    }

    // MARK: - Parity with MD (both reflowable formats paginate to the same box)

    @Test func txt_matchesMDFormula_forParity() {
        let proxy = CGSize(width: 393, height: 852) // iPhone 17 Pro points
        let txt = TXTReaderContainerView.paginatorViewportSize(proxy: proxy)
        let md = MDReaderContainerView.paginatorViewportSize(proxy: proxy)
        #expect(txt == md, "TXT + MD paged viewport formulas must stay identical")
    }
}
#endif
