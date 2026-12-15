// Purpose: the text page source — everything TXT and MD need to feed the
// shared paged host. It owns the pagination-aware slicing that used to live in
// the page controller itself, so the host knows only "page N".
//
// @coordinates-with: PagedSurface.swift, PagedHostViewController.swift,
//   CurlPagedTextView.swift, NativeTextPageNavigator.swift

#if canImport(UIKit)
import UIKit

/// Slices an attributed string into pages with the reader's own paginator.
@MainActor
final class TextPageSource: PagedPageSource {
    // Readable by the SwiftUI bridge, which decides whether a page source is
    // still valid: identical inputs must reuse it, or every refresh rebuilt
    // the page controller.
    let navigator: NativeTextPageNavigator
    let attributedText: NSAttributedString
    let config: TXTViewConfig

    var pageCount: Int { navigator.totalPages }

    init(
        navigator: NativeTextPageNavigator,
        attributedText: NSAttributedString,
        config: TXTViewConfig
    ) {
        self.navigator = navigator
        self.attributedText = attributedText
        self.config = config
    }

    /// The sheet's paper. The page controller is transparent so the chrome can
    /// float over the same sheet; the paper itself comes from the theme.
    var pageBackground: UIColor { config.backgroundColor }

    func pageView(at index: Int) -> PagedPageView? {
        guard let slice = slicePage(index) else {
            // A page the paginator counts but this text cannot slice is the
            // blank page the reader reported: the navigator's ranges were cut
            // for a different string (a chapter swap lands the new text on a
            // navigator whose page list is still the previous chapter's).
            DiagLog.write(
                "txt page: nil slice index=\(index) total=\(navigator.totalPages) len=\(attributedText.length)"
            )
            return nil
        }
        // No insets on the view: the host already sized this view to the
        // reading band (paper frame inset by all four). Handing the insets in
        // as well subtracted them a second time and left a rect too small for
        // one line, so `draw` drew nothing — a blank page.
        let view = CoreTextPageView()
        view.backgroundColor = config.backgroundColor
        view.isOpaque = true
        view.attributedText = slice
        return view
    }

    /// One page's text, clamped to what this source actually holds.
    ///
    /// The navigator's ranges are re-cut asynchronously and belong to whichever
    /// string was measured last, which is not necessarily the string handed to
    /// this source. When they overrun it, the tail is taken rather than nothing:
    /// a page that shows the end of the chapter is a far better outcome than
    /// the blank sheet a `nil` slice produces.
    private func slicePage(_ index: Int) -> NSAttributedString? {
        let length = attributedText.length
        guard length > 0, index >= 0 else { return nil }
        if let range = navigator.charRange(page: index) {
            let start = min(max(range.location, 0), max(length - 1, 0))
            let end = min(start + max(range.length, 1), length)
            if end > start {
                return attributedText.attributedSubstring(from: NSRange(location: start, length: end - start))
            }
        }
        // No range for this index at all: fall back to an evenly split page so
        // the sheet is never blank while the navigator catches up.
        let pages = max(navigator.totalPages, 1)
        let per = max(length / pages, 1)
        let start = min(index * per, max(length - 1, 0))
        let end = min(start + per, length)
        guard end > start else { return nil }
        return attributedText.attributedSubstring(from: NSRange(location: start, length: end - start))
    }

    func characterOffset(at index: Int) -> Int? {
        navigator.charRange(page: index)?.location
    }

    func pageText(at index: Int) -> String? {
        navigator.attributedText(forPage: index, from: attributedText)?.string
    }
}

#endif
