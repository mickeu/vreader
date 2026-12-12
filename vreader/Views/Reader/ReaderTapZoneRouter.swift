// Purpose: Tracks whether a selection popover is on screen.
//
// This file used to also translate a page tap into a page turn. Single taps no
// longer do anything at all: a tap on the page is inert, the bottom bar opens
// on a double tap, and page turns belong to the page controller's own pan. The
// tap-zone config, the overlay modifier and the dispatcher were removed with
// that change; what survives is the popover-visibility flag that selection
// presentation still consults.
//
// @coordinates-with: SelectionPopoverPresenter.swift


import Foundation
import SwiftUI

/// Pure helper + dispatcher that turns a tap at (x, totalWidth) into a
/// `TapAction` and, optionally, the matching `NotificationCenter` post.
///
/// Native reader bridges (TXT / MD / EPUB / AZW3 / PDF) call `dispatch(...)`
/// from their existing UIKit tap handler / WKWebView JS bridge after the
/// per-bridge pre-checks (highlight hit-test, link clicks, link-suppress
/// regions, etc.) have not claimed the tap.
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
