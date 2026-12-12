//
// Purpose: Splits attributed text into pages with Core Text.
//
// The paged reader draws every page with Core Text (`CoreTextPageView`). If the
// pagination were measured by a different engine — TextKit, as it was — the two
// could disagree by a line: TextKit lays out into an NSTextContainer while the
// page is drawn into a CTFrame, and their line-breaking/leading rules are not
// identical. Measuring and drawing with the SAME engine removes that class of
// bug entirely, which is what the reference reader does (`Paginator.paginate`
// walking `CTLine`s).
//
// @coordinates-with: NativeTextPaginator.swift, CoreTextPageView.swift
//

import CoreText
import UIKit

/// Paginates attributed text by walking Core Text lines and accumulating height.
enum CoreTextPaginator {
    /// Returns the UTF-16 range of each page.
    ///
    /// The boundary of a page is taken from `CTFrameGetVisibleStringRange` on a
    /// frame built with exactly the size the page view draws into. That is
    /// stronger than summing line heights: it is the same question the renderer
    /// asks, answered by the same engine, so a page can never hold one line more
    /// than it was cut for.
    static func pageRanges(
        attributedText: NSAttributedString,
        textSize: CGSize
    ) -> [NSRange] {
        let total = attributedText.length
        guard total > 0, textSize.width > 1, textSize.height > 1 else { return [] }

        // One framesetter for the whole text; each page asks it for the frame
        // starting at the current offset. Rebuilding the framesetter per page
        // would be quadratic on a long book.
        let framesetter = CTFramesetterCreateWithAttributedString(
            attributedText as CFAttributedString
        )
        let path = CGPath(
            rect: CGRect(origin: .zero, size: textSize),
            transform: nil
        )

        var ranges: [NSRange] = []
        var location = 0
        while location < total {
            let remaining = CFRange(location: location, length: total - location)
            let frame = CTFramesetterCreateFrame(framesetter, remaining, path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length <= 0 {
                // Nothing fits, which means the measured box is smaller than one
                // line. Stopping here would silently drop the rest of the book;
                // emit one character so progress is guaranteed and the text
                // stays reachable.
                DiagLog.write("paginate stalled at \(location) — box too small, forcing 1 char")
                ranges.append(NSRange(location: location, length: 1))
                location += 1
                continue
            }
            // Core Text should never report more than what is left, but a clamp
            // costs nothing and keeps `location` inside the string.
            let step = min(visible.length, total - location)
            ranges.append(NSRange(location: location, length: step))
            location += step
        }
        return ranges
    }
}
