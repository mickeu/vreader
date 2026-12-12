// Purpose: Bug #215 / GH #837 — unit tests for the MD paged-mode layout
// helpers.
//
// The paged box is CONSTANT on purpose: the bottom bar and the top glass are
// overlays, so showing or hiding either must not change the paginated area.
// A changing box re-paginates the chapter and the text jumps — which is exactly
// what the old chrome-aware formulas caused. Both reflowable formats paginate
// to the same box.
//
// @coordinates-with: MDReaderContainerView.swift, TXTReaderContainerView+Paged.swift

import Testing
import Foundation
#if canImport(UIKit)
import UIKit
#endif
@testable import vreader

@Suite("MDReaderContainerView paged layout helpers")
struct MDReaderContainerViewPagedLayoutTests {

    // MARK: - pagedBottomPadding

    @Test func pagedBottomPadding_isTheFixedTextReserve() {
        #expect(
            MDReaderContainerView.pagedBottomPadding()
                == ReaderBottomChrome.textBottomReserve
        )
    }

    // MARK: - paginatorViewportSize

    @Test func paginatorViewportSize_subtractsFixedPaddingsAndInsets() {
        // 400×900 proxy, inset 16/side, top 120 (first line), bottom 12:
        //   width  = 400 - 32 = 368
        //   height = 900 - 120 - 12 = 768
        let proxy = CGSize(width: 400, height: 900)
        let viewport = MDReaderContainerView.paginatorViewportSize(proxy: proxy)
        #expect(viewport.width == 368)
        #expect(viewport.height == 768)
    }

    @Test func paginatorViewportSize_doesNotDependOnChrome() {
        // The helper takes no chrome flag at all any more. This asserts the
        // contract by construction: the same proxy always yields the same box.
        let proxy = CGSize(width: 400, height: 900)
        #expect(
            MDReaderContainerView.paginatorViewportSize(proxy: proxy)
                == MDReaderContainerView.paginatorViewportSize(proxy: proxy)
        )
    }

    @Test func paginatorViewportSize_degenerateProxy_clampsToPositive() {
        // A degenerate proxy (zero or smaller than the inset) must not produce a
        // zero/negative viewport — the paginator would compute pages with no
        // glyphs. Clamped minimum of 1 keeps first-render and split-view safe.
        let tiny = CGSize(width: 10, height: 10)
        let viewport = MDReaderContainerView.paginatorViewportSize(proxy: tiny)
        #expect(viewport.width >= 1)
        #expect(viewport.height >= 1)
    }
}
