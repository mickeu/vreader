//
// Purpose: Shared text-surface metrics for the reader's paged layouts.
//
// These two numbers used to live on the old UITextView-backed paged container.
// That surface is gone — TXT and MD now page through the system page
// controller — but the numbers are still the contract between the paginator
// and the renderer, so they live here instead of in a dead class.
//
// @coordinates-with: JingyePagedReaderBridge.swift, TXTReaderContainerView+Paged.swift,
//   MDReaderContainerView.swift
//

import CoreGraphics
import Foundation

/// Metrics shared by every paged text surface.
enum ReaderTextMetrics {
    /// Distance from the TOP OF THE SCREEN to the first line of text, for every
    /// format. The glass's lower edge sits at 107pt on this device (pixel-scanned
    /// from a screenshot), so 120 leaves a 13pt breath under it.
    /// This is a total distance from the screen edge — do not add insets to it.
    static let firstLineTop: CGFloat = 120
}
