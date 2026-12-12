// Purpose: the paged text surface for the "仿真" page turn.
//
// The page curl is NOT played as an animation laid over a finished page. The
// system page controller IS the reader: it hosts one real controller per page
// and owns the gesture, so the paper follows the finger and folds with the
// system's own shadow and underside. Every convincing reading app does it this
// way — playing a canned curl over a snapshot can only ever look like a wipe.
//
// Layout facts that matter:
// - The controller fills the screen. Pages start at the very top and the curl
//   begins there, instead of being cut off at the chrome line.
// - Text does not start at the top: each page view carries the status bar and
//   top bar as a text inset, so the first line sits below the glass while the
//   sheet itself reaches the display edge.
// - UIKit shifts a page inside the curl host while folding. That shift is
//   measured on every layout pass and cancelled, otherwise the first line
//   drifts a few points at the start of every turn.
//
// @coordinates-with: NativeTextPageNavigator.swift, TXTReaderContainerView+Paged.swift,
//   TXTReaderContainerView.swift (host of `pagedCurrentPage`), PageTurnAnimator.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

/// One rendered page. A plain text view: the system supplies every part of the
/// curl, so a page is only responsible for drawing its own slice correctly.
final class CurlPageViewController: UIViewController, UIGestureRecognizerDelegate, UIEditMenuInteractionDelegate {
    let index: Int
    private let attributedText: NSAttributedString
    private let config: TXTViewConfig
    private var textInsets: UIEdgeInsets
    /// UTF-16 offset of this page's first character within the whole book.
    private let globalStart: Int
    /// Identifies the book for annotation anchors.
    private let bookKey: String
    // Core Text, not UITextView. A text view installs TextKit's own selection
    // and double-tap recognisers, which swallowed the taps meant for the reader
    // and fought the page controller's horizontal pan. This view owns no
    // gestures, so a page turn is decided by exactly one component.
    private let pageView = CoreTextPageView()

    /// Guards against the two detection paths double-reporting one gesture.
    private var lastDoubleTapAt: Date?

    init(
        index: Int,
        attributedText: NSAttributedString,
        config: TXTViewConfig,
        textInsets: UIEdgeInsets,
        globalStart: Int,
        bookKey: String
    ) {
        self.index = index
        self.attributedText = attributedText
        self.config = config
        self.textInsets = textInsets
        self.globalStart = globalStart
        self.bookKey = bookKey
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Opaque: this controller IS the sheet, so both faces must be painted.
        view.backgroundColor = config.backgroundColor
        view.clipsToBounds = true

        pageView.attributedText = attributedText
        pageView.textInsets = textInsets
        pageView.frame = view.bounds
        pageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pageView)

        // Taps belong to the reader (toggle the chrome / open the bottom bar),
        // Copied from the reference reader's page controller: exactly two
        // recognisers on the page's root view, and a delegate that lets every
        // gesture coexist (`shouldRecognizeSimultaneouslyWith` → true).
        //
        // Page turning is NOT a gesture here. It belongs to the page controller,
        // whose pan lives in its own scroll view; adding or re-prioritising
        // anything else is what made the fold ignore the finger before.
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = self
        view.addGestureRecognizer(doubleTap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.5
        longPress.delegate = self
        view.addGestureRecognizer(longPress)

        view.addInteraction(editMenuInteraction)
    }

    @objc private func handleDoubleTap() {
        postDoubleTapOnce()
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            break
        case .cancelled, .failed:
            // The press was abandoned before any menu appeared; without this
            // the highlight stayed until the next long press replaced it.
            clearSelection()
            return
        default:
            return
        }
        let point = gesture.location(in: pageView)
        guard let index = pageView.characterIndex(at: point),
              let word = pageView.wordRange(at: index),
              let text = pageView.attributedText?.string as NSString?
        else { return }

