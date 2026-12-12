//
// Purpose: Carries the current page position from a reader host to the shared
// settings card.
//
// The page position lives in the reader's own state (navigator + UI state), but
// the settings card is presented from the container above it. A one-value relay
// avoids threading a new parameter through every host and every sheet.
//
// @coordinates-with: ReaderSettingsPanel.swift, TXTReaderContainerView+Paged.swift,
//                    MDReaderContainerView.swift
//

import Foundation
import Observation

/// The page readout currently on screen, e.g. "第 13 页 / 共 16 页".
@MainActor
@Observable
final class PagePositionRelay {
    static let shared = PagePositionRelay()

    /// nil when the current layout has no page readout (scrolling, or no
    /// paginator yet). The settings card hides its row in that case.
    var text: String?

    /// Which book the readout belongs to. The card shows the row only when this
    /// matches the book on screen — otherwise opening a TXT, then switching to
    /// an EPUB, could show the previous book's page number in the card.
    var bookKey: String?

    private init() {}
}
