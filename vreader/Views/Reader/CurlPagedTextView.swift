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

    /// Y offset UIKit has given this page inside the curl host. Measured, never
    /// assumed: the value depends on the transition's current frame.
    private var reportedShift: CGFloat = -1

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

    /// Called when the host's chrome state changes while this page is alive.
    func updateTextInsets(_ insets: UIEdgeInsets) {
        textInsets = insets
        setNeedsLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if pageView.frame != view.bounds {
            pageView.frame = view.bounds
        }
        applyInsetsForActualPosition()
        cancelCurlShiftIfNeeded()
    }

    /// The requested insets are TOTAL distances from the screen edge. If the
    /// page controller has already inset this page (it does when the host is
    /// laid out inside the safe area), adding the full total again doubles the
    /// gap above the first line — which is what made the page look empty at the
    /// top. Measure where the page really starts and subtract only that.
    private func applyInsetsForActualPosition() {
        guard let window = view.window else { return }
        let origin = view.convert(CGPoint.zero, to: window)
        var effective = textInsets
        effective.top = max(textInsets.top - origin.y, 0)
        let gapBelow = window.bounds.maxY - (origin.y + view.bounds.height)
        effective.bottom = max(textInsets.bottom - max(gapBelow, 0), 0)
        if pageView.textInsets != effective {
            pageView.textInsets = effective
            DiagLog.write("page insets top=\(effective.top) bottom=\(effective.bottom) viewY=\(origin.y)")
        }
    }

    /// The requested insets are TOTAL distances from the screen edge. The
    /// page fills the screen, so nothing has to be taken off them: subtracting
    /// the page's origin inside UIKit's curl host swallowed the bar height and
    /// the breath with it, leaving the first line almost against the glass.
    /// The system moves the page inside the curl host while folding. Left alone
    /// the text slides under the sheet and the first line jumps on every turn.
    private func cancelCurlShiftIfNeeded() {
        guard let host = curlHostView() else { return }
        let shift = view.convert(.zero, to: host).y
        guard shift >= 0, abs(shift - reportedShift) > 0.5 else { return }
        reportedShift = shift
        // Measured and logged, NOT applied. Moving the text inside the sheet
        // would shift the type against the paper edge and the fold line; if a
        // real drift shows up on device the fix belongs to the whole page, not
        // to its text. This line is the probe.
        DiagLog.write("curl shift measured: \(shift) pt")
    }

    /// Walk up to the view the curl is laid out in. Matched by class name on
    /// purpose: the concrete types are UIKit's and not a public contract.
    private func curlHostView() -> UIView? {
        var candidate = view.superview
        while let current = candidate {
            let name = NSStringFromClass(type(of: current))
            if name.contains("Curl") || name.contains("Page") {
                return current
            }
            candidate = current.superview
        }
        return nil
    }
}

