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
        guard let slice = navigator.attributedText(forPage: index, from: attributedText) else {
            // A page the paginator counts but the text source cannot slice is
            // the blank page: the count and the ranges disagree.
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

    func characterOffset(at index: Int) -> Int? {
        navigator.charRange(page: index)?.location
    }

    func pageText(at index: Int) -> String? {
        navigator.attributedText(forPage: index, from: attributedText)?.string
    }
}

#endif
