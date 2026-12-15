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
// @coordinates-with: JingyeTextPagedView.swift, ReaderTextMetrics.swift
//

import CoreText
import UIKit

/// A view that renders one page's attributed text, and nothing else.
final class CoreTextPageView: UIView, SelectablePageView {
    /// The text of this page, already sliced by the paginator.
    var attributedText: NSAttributedString? {
        didSet { setNeedsDisplay() }
    }

    /// Inset between the view's edge and the text block.
    var textInsets: UIEdgeInsets = .zero {
        didSet { setNeedsDisplay() }
    }

    /// Range currently under a long press, drawn as a tinted band.
    var selectedRange: NSRange? {
        didSet { setNeedsDisplay() }
    }

    /// The temporary search/navigation highlight, already clipped to THIS
    /// page. Drawn under the text like a marker, so a search hit reads the
    /// same as it does in the scrolling surface.
    var searchHighlightRange: NSRange? {
        didSet { setNeedsDisplay() }
    }

    /// The word containing `index`, as a UTF-16 range in this page's text.
    func wordRange(at index: Int) -> NSRange? {
        guard let attributedText else { return nil }
        let text = attributedText.string as NSString
        guard index >= 0, index < text.length else { return nil }
        var found: NSRange?
        text.enumerateSubstrings(
            in: NSRange(location: 0, length: text.length),
            options: [.byWords, .substringNotRequired]
        ) { _, range, _, stop in
            if range.location <= index, index < range.location + range.length {
                found = range
                stop.pointee = true
            }
        }
        return found
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    /// The text carries system semantic colours, which resolve per trait at
    /// draw time — so a scheme flip only reaches the page if it redraws.
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        guard previous?.userInterfaceStyle != traitCollection.userInterfaceStyle else { return }
        setNeedsDisplay()
    }

    /// Copies the page text with every dynamic colour resolved for this view's
    /// traits. Core Text pins the colours it is handed into the frame it draws,
    /// so a scheme flip only lands if draw() hands it current values — the
    /// cached string still holds `.label` / `.systemBackground`.
    private func resolvedForCurrentTrait(_ text: NSAttributedString) -> NSAttributedString {
        let copy = NSMutableAttributedString(attributedString: text)
        let traits = traitCollection
        var resolved: [(NSRange, UIColor)] = []
        text.enumerateAttribute(
            .foregroundColor, in: NSRange(location: 0, length: text.length)
        ) { value, range, _ in
            guard let color = value as? UIColor else { return }
            resolved.append((range, color.resolvedColor(with: traits)))
        }
        for (range, color) in resolved {
            copy.addAttribute(.foregroundColor, value: color, range: range)
        }
        return copy
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    /// UTF-16 offset of the character at `point` (in this view's coordinates),
    /// or nil when the point is outside the text.
    ///
    /// The reference reader answers a long press with exactly this: it turns the
    /// touch into a character index so the reader layer can select the word.
    func characterIndex(at point: CGPoint) -> Int? {
        guard let attributedText, attributedText.length > 0 else { return nil }

        let textRect = textDrawingRect()
        guard textRect.contains(point) else { return nil }

        let framesetter = CTFramesetterCreateWithAttributedString(
            attributedText as CFAttributedString
        )
        // Core Text is bottom-left origin; the view is top-left.
        let flippedRect = CGRect(
            x: textRect.minX,
            y: bounds.height - textRect.maxY,
            width: textRect.width,
            height: textRect.height
        )
        let path = CGPath(rect: flippedRect, transform: nil)
        let frame = CTFramesetterCreateFrame(
            framesetter,
            CFRange(location: 0, length: attributedText.length),
            path,
            nil
        )

        let flippedPoint = CGPoint(x: point.x, y: bounds.height - point.y)
        let lines = CTFrameGetLines(frame) as? [CTLine]
        guard let lines, !lines.isEmpty else { return nil }

        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)

        for (index, line) in lines.enumerated() {
            let origin = origins[index]
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let lineRect = CGRect(
                x: origin.x,
                y: origin.y - descent,
                width: CGFloat(width),
                height: ascent + descent + leading
            )
            if lineRect.contains(flippedPoint) {
                let within = flippedPoint.x - origin.x
                let idx = CTLineGetStringIndexForPosition(line, CGPoint(x: within, y: 0))
                guard idx != kCFNotFound else { return nil }
                return idx
            }
        }
        return nil
    }

