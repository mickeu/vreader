//
// Purpose: The paged reading surface for TXT and MD.
//
// One page controller, one drawing engine, one gesture owner:
//   - `UIPageViewController` provides the page turn (curl or slide) and owns
//     every horizontal drag; nothing in this file competes with it.
//   - Each page draws its text with Core Text into a plain view, so no TextKit
//     recogniser exists to swallow taps.
//   - A double tap toggles the bottom bar; a long press selects a word and lets
//     the system edit menu offer the reader's own selection card.
//
// The sheet is full-screen: the paper runs from the top of the display, under
// the glass chrome, and never stops at the bar. Only the text respects the
// reading area — first line at `firstLineTop` points below the screen top.
//
// @coordinates-with: CoreTextPageView.swift, CoreTextPaginator.swift,
//                    ReaderTextMetrics.swift, TXTBridgeShared.swift
//

#if canImport(UIKit)
import SwiftUI
import UIKit

@MainActor
final class CurlPageViewController: UIViewController, UIGestureRecognizerDelegate {
    let index: Int
    private let attributedText: NSAttributedString
    private let config: TXTViewConfig
    private var textInsets: UIEdgeInsets
    /// UTF-16 offset of this page's first character within the chapter.
    private let globalStart: Int

    /// Draws the page with Core Text and owns no gestures of its own.
    private let pageView = CoreTextPageView()
    /// Full-screen paper behind the text, so the sheet runs under the chrome.
    private let backdrop = UIView()

    /// Where this page sat on screen when it was first laid out. Fixed from then
    /// on: the value must not follow the transition's movement.
    private var settledOriginY: CGFloat?

    /// The word under the current long press, for the edit menu's actions.
    private var pendingSelection: NSRange?
    private lazy var editMenuInteraction = UIEditMenuInteraction(delegate: self)

    init(
        index: Int,
        attributedText: NSAttributedString,
        config: TXTViewConfig,
        textInsets: UIEdgeInsets,
        globalStart: Int
    ) {
        self.index = index
        self.attributedText = attributedText
        self.config = config
        self.textInsets = textInsets
        self.globalStart = globalStart
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()

        // Opaque: this controller IS the sheet, so both faces must be painted.
        view.backgroundColor = config.backgroundColor
        // A page controller may inset its children; letting our paper overflow
        // is what keeps the sheet running under the glass. The page controller
        // itself clips to its own bounds, so the fold is still correct.
        view.clipsToBounds = false

        backdrop.backgroundColor = config.backgroundColor
        backdrop.isUserInteractionEnabled = false
        view.addSubview(backdrop)

        pageView.attributedText = attributedText
        pageView.isUserInteractionEnabled = true
        view.addSubview(pageView)

        // Copied from the reference reader's page controller: exactly two
        // recognisers on the page's root view, and a delegate that lets every
        // gesture coexist. Page turning belongs to the page controller.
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

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutSheet()
    }

    // MARK: - Layout

    /// Paper covers the whole screen; text sits in the reading band.
    ///
    /// Both are expressed in SCREEN coordinates and converted back into this
    /// page's space. UIKit hands each page a frame that may already be inset —
    /// working from `view.bounds` would give a text block narrower or lower than
    /// the box the paginator measured, which is exactly how the first line ended
    /// up 175pt down instead of 110.
    private func layoutSheet() {
        let window: UIView = view.window ?? view
        // Measured ONCE, on the first layout after the page is attached.
        // `view.convert` moves with the curl transition, so re-measuring every
        // pass made different pages sit at different heights — that is exactly
        // the "two different first-line gaps" the reader saw.
        if settledOriginY == nil, view.window != nil {
            settledOriginY = view.convert(CGPoint.zero, to: window).y
            DiagLog.write("page settledOrigin=\(settledOriginY ?? -1)")
        }
        let origin = CGPoint(x: 0, y: settledOriginY ?? 0)
        let screen = window.bounds.size

        let paper = CGRect(x: -origin.x, y: -origin.y, width: screen.width, height: screen.height)
        if backdrop.frame != paper {
            backdrop.frame = paper
        }

        let top = textInsets.top
        let bottom = textInsets.bottom
        let text = CGRect(
            x: textInsets.left - origin.x,
            y: top - origin.y,
            width: max(screen.width - textInsets.left - textInsets.right, 1),
            height: max(screen.height - top - bottom, 1)
        )
        if pageView.frame != text {
            pageView.frame = text
            DiagLog.write(
                "page y=\(Int(text.minY)) h=\(Int(text.height)) pageOrigin=\(Int(origin.y)) want=\(Int(top))"
            )
        }
    }

