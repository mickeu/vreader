// Purpose: Shared functions for TXTTextViewBridge and TXTChunkedReaderBridge coordinators.
// Extracted from both bridge coordinators (WI-002) — zero logic change.
//
// Key decisions:
// - Selection-notification routing (postSelectionNotification + the WI-12b
//   bilingual mapping and bug-#350 synthetic-start projection) lives in
//   TXTBridgeShared+SelectionMapping.swift.
// - postContentTappedNotification extracts the identical tap handler body.
// - gestureRecognizerShouldRecognizeSimultaneously extracts the identical delegate answer.
//
// @coordinates-with TXTTextViewBridge.swift, TXTChunkedReaderBridge.swift,
//   ReaderNotifications.swift, DictionaryLookup.swift

import UIKit

/// Shared utility functions for TXT/MD reader bridge coordinators.
enum TXTBridgeShared {

    /// `UIGestureRecognizer.name` stamped on feature #55 WI-6's highlight
    /// long-press recognizer (TXT non-chunked, chunked, and PDF). The
    /// coordinator's `UIGestureRecognizerDelegate` reads this name to (a)
    /// gate `gestureRecognizerShouldBegin` with a highlight hit-test and
    /// (b) deny simultaneous recognition against the native selection
    /// long-press — so a long-press on a highlight opens ONLY feature
    /// #53's delete menu, never the system text-selection / edit menu.



    /// Formerly posted `.readerContentTapped` to toggle the chrome. A single
    /// tap on the page now does nothing: it closed the bottom bar, which meant
    /// the first tap of every double tap cancelled the second one. Only the
    /// on-screen buttons respond to a tap.
    static func postContentTappedNotification() {}

    /// Shared gesture recognizer delegate answer — always allow simultaneous recognition.
    static func gestureRecognizerShouldRecognizeSimultaneously() -> Bool {
        true
    }

}
