// Purpose: Turns text into viewport-sized pages of UTF-16 ranges.
//
// Measurement is delegated to `CoreTextPaginator`, so the paginator and the
// page renderer (`CoreTextPageView`) use one engine. Measuring with TextKit and
// drawing with Core Text can disagree by a line at a page boundary, which shows
// up as a repeated or missing line.
//
// @coordinates-with: CoreTextPaginator.swift, CoreTextPageView.swift

#if canImport(UIKit)
import UIKit

/// A single page of paginated text (TextKit 1 based).
struct NativePageInfo: Sendable, Equatable {
    /// Zero-based page index.
    let pageIndex: Int
    /// UTF-16 character range within the original text.
    let charRange: NSRange
}

/// Paginates plain or attributed text into viewport-sized pages using TextKit 1.
///
/// Usage:
/// ```swift
/// let paginator = NativeTextPaginator()
/// let pages = paginator.paginate(text: content, font: .systemFont(ofSize: 17),
///                                 viewportSize: CGSize(width: 375, height: 667))
/// print("Total pages: \(paginator.totalPages)")
/// ```
@MainActor
final class NativeTextPaginator {

    /// The computed pages from the last `paginate()` or `paginateAttributed()` call.
    private(set) var pages: [NativePageInfo] = []

    /// Total number of pages.
    var totalPages: Int { pages.count }

    // MARK: - Public API

    /// Paginate plain text into pages that fit the viewport.
    ///
    /// - Parameters:
    ///   - text: The plain text to paginate.
    ///   - font: The font used for rendering.
    ///   - viewportSize: The size of one page (width and height in points).
    /// - Returns: Array of `NativePageInfo` describing each page.
    @discardableResult
    func paginate(text: String, font: UIFont, viewportSize: CGSize) -> [NativePageInfo] {
        guard !text.isEmpty else {
            pages = []
            return pages
        }

        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping

        let attributedString = NSAttributedString(
            string: text,
            attributes: [.font: font, .paragraphStyle: style]
        )
        return paginateAttributed(attributedText: attributedString, viewportSize: viewportSize)
    }

    /// Paginate an attributed string into pages that fit the viewport.
    /// Use this for MD-rendered content that already has styling.
    ///
    /// - Parameters:
    ///   - attributedText: The styled text to paginate.
    ///   - viewportSize: The size of one page (width and height in points).
    /// - Returns: Array of `NativePageInfo` describing each page.
    @discardableResult
    func paginateAttributed(
        attributedText: NSAttributedString,
        viewportSize: CGSize
    ) -> [NativePageInfo] {
        pages = []

        guard attributedText.length > 0 else { return pages }
        guard viewportSize.width > 0, viewportSize.height > 0 else { return pages }

        // Measure with the same engine the pages are DRAWN with. TextKit and
        // Core Text can disagree by a line at the boundary, and a page that
        // holds one line more than it was cut for repeats or drops text.
        // `viewportSize` here is already the TEXT box (the caller subtracted
        // the insets), so it is passed through unchanged.
        let ranges = CoreTextPaginator.pageRanges(
            attributedText: attributedText,
            textSize: viewportSize
        )
        pages = ranges.enumerated().map { index, range in
            NativePageInfo(pageIndex: index, charRange: range)
        }
        return pages
    }


    /// Returns the page index containing the given UTF-16 offset, or nil if out of range.
    func pageContaining(offsetUTF16: Int) -> Int? {
        guard offsetUTF16 >= 0, !pages.isEmpty else { return nil }

        // `charRange.location` is monotonically increasing. Find the last
        // page whose start does not exceed the offset, then retain the
        // original half-open range check so all boundary behavior is unchanged.
        var lowerBound = 0
        var upperBound = pages.count
        while lowerBound < upperBound {
            let middle = lowerBound + (upperBound - lowerBound) / 2
            if pages[middle].charRange.location <= offsetUTF16 {
                lowerBound = middle + 1
            } else {
                upperBound = middle
            }
        }

        let candidateIndex = lowerBound - 1
        guard candidateIndex >= 0 else { return nil }
        let page = pages[candidateIndex]
        let start = page.charRange.location
        let end = start + page.charRange.length
        return offsetUTF16 >= start && offsetUTF16 < end ? page.pageIndex : nil
    }
}
#endif