    /// Tints the rows covered by `range`. Core Text hands back each line's
    /// origin, so the band is per line rather than one big rectangle.
    private func drawSelection(
        _ range: NSRange,
        frame: CTFrame,
        context: CGContext,
        color: UIColor = .systemOrange
    ) {
        guard let lines = CTFrameGetLines(frame) as? [CTLine], !lines.isEmpty else { return }
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)

        context.saveGState()
        context.setFillColor(color.withAlphaComponent(0.28).cgColor)
        let end = range.location + range.length

        for (index, line) in lines.enumerated() {
            let lineRange = CTLineGetStringRange(line)
            let lineStart = lineRange.location
            let lineEnd = lineRange.location + lineRange.length
            guard lineEnd > range.location, lineStart < end else { continue }

            let from = max(range.location - lineStart, 0)
            let to = min(end - lineStart, lineRange.length)
            let startX = CTLineGetOffsetForStringIndex(line, lineStart + from, nil)
            let endX = CTLineGetOffsetForStringIndex(line, lineStart + to, nil)

            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            let origin = origins[index]
            context.fill(
                CGRect(
                    x: origin.x + startX,
                    y: origin.y - descent,
                    width: max(endX - startX, 0),
                    height: ascent + descent
                )
            )
        }
        context.restoreGState()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(),
              let attributedText,
              attributedText.length > 0
        else { return }

        let textRect = textDrawingRect()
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
            resolvedForCurrentTrait(attributedText) as CFAttributedString
        )
        let path = CGPath(rect: flippedRect, transform: nil)
        let frame = CTFramesetterCreateFrame(
            framesetter,
            CFRange(location: 0, length: attributedText.length),
            path,
            nil
        )

        if let searchHighlightRange, searchHighlightRange.length > 0 {
            // Yellow for a search hit, the orange band is the reader's own
            // selection: two different things must not look the same.
            drawSelection(searchHighlightRange, frame: frame, context: context, color: .systemYellow)
        }
        if let selectedRange, selectedRange.length > 0 {
            drawSelection(selectedRange, frame: frame, context: context)
        }
        CTFrameDraw(frame, context)
    }
}

// MARK: - Reading band

extension CoreTextPageView {
    /// The rectangle the text is drawn in — the ONE rectangle the paginator
    /// cut with.
    ///
    /// The page fills the whole sheet and the paginator cuts against the band's
    /// inner rectangle, so the drawn column is the page inset by the same four
    /// margins the host hands down. Taking only the top inset (as an earlier
    /// pass did) drew a column the paginator never measured: one line missing
    /// at the bottom of every page and a blank strip down the side.
    func textDrawingRect() -> CGRect {
        let rect = bounds
        guard rect.width > 1, rect.height > 1 else { return rect }
        // The page fills the sheet, and the paginator cuts against the band's
        // INNER rectangle — so the drawn column is the page inset by the same
        // four margins. Anything else renders a column whose width the
        // paginator never measured: one line too few at the bottom of every
        // page and a blank strip on the side.
        let insets = UIEdgeInsets(
            top: max(0, textInsets.top - rect.minY),
            left: max(0, textInsets.left - rect.minX),
            bottom: max(0, textInsets.bottom),
            right: max(0, textInsets.right)
        )
        let width = rect.width - insets.left - insets.right
        let height = rect.height - insets.top - insets.bottom
        guard width > 1, height > 1 else { return rect }
        return CGRect(
            x: rect.minX + insets.left,
            y: rect.minY + insets.top,
            width: width,
            height: height
        )
    }

    func applyPageInsets(_ insets: UIEdgeInsets) {
        // No equality guard: the frame may have changed while the insets did
        // not, and Core Text lays out against the frame it sees at draw time.
        // A skipped redraw there is exactly how a page ended up blank with a
        // correct page count beside it.
        if textInsets != insets { textInsets = insets }
        setNeedsDisplay()
    }

    /// The protocol's spelling of the two lookups this view already had; the
    /// host talks to any selectable page through these, so EPUB and PDF pages
    /// do not need a Core Text type to be understood.
    func wordRange(at point: CGPoint) -> NSRange? {
        guard let index = characterIndex(at: point) else { return nil }
        return wordRange(at: index)
    }

    func highlight(_ range: NSRange) {
        selectedRange = range
    }
}
