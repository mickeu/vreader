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
    static func pageRanges(
        attributedText: NSAttributedString,
        viewportSize: CGSize
    ) -> [NSRange] {
        let length = attributedText.length
        guard length > 0, viewportSize.width > 1, viewportSize.height > 1 else {
            return []
        }

        let framesetter = CTFramesetterCreateWithAttributedString(
            attributedText as CFAttributedString
        )
        let wholeString = CFRange(location: 0, length: length)

        // Measure the whole text at the page width first: the frame must be tall
        // enough to hold every line, then we cut it by height ourselves.
        let measured = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            wholeString,
            nil,
            CGSize(width: viewportSize.width, height: .greatestFiniteMagnitude),
            nil
        )
        let totalHeight = max(measured.height, 1)

        let path = CGPath(
            rect: CGRect(x: 0, y: 0, width: viewportSize.width, height: totalHeight),
            transform: nil
        )
        let frame = CTFramesetterCreateFrame(framesetter, wholeString, path, nil)

        guard let lineArray = CTFrameGetLines(frame) as? [CTLine], !lineArray.isEmpty else {
            return []
        }

        var ranges: [NSRange] = []
        var pageStart = 0
        var usedHeight: CGFloat = 0

        for (index, line) in lineArray.enumerated() {
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let lineHeight = ascent + descent + leading

            if index > pageStart, usedHeight + lineHeight > viewportSize.height {
                let startRange = CTLineGetStringRange(lineArray[pageStart])
                let previousRange = CTLineGetStringRange(lineArray[index - 1])
                ranges.append(
                    NSRange(
                        location: startRange.location,
                        length: max(
                            (previousRange.location + previousRange.length) - startRange.location,
                            0
                        )
                    )
                )
                pageStart = index
                usedHeight = 0
            }

            usedHeight += lineHeight
        }

        if pageStart < lineArray.count {
            let startRange = CTLineGetStringRange(lineArray[pageStart])
            ranges.append(
                NSRange(
                    location: startRange.location,
                    length: max(length - startRange.location, 0)
                )
            )
        }

        return ranges
    }
}