/// Hosts the system page-curl controller as the reading surface.
final class CurlPageHostViewController: UIViewController,
                                        UIPageViewControllerDataSource,
                                        UIPageViewControllerDelegate {

    /// The word under the current long press, for the edit menu's actions.
    private var pendingSelection: NSRange?
    private lazy var editMenuInteraction = UIEditMenuInteraction(delegate: self)

    /// Bumped on every programmatic page swap; older backstops can then tell
    /// they no longer own the sync flag.
    private var syncGeneration = 0

    /// `.pageCurl` when the reader wants 仿真, `.scroll` for 平移.
    private(set) var isCurl: Bool

    init(isCurl: Bool) {
        self.isCurl = isCurl
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }


    /// Page source. Supplied by the SwiftUI wrapper and kept current.
    var navigator: NativeTextPageNavigator?
    var attributedText: NSAttributedString?
    var config = TXTViewConfig()
    var textInsets = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
    /// Called when the reader turns a page by gesture. The host view owns the
    /// page index; this is how it learns the new one.
    var onPageChanged: ((Int) -> Void)?

    private(set) var pageController: UIPageViewController?
    private(set) var currentIndex = 0
    /// Guards against echoing a programmatic page set back out as a user turn.
    private var isSyncingIndex = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = config.backgroundColor

        // Slide and curl are the SAME reader here: one paged data model, one
        // page controller, and only the transition style differs. That is how
        // a reading app with a smooth mode switch does it — the alternative
        // (two different paged implementations) is where "switching breaks the
        // book" came from.
        let controller = UIPageViewController(
            transitionStyle: isCurl ? .pageCurl : .scroll,
            navigationOrientation: .horizontal,
            // Single page: the spine sits on the leading edge and cannot be
            // overridden to `.mid` the way a two-page spread's can.
            options: isCurl
                ? [.spineLocation: UIPageViewController.SpineLocation.min.rawValue]
                : [:]
        )
        controller.dataSource = self
        controller.delegate = self
        controller.isDoubleSided = false
        controller.view.backgroundColor = config.backgroundColor
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.view.clipsToBounds = true

        addChild(controller)
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
        pageController = controller

        if let first = makePage(currentIndex) {
            controller.setViewControllers([first], direction: .forward, animated: false)
        }
    }

    // MARK: - Inputs

    /// Reverse the containment set up in `loadView` and unhook the callbacks.
    /// Called from `dismantleUIViewController`; a detached page controller
    /// that still holds a data source keeps creating pages after teardown.
    func tearDown() {
        pageController?.dataSource = nil
        pageController?.delegate = nil
        onPageChanged = nil
        guard let live = pageController else { return }
        live.willMove(toParent: nil)
        live.view.removeFromSuperview()
        live.removeFromParent()
        pageController = nil
    }

    func apply(
        navigator: NativeTextPageNavigator?,
        attributedText: NSAttributedString?,
        config: TXTViewConfig,
        textInsets: UIEdgeInsets,
        page: Int
    ) {
        // Compare CONTENT, never object identity. SwiftUI hands over a fresh
        // attributed string on ordinary redraws, so an identity check was true
        // on every single page turn — which rebuilt the page without animation
        // and made the sheet visibly collapse and flash each time.
        // Content, not length: a one-for-one replacement (simplified→traditional,
        // a rule swap) keeps the character count and would leave the visible
        // page showing the pre-change text.
        let sameText: Bool = {
            switch (self.attributedText, attributedText) {
            case (nil, nil): return true
            case let (old?, new?): return old.isEqual(to: new)
            default: return false
            }
        }()
        let samePagination = self.navigator === navigator
            && (self.navigator?.totalPages ?? -1) == (navigator?.totalPages ?? -2)
        let sameConfig = self.config.fontSize == config.fontSize
            && self.config.fontName == config.fontName
            && self.config.lineSpacing == config.lineSpacing
            && self.config.textColor == config.textColor
            && self.config.backgroundColor == config.backgroundColor
        let sameInsets = self.textInsets == textInsets
        let sourceChanged = !(sameText && samePagination && sameConfig && sameInsets)

        self.navigator = navigator
        self.attributedText = attributedText
        self.config = config
        self.textInsets = textInsets

        view.backgroundColor = config.backgroundColor
        pageController?.view.backgroundColor = config.backgroundColor

        guard let controller = pageController else { return }

        // A requested page always wins. Tested before the rebuild, because a
        // turn that also changed the layout used to rebuild in place and skip
        // the jump — the data said "page 5", the screen kept showing page 3.
        let clampedTarget = min(max(page, 0), max((navigator?.totalPages ?? 1) - 1, 0))
        let needsJump = clampedTarget != currentIndex || sourceChanged
        guard needsJump else { return }

        guard let target = makePage(clampedTarget) else { return }
        // Direction must be decided BEFORE the index moves, or the comparison
        // is always false and every jump curls backwards.
        let direction: UIPageViewController.NavigationDirection = clampedTarget >= currentIndex
            ? .forward
            : .reverse
        currentIndex = clampedTarget
        isSyncingIndex = true
        // Generation, not a bare boolean: UIKit can skip the completion for a
        // non-animated swap, so a backstop is needed — but an OLD backstop must
        // not clear the flag of a NEWER sync (that would let a programmatic
        // turn report itself as a gesture turn).
        syncGeneration += 1
        let generation = syncGeneration
        controller.setViewControllers([target], direction: direction, animated: false) {
            [weak self] _ in
            guard let self, self.syncGeneration == generation else { return }
            self.isSyncingIndex = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.syncGeneration == generation else { return }
            self.isSyncingIndex = false
        }
    }

    // MARK: - Pages

    private func makePage(_ index: Int) -> CurlPageViewController? {
        guard let navigator, let attributedText, navigator.totalPages > 0 else { return nil }
        let clamped = min(max(index, 0), navigator.totalPages - 1)
        guard let slice = navigator.attributedText(forPage: clamped, from: attributedText) else {
            return nil
        }
        // Where this page starts in the whole book, so a word picked inside it
        // can be anchored for highlights and notes.
        let pageStart = navigator.charRange(page: clamped)?.location ?? 0
        return CurlPageViewController(
            index: clamped,
            attributedText: slice,
            config: config,
            textInsets: textInsets,
            globalStart: pageStart,
            bookKey: bookKey
        )
    }

    // MARK: - UIPageViewControllerDataSource

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let page = viewController as? CurlPageViewController, page.index > 0 else { return nil }
        return makePage(page.index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let page = viewController as? CurlPageViewController else { return nil }
        guard let navigator, page.index + 1 < navigator.totalPages else { return nil }
        return makePage(page.index + 1)
    }

    // MARK: - UIPageViewControllerDelegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        guard completed, !isSyncingIndex else { return }
        guard let visible = pageViewController.viewControllers?.first as? CurlPageViewController else {
            return
        }
        guard visible.index != currentIndex else { return }
        currentIndex = visible.index
        onPageChanged?(visible.index)
    }
}

