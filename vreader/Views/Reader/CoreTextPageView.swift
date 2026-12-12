//
// Purpose: Draws one page of text with Core Text.
//
// This replaces a UITextView in the paged reader. The reason is not rendering
// quality but gesture ownership: a UITextView installs TextKit's own selection
// and double-tap recognisers, which swallowed taps meant for the reader and
// competed with the page controller's horizontal pan. A plain view that draws
// Core Text owns no gestures at all, so page turns are decided by exactly one
// component — the page controller.
//
// Reconstructed from a shipping TXT reader's disassembly (CoreTextPageView.draw).
//
// @coordinates-with: CurlPagedTextView.swift, ReaderTextMetrics.swift
//

import CoreText
import UIKit

/// A view that renders one page's attributed text, and nothing else.
final class CoreTextPageView: UIView {
    /// The text of this page, already sliced by the paginator.
    var attributedText: NSAttributedString? {
        didSet { setNeedsDisplay() }
    }

    /// Inset between the view's edge and the text block.
    var textInsets: UIEdgeInsets = .zero {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(),
              let attributedText,
              attributedText.length > 0
        else { return }

        let textRect = bounds.inset(by: textInsets)
        guard textRect.width > 1, textRect.height > 1 else { return }

        context.saveGState()
        defer { context.restoreGState() }

        // Core Text draws with its origin at the bottom-left; UIKit views are
        // top-left. Flip once and hand Core Text the rect it expects.
        context.textMatrix = .identity
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)

        let flippedRect = CGRect(
            x: textRect.minX,
            y: bounds.height - textRect.maxY,
            width: textRect.width,
            height: textRect.height
        )

        let framesetter = CTFramesetterCreateWithAttributedString(
            attributedText as CFAttributedString
        )
        let path = CGPath(rect: flippedRect, transform: nil)
        let frame = CTFramesetterCreateFrame(
            framesetter,
            CFRange(location: 0, length: attributedText.length),
            path,
            nil
        )
        CTFrameDraw(frame, context)
    }
}
