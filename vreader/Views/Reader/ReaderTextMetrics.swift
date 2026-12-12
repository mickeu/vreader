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
}