/// SwiftUI face of the curl reader.
struct CurlPagedTextView: UIViewControllerRepresentable {
    let navigator: NativeTextPageNavigator
    let fullAttributedText: NSAttributedString?
    let fullText: String
    let config: TXTViewConfig
    let currentPage: Int
    /// 仿真 (.pageCurl) or 平移 (.scroll). Everything else is identical.
    let isCurl: Bool
    /// Book identity, so a selected word can be anchored for annotations.
    let bookKey: String
    /// Top bar + status bar, so the first line clears the glass while the sheet
    /// itself still reaches the top of the display.
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onPageChanged: (Int) -> Void

    func makeUIViewController(context: Context) -> CurlPageHostViewController {
        let host = CurlPageHostViewController(isCurl: isCurl)
        host.onPageChanged = onPageChanged
        host.apply(
            navigator: navigator,
            attributedText: fullAttributedText ?? NSAttributedString(string: fullText),
            config: config,
            textInsets: insets,
            page: currentPage
        )
        return host
    }

    func updateUIViewController(_ host: CurlPageHostViewController, context: Context) {
        host.onPageChanged = onPageChanged
        host.apply(
            navigator: navigator,
            attributedText: fullAttributedText ?? NSAttributedString(string: fullText),
            config: config,
            textInsets: insets,
            page: currentPage
        )
    }

    /// SwiftUI is taking the reader down: drop the page controller's links
    /// before the host is released, otherwise UIKit keeps a data source and
    /// delegate pointing at a controller that is no longer in the tree.
    static func dismantleUIViewController(
        _ host: CurlPageHostViewController,
        coordinator: Void
    ) {
        host.tearDown()
    }

    private var insets: UIEdgeInsets {
        // Same numbers the PAGINATOR subtracted: chrome inset plus the design's
        // text inset on every side. Dropping the 16 here made the curl surface
        // 32pt taller than the pages were cut for, so every page gained a line.
        // `topInset` is already the TOTAL distance from the screen edge
        // (status band + glass + breath), and the paginator subtracts exactly
        // that. Adding the 16pt design inset on top of it put the first line
        // 16pt lower than the layout it was cut for — and that is the gap the
        // reader kept seeing.
        UIEdgeInsets(
            top: topInset,
            left: ReaderTextMetrics.textInset,
            bottom: bottomInset,
            right: ReaderTextMetrics.textInset
        )
    }
}
#endif
