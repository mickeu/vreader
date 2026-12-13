// Purpose: Shared functions for TXTTextViewBridge and TXTChunkedReaderBridge coordinators.
// Extracted from both bridge coordinators (WI-002) — zero logic change.
//
// Key decisions:
// - Selection-notification routing (postSelectionNotification + the WI-12b
//   bilingual mapping and bug-#350 synthetic-start projection) lives in
//   TXTBridgeShared+SelectionMapping.swift.
// - gestureRecognizerShouldRecognizeSimultaneously extracts the identical delegate answer.
//
// @coordinates-with TXTTextViewBridge.swift, TXTChunkedReaderBridge.swift,
//   ReaderNotifications.swift, DictionaryLookup.swift

import UIKit

/// Shared utility functions for TXT/MD reader bridge coordinators.
enum TXTBridgeShared {

    /// Shared gesture recognizer delegate answer — always allow simultaneous recognition.
    static func gestureRecognizerShouldRecognizeSimultaneously() -> Bool {
        true
    }

}