    // MARK: - Gestures

    /// Two page controllers can be alive during a transition and both see the
    /// same double tap, so de-duplication belongs to the host, not to a page.
    weak var host: CurlPageHostViewController?

    @objc private func handleDoubleTap() {
        host?.reportDoubleTap()
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            break
        case .cancelled, .failed:
            clearSelection()
            return
        default:
            return
        }

        let point = gesture.location(in: pageView)
        guard let index = pageView.characterIndex(at: point),
              let word = pageView.wordRange(at: index)
        else { return }

        pageView.selectedRange = word
        pendingSelection = word
        editMenuInteraction.presentEditMenu(
            with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point)
        )
        DiagLog.write("long press selected \(word.length) chars")
    }

    private func clearSelection() {
        pageView.selectedRange = nil
        pendingSelection = nil
    }

    /// Every gesture may run alongside the others; the page controller's own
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
        view.setNeedsLayout()
    }
}

// MARK: - Selection card

extension CurlPageViewController: UIEditMenuInteractionDelegate {
    /// The reader's own card — highlight / note / define / translate — because
    /// that card is a product feature, not a rendering detail of a text view.
    ///
    /// The protocol declares these methods nonisolated; this class is main-actor
    /// bound, so each one hops onto the main actor explicitly.
    nonisolated func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        menuFor configuration: UIEditMenuConfiguration,
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        MainActor.assumeIsolated {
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
    }

    nonisolated func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        willDismissMenuFor configuration: UIEditMenuConfiguration,
        animator: UIEditMenuInteractionAnimating?
    ) {
        MainActor.assumeIsolated {
            clearSelection()
        }
    }
}

// MARK: - Host

