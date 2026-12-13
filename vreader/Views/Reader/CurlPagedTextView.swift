// Purpose: the TXT/MD paged surface, thin since the turn moved to the shared
// `PagedHostViewController`. This file now only translates a navigator + an
// attributed string into a page source and forwards the two callbacks the
// readers use.
//
// What used to live here and now lives elsewhere:
//   * the page controller, its data source and the page-index bookkeeping
//     → `PagedHostViewController`
//   * the two gestures (double tap opens the bar, long press selects)
//     → `PagedHostViewController`
//   * drawing one page with Core Text → `CoreTextPageView` (unchanged)
//
// @coordinates-with: PagedHostViewController.swift, TextPageSource.swift,
//   CoreTextPageView.swift, ReaderTextMetrics.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

struct CurlPagedTextView: UIViewControllerRepresentable {
    let navigator: NativeTextPageNavigator?
    let fullAttributedText: NSAttributedString?
    let config: TXTViewConfig
    let currentPage: Int
    /// 仿真 (.pageCurl) or 平移 (.scroll). Everything else is identical.
    let isCurl: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onPageChanged: (Int) -> Void
    /// Fires once the host knows its real reading band. The paginator cuts
    /// pages with exactly this rectangle, so what it lays out and what the
    /// page draws cannot drift apart.
    let onReadingBand: (CGSize) -> Void

    private var insets: UIEdgeInsets {
        UIEdgeInsets(
            top: topInset,
            left: config.pageMargin,
            bottom: bottomInset,
            right: config.pageMargin
        )
    }

    func makeUIViewController(context: Context) -> PagedHostViewController {
        let host = PagedHostViewController(isCurl: isCurl)
        host.onPageChanged = onPageChanged
        host.onReadingBand = onReadingBand
        host.onSelectWord = { word, offset, text in
            // Same notification the scrolling surface posts, so paged and
            // scrolling show one card for one gesture.
            let nsText = text as NSString
            let clamped = NSRange(
                location: min(word.location, max(nsText.length - 1, 0)),
                length: min(word.length, max(nsText.length - word.location, 0))
            )
            TXTBridgeShared.postSelectionNotification(
                .readerSelectionPopoverRequested,
                selectedText: nsText.substring(with: clamped),
                sourceRange: NSRange(location: offset + clamped.location, length: clamped.length)
            )
        }
        host.apply(
            source: makeSource(context: context),
            textInsets: insets,
            page: currentPage
        )
        context.coordinator.host = host
        return host
    }

    func updateUIViewController(_ host: PagedHostViewController, context: Context) {
        host.onReadingBand = onReadingBand
        host.setPageTurnStyle(isCurl: isCurl)
        host.onPageChanged = onPageChanged
        context.coordinator.host = host
        host.apply(
            source: makeSource(context: context),
            textInsets: insets,
            page: currentPage
        )
    }

    static func dismantleUIViewController(_ host: PagedHostViewController, coordinator: Coordinator) {
        host.tearDown()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// One source per reader, not per update. A fresh source on every
    /// SwiftUI refresh made `PagedHostViewController` see a "changed source",
    /// tear down the page controller and re-lay-out the page — the flicker that
    /// paged TXT showed whenever any surrounding state changed.
    private func makeSource(context: Context) -> TextPageSource? {
        guard let navigator, let attributedText = fullAttributedText else { return nil }
        if let existing = context.coordinator.source,
           existing.navigator === navigator,
           existing.attributedText.isEqual(to: attributedText),
           // Type settings change where every line breaks, so the slices the
           // old source hands out are wrong for the new one.
           existing.config.fontSize == config.fontSize,
           existing.config.fontName == config.fontName,
           existing.config.lineSpacing == config.lineSpacing,
           existing.config.paragraphSpacing == config.paragraphSpacing,
           existing.config.pageMargin == config.pageMargin {
            return existing
        }
        let source = TextPageSource(
            navigator: navigator,
            attributedText: attributedText,
            config: config
        )
        context.coordinator.source = source
        return source
    }

    /// Kept so a reader can reach the live controller (double-tap de-dup is
    /// already inside the host; this is for the readers that still poke it).
    final class Coordinator {
        weak var host: PagedHostViewController?
        var source: TextPageSource?
    }
}

#endif