        pageView.selectedRange = word
        pendingSelection = word
        editMenuInteraction.presentEditMenu(
            with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point)
        )
        DiagLog.write("long press selected \(word.length) chars")
    }

    /// Clear the highlight and the pending range when the press is abandoned
    /// before a menu is shown (a drag, a second finger, backgrounding).
    private func clearSelection() {
        pageView.selectedRange = nil
        pendingSelection = nil
    }

    /// The reader's own selection card — unchanged. A paged word gets the same
    /// highlight / note / define / translate actions as a selection in the text
    /// view, because the card is a product feature, not a rendering detail.
    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        menuFor configuration: UIEditMenuConfiguration,
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        guard let pendingSelection,
              let nsText = pageView.attributedText?.string as NSString?
        else { return nil }
        return TXTBridgeShared.buildReaderEditMenu(
            selectedText: nsText.substring(with: pendingSelection),
            sourceRange: NSRange(
                location: globalStart + pendingSelection.location,
                length: pendingSelection.length
            ),
            suggestedActions: suggestedActions
        )
    }

    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        willDismissMenuFor configuration: UIEditMenuConfiguration,
        animator: UIEditMenuInteractionAnimating?
    ) {
        clearSelection()
    }

    private func postDoubleTapOnce() {
        let now = Date()
        if let last = lastDoubleTapAt, now.timeIntervalSince(last) < 0.25 { return }
        lastDoubleTapAt = now
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    }

    /// Every gesture may run alongside the others. The reference reader answers
    /// both delegate questions with a flat "true", and the page controller's own
    /// pan keeps working as a result.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyFrameForActualPosition()
    }

    /// Place the page view so the first line lands `textInsets.top` points below
    /// the TOP OF THE SCREEN — not below the top of this view.
    ///
    /// UIKit hands the page controller's children an already-inset frame, so
    /// padding by the full distance pushed the text down twice (measured: 175pt
    /// instead of 110). Positioning the subview instead of padding it removes
    /// that class of double count for good.
    private func applyFrameForActualPosition() {
        let anchor = view.window ?? view
        let screenTop = view.convert(CGPoint.zero, to: anchor).y
        let bottomInset = textInsets.bottom
        let localTop = max(textInsets.top - screenTop, 0)
        let height = max(view.bounds.height - localTop - bottomInset, 1)
        let target = CGRect(
            x: view.bounds.minX,
            y: view.bounds.minY + localTop,
            width: view.bounds.width,
            height: height
        )
        if pageView.frame != target {
            pageView.frame = target
            DiagLog.write(
                "page frame top=\(target.minY) h=\(target.height) screenTop=\(screenTop) want=\(textInsets.top)"
            )
        }
        // Padding inside the box is horizontal only; the vertical placement is
        // the frame above.
        let inner = UIEdgeInsets(
            top: 0, left: textInsets.left, bottom: 0, right: textInsets.right
        )
        if pageView.textInsets != inner {
            pageView.textInsets = inner
        }
    }

    /// Every gesture may run alongside the others. The reference reader answers
    /// both delegate questions with a flat "true", and the page controller's own
    /// pan keeps working as a result.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyFrameForActualPosition()
    }

    /// Place the page view so the first line lands `textInsets.top` points below
    /// the TOP OF THE SCREEN — not below the top of this view.
    ///
    /// UIKit hands the page controller's children an already-inset frame, so
    /// padding by the full distance pushed the text down twice (measured: 175pt
    /// instead of 110). Positioning the subview instead of padding it removes
    /// that class of double count for good.
    private func applyFrameForActualPosition() {
        let anchor = view.window ?? view
        let screenTop = view.convert(CGPoint.zero, to: anchor).y
        let bottomInset = textInsets.bottom
        let localTop = max(textInsets.top - screenTop, 0)
        let height = max(view.bounds.height - localTop - bottomInset, 1)
        let target = CGRect(
            x: view.bounds.minX,
            y: view.bounds.minY + localTop,
            width: view.bounds.width,
            height: height
        )
        if pageView.frame != target {
            pageView.frame = target
            DiagLog.write(
                "page frame top=\(target.minY) h=\(target.height) screenTop=\(screenTop) want=\(textInsets.top)"
            )
        }
        // Padding inside the box is horizontal only; the vertical placement is
        // the frame above.
        let inner = UIEdgeInsets(
            top: 0, left: textInsets.left, bottom: 0, right: textInsets.right
        )
        if pageView.textInsets != inner {
            pageView.textInsets = inner
        }
    }

    /// Every gesture may run alongside the others. The reference reader answers
    /// both delegate questions with a flat "true", and the page controller's own
    /// pan keeps working as a result.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyFrameForActualPosition()
    }

    /// Place the page view so the first line lands `textInsets.top` points below
    /// the TOP OF THE SCREEN — not below the top of this view.
    ///
    /// UIKit hands the page controller's children an already-inset frame, so
    /// padding by the full distance pushed the text down twice (measured: 175pt
    /// instead of 110). Positioning the subview instead of padding it removes
    /// that class of double count for good.
    private func applyFrameForActualPosition() {
        let anchor = view.window ?? view
        let screenTop = view.convert(CGPoint.zero, to: anchor).y
        let bottomInset = textInsets.bottom
        let localTop = max(textInsets.top - screenTop, 0)
        let height = max(view.bounds.height - localTop - bottomInset, 1)
        let target = CGRect(
            x: view.bounds.minX,
            y: view.bounds.minY + localTop,
            width: view.bounds.width,
            height: height
        )
        if pageView.frame != target {
            pageView.frame = target
            DiagLog.write(
                "page frame top=\(target.minY) h=\(target.height) screenTop=\(screenTop) want=\(textInsets.top)"
            )
        }
        // Padding inside the box is horizontal only; the vertical placement is
        // the frame above.
        let inner = UIEdgeInsets(
            top: 0, left: textInsets.left, bottom: 0, right: textInsets.right
        )
        if pageView.textInsets != inner {
            pageView.textInsets = inner
        }
    }

    /// Every gesture may run alongside the others. The reference reader answers
    /// both delegate questions with a flat "true", and the page controller's own
    /// pan keeps working as a result.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyFrameForActualPosition()
    }

    /// Place the page view so the first line lands `textInsets.top` points below
    /// the TOP OF THE SCREEN — not below the top of this view.
    ///
    /// UIKit hands the page controller's children an already-inset frame, so
    /// padding by the full distance pushed the text down twice (measured: 175pt
    /// instead of 110). Positioning the subview instead of padding it removes
    /// that class of double count for good.
    private func applyFrameForActualPosition() {
        let anchor = view.window ?? view
        let screenTop = view.convert(CGPoint.zero, to: anchor).y
        let bottomInset = textInsets.bottom
        let localTop = max(textInsets.top - screenTop, 0)
        let height = max(view.bounds.height - localTop - bottomInset, 1)
        let target = CGRect(
            x: view.bounds.minX,
            y: view.bounds.minY + localTop,
            width: view.bounds.width,
            height: height
        )
        if pageView.frame != target {
            pageView.frame = target
            DiagLog.write(
                "page frame top=\(target.minY) h=\(target.height) screenTop=\(screenTop) want=\(textInsets.top)"
            )
        }
        // Padding inside the box is horizontal only; the vertical placement is
        // the frame above.
        let inner = UIEdgeInsets(
            top: 0, left: textInsets.left, bottom: 0, right: textInsets.right
        )
        if pageView.textInsets != inner {
            pageView.textInsets = inner
        }
    }

}
#endif