/// Wraps the system page controller. It owns nothing reader-specific: pages are
/// built on demand from the navigator, and the only state kept here is which
/// index is on screen.
final class CurlPageHostViewController: UIViewController,
    UIPageViewControllerDataSource,
    UIPageViewControllerDelegate {

    var onPageChanged: ((Int) -> Void)?

    private var navigator: NativeTextPageNavigator?
    private var attributedText: NSAttributedString?
    private var config = TXTViewConfig()
    private var textInsets: UIEdgeInsets = .zero
    private var currentIndex = 0
    private var isCurl = true
    private var controller: UIPageViewController?
    private var isSyncingIndex = false
    private var syncGeneration = 0
    /// One clock for the whole reader: two pages can both see the same tap.
    private var lastDoubleTapAt: Date?

    func reportDoubleTap() {
        let now = Date()
        if let last = lastDoubleTapAt, now.timeIntervalSince(last) < 0.25 { return }
        lastDoubleTapAt = now
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    }

    init(isCurl: Bool) {
        self.isCurl = isCurl
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = config.backgroundColor

        // Slide and curl are the SAME reader: one paged model, one page
        // controller, only the transition style differs.
        let controller = UIPageViewController(
            transitionStyle: isCurl ? .pageCurl : .scroll,
            navigationOrientation: .horizontal,
            options: isCurl ? [.spineLocation: UIPageViewController.SpineLocation.min.rawValue] : [:]
        )
        controller.dataSource = self
        controller.delegate = self
        controller.view.backgroundColor = config.backgroundColor
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        addChild(controller)
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
        self.controller = controller
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The page controller's view must cover the whole host: the pages draw
        // their paper wider than their own frames (so it runs under the glass),
        // and only this container decides how much of that survives.
        if let live = controller, live.view.frame != view.bounds {
            live.view.frame = view.bounds
        }
    }

    /// SwiftUI is taking the reader down.
    func tearDown() {
        controller?.dataSource = nil
        controller?.delegate = nil
        onPageChanged = nil
        guard let live = controller else { return }
        live.willMove(toParent: nil)
        live.view.removeFromSuperview()
        live.removeFromParent()
        controller = nil
    }

    // MARK: - Content

    func apply(
        navigator: NativeTextPageNavigator?,
        attributedText: NSAttributedString?,
        config: TXTViewConfig,
        textInsets: UIEdgeInsets,
        page: Int
    ) {
        let textChanged = !Self.sameContent(self.attributedText, attributedText)
        let paginationChanged = self.navigator !== navigator
            || (self.navigator?.totalPages ?? -1) != (navigator?.totalPages ?? -2)
        let configChanged = self.config.fontSize != config.fontSize
            || self.config.fontName != config.fontName
            || self.config.lineSpacing != config.lineSpacing
            || self.config.textColor != config.textColor
            || self.config.backgroundColor != config.backgroundColor
        let insetsChanged = self.textInsets != textInsets

        self.navigator = navigator
        self.attributedText = attributedText
        self.config = config
        self.textInsets = textInsets
        view.backgroundColor = config.backgroundColor
        controller?.view.backgroundColor = config.backgroundColor

        for page in controller?.viewControllers ?? [] {
            (page as? CurlPageViewController)?.updateTextInsets(textInsets)
        }

        let needsJump = textChanged || paginationChanged || configChanged || insetsChanged
            || min(max(page, 0), max((navigator?.totalPages ?? 1) - 1, 0)) != currentIndex
        guard needsJump else { return }

        let clamped = min(max(page, 0), max((navigator?.totalPages ?? 1) - 1, 0))
        guard let target = makePage(clamped) else { return }
        // Direction must be decided BEFORE the index moves.
        let direction: UIPageViewController.NavigationDirection = clamped >= currentIndex
            ? .forward
            : .reverse
        currentIndex = clamped
        isSyncingIndex = true

        // Generation, not a bare boolean: UIKit can skip the completion for a
        // non-animated swap, and an old backstop must not clear a newer sync.
        syncGeneration += 1
        let generation = syncGeneration
        controller?.setViewControllers([target], direction: direction, animated: false) {
            [weak self] _ in
            guard let self, self.syncGeneration == generation else { return }
            self.isSyncingIndex = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.syncGeneration == generation else { return }
            self.isSyncingIndex = false
        }
    }

    /// Content, not object identity: SwiftUI hands over a fresh instance on
    /// ordinary redraws, and comparing identity rebuilt the page every turn.
    private static func sameContent(_ lhs: NSAttributedString?, _ rhs: NSAttributedString?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (old?, new?): return old.isEqual(to: new)
        default: return false
        }
    }

    private func makePage(_ index: Int) -> CurlPageViewController? {
        guard let navigator, let attributedText, navigator.totalPages > 0 else { return nil }
        let clamped = min(max(index, 0), navigator.totalPages - 1)
        guard let slice = navigator.attributedText(forPage: clamped, from: attributedText) else {
            return nil
        }
        let pageStart = navigator.charRange(page: clamped)?.location ?? 0
        let page = CurlPageViewController(
            index: clamped,
            attributedText: slice,
            config: config,
            textInsets: textInsets,
            globalStart: pageStart
        )
        page.host = self
        return page
    }

    // MARK: - Data source / delegate

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? CurlPageViewController else { return nil }
        return makePage(current.index - 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let current = viewController as? CurlPageViewController else { return nil }
        return makePage(current.index + 1)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        guard completed, !isSyncingIndex,
              let visible = pageViewController.viewControllers?.first as? CurlPageViewController,
              visible.index != currentIndex
        else { return }
        currentIndex = visible.index
        onPageChanged?(visible.index)
    }
}

// MARK: - SwiftUI bridge

struct CurlPagedTextView: UIViewControllerRepresentable {
    let navigator: NativeTextPageNavigator?
    let fullAttributedText: NSAttributedString?
    let fullText: String
    let config: TXTViewConfig
    let currentPage: Int
    /// 仿真 (.pageCurl) or 平移 (.scroll). Everything else is identical.
    let isCurl: Bool
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onPageChanged: (Int) -> Void

    private var insets: UIEdgeInsets {
        UIEdgeInsets(
            top: topInset,
            left: ReaderTextMetrics.textInset,
            bottom: bottomInset,
            right: ReaderTextMetrics.textInset
        )
    }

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

    static func dismantleUIViewController(
        _ host: CurlPageHostViewController,
        coordinator: Void
    ) {
        host.tearDown()
    }
}
#endif
