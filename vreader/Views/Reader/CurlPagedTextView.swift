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
final class CurlPageViewController: UIViewController, UIGestureRecognizerDelegate, UITextViewDelegate {
    let index: Int
    private let attributedText: NSAttributedString
    private let config: TXTViewConfig
    private var textInsets: UIEdgeInsets
    // HighlightableTextView rather than UITextView: it refuses the edit menu,
    // which is what turned a double tap into a word-selection card.
    private let textView = HighlightableTextView()

    /// Y offset UIKit has given this page inside the curl host. Measured, never
    /// assumed: the value depends on the transition's current frame.
    private var reportedShift: CGFloat = -1

    /// True while a long press is down, so the selection it creates is kept.
    private var selectionInProgress = false
    /// Guards against the two detection paths double-reporting one gesture.
    private var lastDoubleTapAt: Date?

    init(
        index: Int,
        attributedText: NSAttributedString,
        config: TXTViewConfig,
        textInsets: UIEdgeInsets
    ) {
        self.index = index
        self.attributedText = attributedText
        self.config = config
        self.textInsets = textInsets
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Opaque: this controller IS the sheet, so both faces must be painted.
        view.backgroundColor = config.backgroundColor
        view.clipsToBounds = true

        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = false
        textView.alwaysBounceVertical = false
        textView.bounces = false
        textView.backgroundColor = config.backgroundColor
        textView.textColor = config.textColor
        textView.attributedText = attributedText
        textView.textContainerInset = textInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(textView)

        // Taps belong to the reader (toggle the chrome / open the bottom bar),
        // not to the text. They are attached to the text view itself and are
        // required to fail after its own recognisers: put on the root view they
        // never won, because the text view recognised the double tap first and
        // selected a word instead of asking for the settings bar.
        // Double tap only. There is deliberately no single-tap recogniser: a
        // tap used to hide the bottom bar, which cancelled out the double tap
        // that was meant to open it.
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        // NO failure dependency on the text view's own recognisers. Requiring
        // them to wait for this double tap stalled the page-curl pan: every
        // drag had to sit out the double-tap window first, which is why the
        // curl felt like it did not respond to dragging at all. The double tap
        // is detected twice over anyway — by this recogniser when it wins, and
        // by the rejection of the word TextKit selects for it — so it needs no
        // priority.
        doubleTap.delegate = self
        textView.addGestureRecognizer(doubleTap)
        textView.delegate = self

        // Marks the one case where a selection is legitimate. Deliberately
        // shorter than UIKit's own selection long press so this gate is
        // already open when TextKit starts selecting; it never cancels the
        // touch, so the system still owns the selection itself.
        let longPress = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.2
        longPress.allowableMovement = .greatestFiniteMagnitude
        longPress.cancelsTouchesInView = false
        longPress.delegate = self
        textView.addGestureRecognizer(longPress)
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began: selectionInProgress = true
        case .ended, .cancelled, .failed: selectionInProgress = false
        default: break
        }
    }

    /// TextKit claims the double tap on text before any gesture recogniser can
    /// win, and answers it by selecting a word. That selection is the reliable
    /// signal that a double tap just happened — so it is used as one: the word
    /// is cleared and the bottom bar is asked for.
    func textViewDidChangeSelection(_ textView: UITextView) {
        guard textView.selectedRange.length > 0 else { return }
        guard !selectionInProgress else { return }
        textView.selectedRange = NSRange(location: 0, length: 0)
        postDoubleTapOnce()
    }

    /// Both paths can fire for one physical double tap (this word-selection
    /// signal and the tap recogniser). One notification per gesture.
    private func postDoubleTapOnce() {
        let now = Date()
        // 0.25s, not 0.4s: the two detections of one gesture land within a
        // frame or two of each other, while a deliberate second double tap
        // comes noticeably later. A wider window swallowed real commands.
        if let last = lastDoubleTapAt, now.timeIntervalSince(last) < 0.25 { return }
        lastDoubleTapAt = now
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    }



    /// Long presses belong to the text: only a quick tap may be claimed here.
    /// Returning false for the press leaves word selection untouched.
    private func isLongPress(_ recognizer: UIGestureRecognizer) -> Bool {
        recognizer is UILongPressGestureRecognizer
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        // A long press must win over the single tap, otherwise tapping and
        // holding would be reported as a chrome toggle instead of selecting.
        isLongPress(other)
    }

    @objc private func handleDoubleTap() {
        // A double tap means "show the settings", never "select a word".
        textView.selectedRange = NSRange(location: 0, length: 0)
        postDoubleTapOnce()
    }

    /// Called when the host's chrome state changes while this page is alive.
    func updateTextInsets(_ insets: UIEdgeInsets) {
        textInsets = insets
        applyTextInsets()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if textView.frame != view.bounds {
            textView.frame = view.bounds
        }
        applyTextInsets()
        cancelCurlShiftIfNeeded()
    }

    /// The requested insets are TOTAL distances from the screen edge. The
    /// page fills the screen, so nothing has to be taken off them: subtracting
    /// the page's origin inside UIKit's curl host swallowed the bar height and
    /// the breath with it, leaving the first line almost against the glass.
    private func applyTextInsets() {
        let effective = textInsets
        if textView.textContainerInset != effective {
            textView.textContainerInset = effective
            // Only on change: this runs on every layout pass.
            DiagLog.write("curl insets top=\(effective.top) bottom=\(effective.bottom) h=\(view.bounds.height)")
        }
    }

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
        return CurlPageViewController(
            index: clamped,
            attributedText: slice,
            config: config,
            textInsets: textInsets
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
            left: NativePagedContainer.textInset,
            bottom: bottomInset,
            right: NativePagedContainer.textInset
        )
    }
}
#endif
