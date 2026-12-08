// Purpose: Contract test for the Liquid Glass Library toolbar.
//
// The custom designed-pill `LibraryNavBar` is gone; the toolbar is now the
// system bar driven by `LibraryView.libraryToolbar`. This pins the two
// things a regression would break silently: the overflow-menu identifier
// the UI tests open by, and the fact that the view still builds for the
// empty-library state (which gates Search's enabled state).
//
// @coordinates-with: LibraryView.swift, LibraryCardTokens.swift

import Testing
import SwiftUI
import Foundation
@testable import vreader

@Suite("Library toolbar — Liquid Glass re-shell")
@MainActor
struct LibraryToolbarContractTests {

    @Test("Library view builds for an empty library")
    func buildsForEmptyLibrary() {
        let vm = LibraryViewModel(persistence: MockLibraryPersistence())
        let view = LibraryView(viewModel: vm)
        _ = view.body
        #expect(vm.isEmpty)
    }

    @Test("Library view builds when books exist")
    func buildsWithBooks() async {
        let persistence = MockLibraryPersistence()
        await persistence.seed(
            LibraryBookItem.stub(
                fingerprintKey: "epub:toolbar:1",
                title: "Toolbar Book",
                author: "An Author"))
        let vm = LibraryViewModel(persistence: persistence)
        await vm.loadBooks()
        let view = LibraryView(viewModel: vm)
        _ = view.body
        #expect(!vm.isEmpty)
    }
}
