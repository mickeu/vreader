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
enum ReaderTapZoneRouter {

    /// Bug #338 (Codex round-2): while the selection popover is up, the
    /// outside tap that dismisses it must act as a PURE dismissal — it must
    /// not also page-turn (navigating away from the just-selected text) or
    /// toggle chrome. The presenter raises this while its card is visible and
    /// arms a short one-shot grace on dismissal, because the bridges' tap
    /// reports arrive asynchronously (JS bridge / navigator delegate) AFTER
    /// the SwiftUI gesture that closed the card.
    @MainActor static var selectionPopoverVisible = false
    /// One-shot grace deadline: taps reported before this instant are
    /// swallowed (the dismissing tap itself). Set by the presenter at
    /// dismissal; cleared lazily by the first post-deadline dispatch.
    @MainActor static var dismissGraceDeadline: Date = .distantPast

    /// True when reader tap-grammar should be suppressed (popover up, or
    /// inside the dismissal grace window).
    @MainActor static func isSuppressed(now: Date = Date()) -> Bool {
        selectionPopoverVisible || now < dismissGraceDeadline
    }

    /// Resolves a tap at `x` on a surface of width `totalWidth` to a
    /// `TapAction`, gated by the layout preference.
    ///
    /// Every tap returns `.toggleChrome`. Side taps used to turn pages; page
    /// turning is now a gesture (drag), and a tap only shows or hides the
    /// reading chrome.
}
