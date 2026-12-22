// Purpose: Configuration types shared by TXT/MD text view bridges.
// Contains the appearance configuration struct and the delegate protocol
// for selection/scroll callbacks.
//
// @coordinates-with TXTTextViewBridge.swift, TXTChunkedReaderBridge.swift,
//   MDReaderContainerView.swift

#if canImport(UIKit)
import UIKit

/// Configuration for TXT text view appearance.
struct TXTViewConfig: @unchecked Sendable {
    var fontSize: CGFloat = 18
    var fontName: String? = nil // nil = system font
    var lineSpacing: CGFloat = 6
    /// Extra paragraph gap in points.
    var paragraphSpacing: CGFloat = 0
    /// Horizontal reading margin in points.
    var pageMargin: CGFloat = TypographySettings.defaultPageMargin
    var textColor: UIColor = UIColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1.0)
    var backgroundColor: UIColor = .systemBackground
    var letterSpacing: CGFloat = 0
    /// First-line indent measured in characters. 0 removes the indent.
    /// 空两格 is the CJK convention: the first line of every paragraph is
    /// indented by two characters. Zero disables it, which is what a reader
    /// who set it to 0 keeps.
    var firstLineIndentCharacters: CGFloat = TypographySettings.defaultFirstLineIndentCharacters
    var textInset: UIEdgeInsets = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

    /// Feature #68: drop-cap color for the chapter-start initial. Used
    /// only by `TXTAttributedStringBuilder.buildChapterStart`. Defaults
    /// to a near-black matching the `textColor` default so non-chapter
    /// call sites (tests, previews) keep their existing render. The live
    /// reader sets this to `ReaderPalette.accentColor` via the store.
    var accentColor: UIColor = UIColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1.0)

    /// Feature #68: in-text chapter-heading color. Used only by
    /// `buildChapterStart`'s heading-restyle path (regex-detected
    /// chapters). Defaults to a mid-gray for back-compat. The live reader
    /// sets this to `ReaderPalette.subColor` via the store.
    var chapterHeadingColor: UIColor = UIColor(white: 0.4, alpha: 1.0)

    /// Returns true if rendering-relevant fields match (excludes textInset).
    func renderingEquals(_ other: TXTViewConfig) -> Bool {
        fontSize == other.fontSize
            && fontName == other.fontName
            && lineSpacing == other.lineSpacing
            && paragraphSpacing == other.paragraphSpacing
            && pageMargin == other.pageMargin
            && textColor == other.textColor
            && backgroundColor == other.backgroundColor
            && letterSpacing == other.letterSpacing
            && firstLineIndentCharacters == other.firstLineIndentCharacters
            && accentColor == other.accentColor
            && chapterHeadingColor == other.chapterHeadingColor
    }
}

/// Callback events from the text view bridge.
@MainActor
protocol TXTTextViewBridgeDelegate: AnyObject {
    /// Called when the user's selection changes. Range is in UTF-16 offsets.
    func selectionDidChange(utf16Range: UTF16Range)
    /// Called when the visible scroll position changes. Offset is in UTF-16 units.
    func scrollPositionDidChange(topCharOffsetUTF16: Int)
    /// 连续滚动桥（文档全局偏移）专用入口；默认转发到章内入口。
    func documentGlobalOffsetDidChange(topCharOffsetUTF16: Int)
}

extension TXTTextViewBridgeDelegate {
    func documentGlobalOffsetDidChange(topCharOffsetUTF16: Int) {
        scrollPositionDidChange(topCharOffsetUTF16: topCharOffsetUTF16)
    }
}
#endif
