//
// Purpose: Shared text-surface metrics for the reader's paged layouts.
//
// These two numbers used to live on `NativePagedContainer`, the old
// UITextView-backed paged surface. That surface is gone — TXT and MD now page
// through the system page controller — but the numbers are still the contract
// between the paginator and the renderer, so they live here instead of in a
// dead class.
//
// @coordinates-with: CurlPagedTextView.swift, TXTReaderContainerView+Paged.swift,
//   MDReaderContainerView.swift, ReadiumReaderCoordinator.swift
//

import CoreGraphics
import Foundation

/// Metrics shared by every paged text surface.
enum ReaderTextMetrics {
    /// Reading inset on each side of the text block. The vertical totals are
    /// passed in separately (they come from the chrome height), so this is
    /// horizontal padding plus the paginator's assumed inset.
    static let textInset: CGFloat = 16

    /// Window within which two taps count as one double tap.
    static let doubleTapWindow: TimeInterval = 0.35

    /// Distance from the TOP OF THE SCREEN to the first line of text, for every
    /// format. Measured from a screenshot: the glass's lower edge sits at 107pt
    /// on a Dynamic Island device, so 110 puts the first line just under it.
    /// This is a total distance from the screen edge — do not add insets to it.
    static let firstLineTop: CGFloat = 110
}
