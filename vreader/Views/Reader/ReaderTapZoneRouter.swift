// Purpose: Tracks whether a selection popover is on screen.
//
// This file used to also translate a page tap into a page turn. That routing
// now lives in ReaderTapRegions.swift (`readerTapRegion` + `postReaderTapRegion`)
// and is shared by every reader surface; the tap-zone config, the overlay
// modifier and the dispatcher were removed with that move. What survives here
// is the popover-visibility flag that selection presentation still consults.
//
// @coordinates-with: SelectionPopoverPresenter.swift


import Foundation
import SwiftUI

/// Marker for "a selection popover is on screen".
///
/// Single taps no longer page-turn or toggle chrome, so the only thing left
/// here is the flag selection presentation raises while its card is visible.
/// It has no reader-side consumer any more; it is kept because the presenter
/// writes it and a future tap-grammar would read it back.
enum ReaderTapZoneRouter {
    @MainActor static var selectionPopoverVisible = false
    @MainActor static var dismissGraceDeadline: Date = .distantPast
}
