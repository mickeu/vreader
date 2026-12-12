// Purpose: SwiftUI view that renders one page at a time using NativeTextPageNavigator.
// Used by TXT/MD containers when layout is set to paged mode.
//
// Key decisions:
// - Renders the current page's text in a non-scrollable UITextView.
// - Listens for .readerNextPage/.readerPreviousPage notifications for tap zone navigation.
// - Shows page indicator ("Page X of Y") at the bottom.
// - Supports both plain text and attributed text.
// - Posts .readerPositionDidChange after page changes for AI panel context.
// - Bug #215 / GH #837: container owns a single-tap recognizer that routes
//   through `ReaderTapZoneRouter` (paged layout → side-tap page-turn,
//   center-tap chrome-toggle; scroll / nil layout → chrome-toggle for every
//   tap). The textView keeps `isSelectable = true` so long-press selection
//   still produces a `SelectionPopover`; the tap recognizer requires that
//   the long-press gesture failed, so single-tap and selection do not
//   conflict.
//
// @coordinates-with: NativeTextPageNavigator.swift, TXTReaderContainerView.swift,
//   MDReaderContainerView.swift, ReaderTapZoneRouter.swift, PageTurnAnimator.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

/// Single-page text view for native TXT/MD paged mode.
struct NativeTextPagedView: UIViewRepresentable {
    let navigator: NativeTextPageNavigator
    /// The full plain text (for extracting current page content).
    let fullText: String
    /// The full attributed text (for MD rich formatting). Nil for plain TXT.
    let fullAttributedText: NSAttributedString?
    /// Theme-aware text view configuration.
    let config: TXTViewConfig
    /// Explicit page index so SwiftUI detects page changes and triggers updateUIView.
    let currentPage: Int
    /// Page turn animation style.
    let pageTurnAnimation: PageTurnAnimation
    /// Bug #215 / GH #837: the active layout preference. Threaded into the
    /// container so its tap recognizer routes via `ReaderTapZoneRouter`. In
    /// `.paged` left/right zones produce `.readerNextPage` /
    /// `.readerPreviousPage`; in `.scroll` (and the safe `nil` default) every
    /// tap collapses to `.readerContentTapped` — matching the bridge tap
    /// router added in PR #1098 (Bug #239).
    var layout: EPUBLayoutPreference? = nil
    /// Extra interior insets so the page turn can run edge-to-edge across the
    /// whole screen while the text still starts below the chrome. Padding the
    /// SwiftUI container instead would make the curl stop at the chrome line,
    /// which reads as a clipped animation rather than a page.
    var contentInsets: EdgeInsets = EdgeInsets()

    func makeUIView(context: Context) -> NativePagedContainer {
        let container = NativePagedContainer()
        container.coordinator = context.coordinator
        container.applyConfig(config)
        container.pagedLayout = layout
        // The drag path reads this off the container, not the struct. Without
        // it the container kept its `.slide` default and "仿真" never ran —
        // every drag played a slide no matter what the setting said.
        container.pageTurnAnimation = pageTurnAnimation
        container.applyContentInsets(contentInsets)
        Self.applyContent(
            to: container.textView,
            coordinator: context.coordinator,
            page: currentPage,
            fullAttributedText: fullAttributedText,
            fullText: fullText,
            navigator: navigator
        )
        context.coordinator.recordRenderedState(
            currentPage: currentPage,
            fullAttributedText: fullAttributedText,
            config: config
        )
        container.accessibilityIdentifier = "nativeTextPagedView"
        return container
    }

    func updateUIView(_ container: NativePagedContainer, context: Context) {
        let coordinator = context.coordinator

        container.applyConfig(config)
        container.pagedLayout = layout
        // A settings change lands here, not in `makeUIView`.
        container.pageTurnAnimation = pageTurnAnimation
        container.applyContentInsets(contentInsets)

        // Apply only when a page, attributed-text identity, or render config
        // changed. SwiftUI body refreshes otherwise must not reset TextKit.
        let contentChanged = coordinator.needsContentApply(
            currentPage: currentPage,
            fullAttributedText: fullAttributedText,
            config: config
        )
        let oldPage = coordinator.lastPage
        if oldPage != currentPage && oldPage >= 0 {
            let direction: PageTurnAnimator.Direction = currentPage > oldPage ? .forward : .backward
            let targetPage = currentPage
            let targetText = fullAttributedText
            let targetPlain = fullText
            let targetNavigator = navigator
            let targetConfig = config
            // Claim the page immediately so a SwiftUI update landing mid-flight
            // does not queue the same turn twice. The content identity is
            // recorded only once the page is actually painted, so a failed or
            // skipped animation still re-applies on the next pass.
            coordinator.claimPage(targetPage)
            container.animatePageChange(
                animation: pageTurnAnimation,
                direction: direction,
                prepareContent: { (scratch: UIView) in
                    // Render the next page into a throwaway view. TextKit does
                    // its re-layout here, off the animation's critical path.
                    let scratchText = UITextView()
                    scratchText.isEditable = false
                    scratchText.isSelectable = false
                    scratchText.backgroundColor = .clear
                    scratchText.textContainerInset = container.textView.textContainerInset
                    scratchText.textContainer.lineFragmentPadding = 0
                    scratchText.alwaysBounceVertical = false
                    scratchText.bounces = false
                    // Attach and size it BEFORE the text lands, so the offset
                    // `applyContent` parks is computed against the real
                    // viewport. Filling a zero-sized, unattached text view and
                    // sizing it afterwards risks the snapshot drawing the new
                    // page a few points off.
                    scratch.addSubview(scratchText)
                    scratchText.frame = scratch.bounds
                    Self.applyContent(
                        to: scratchText,
                        coordinator: coordinator,
                        page: targetPage,
                        fullAttributedText: targetText,
                        fullText: targetPlain,
                        navigator: targetNavigator
                    )
                }
            ) {
                Self.applyContent(
                    to: container.textView,
                    coordinator: coordinator,
                    page: targetPage,
                    fullAttributedText: targetText,
                    fullText: targetPlain,
                    navigator: targetNavigator
                )
                coordinator.recordRenderedState(
                    currentPage: targetPage,
                    fullAttributedText: targetText,
                    config: targetConfig
                )
            }
        } else if contentChanged {
            coordinator.recordRenderedState(
                currentPage: currentPage,
                fullAttributedText: fullAttributedText,
                config: config
            )
            Self.applyContent(
                to: container.textView,
                coordinator: coordinator,
                page: currentPage,
                fullAttributedText: fullAttributedText,
                fullText: fullText,
                navigator: navigator
            )
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    // MARK: - Private

    /// Renders one page of the book into the paged text view.
    ///
    /// Page and text are explicit parameters rather than reads of `self`:
    /// a page turn runs its `change` closure after an animation completes, and
    /// by then SwiftUI may already have created a newer representable. Reading
    /// the captured `self` would then paint the wrong page under the animation
    /// that was started for a different one.
    private static func applyContent(
        to textView: UITextView,
        coordinator: Coordinator,
        page: Int,
        fullAttributedText: NSAttributedString?,
        fullText: String,
        navigator: NativeTextPageNavigator
    ) {
        // UIKit resets a text view to the top-left and re-runs layout every
        // time its text is replaced. In a paged reader that is one flash and
        // one jump per page turn, which reads as the lines bobbing under the
        // top bar. Parking the content offset at the inset before AND after
        // the swap keeps the scroll position out of the equation, so the only
        // thing that changes between pages is which glyphs are shown.
        let parked = CGPoint(x: 0, y: -textView.textContainerInset.top)
        textView.contentOffset = parked

        if let attrText = fullAttributedText,
           let pageAttr = coordinator.attributedPage(
               currentPage: page,
               navigator: navigator,
               attributedText: attrText
           ) {
            textView.attributedText = pageAttr
        } else if let pageText = navigator.pageText(from: fullText, page: page) {
            textView.text = pageText
        } else {
            textView.text = ""
        }

        if textView.contentOffset != parked {
            textView.contentOffset = parked
        }
    }

    final class Coordinator {
        private struct AttributedPageCacheKey: Hashable {
            let textID: ObjectIdentifier
            let page: Int
        }

        var lastPage: Int = -1
        private var lastAttributedTextID: ObjectIdentifier?
        private var lastConfig: TXTViewConfig?
        private var attributedPageCache: [AttributedPageCacheKey: NSAttributedString] = [:]
        private var memoryWarningObserver: NSObjectProtocol?

        init() {
            memoryWarningObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.attributedPageCache.removeAll(keepingCapacity: false)
            }
        }

        deinit {
            if let memoryWarningObserver {
                NotificationCenter.default.removeObserver(memoryWarningObserver)
            }
        }

        @MainActor
        func attributedPage(
            currentPage: Int,
            navigator: NativeTextPageNavigator,
            attributedText: NSAttributedString
        ) -> NSAttributedString? {
            let textID = ObjectIdentifier(attributedText)
            let requestedKey = AttributedPageCacheKey(textID: textID, page: currentPage)
            if let cached = attributedPageCache[requestedKey] {
                return cached
            }

            // Keep the requested page and immediate neighbors warm. The fixed
            // five-entry cap bounds retained rich-text memory across chapters.
            let originalPage = navigator.currentPage
            defer { navigator.jumpToPage(originalPage) }
            for page in (currentPage - 1)...(currentPage + 1) where page >= 0 && page < navigator.totalPages {
                let key = AttributedPageCacheKey(textID: textID, page: page)
                if attributedPageCache[key] == nil {
                    navigator.jumpToPage(page)
                    if let pageText = navigator.currentPageAttributedText(from: attributedText) {
                        attributedPageCache[key] = pageText
                    }
                }
            }

            if attributedPageCache.count > 5 {
                let retainedPages = Set((currentPage - 2)...(currentPage + 2))
                attributedPageCache = attributedPageCache.filter {
                    $0.key.textID == textID && retainedPages.contains($0.key.page)
                }
            }
            return attributedPageCache[requestedKey]
        }

        func needsContentApply(
            currentPage: Int,
            fullAttributedText: NSAttributedString?,
            config: TXTViewConfig
        ) -> Bool {
            currentPage != lastPage
                || lastAttributedTextID != fullAttributedText.map(ObjectIdentifier.init)
                || !(lastConfig?.renderingEquals(config) ?? false)
        }

        /// Marks `page` as in flight before its content is painted. Keeps a
        /// mid-animation SwiftUI pass from starting the same turn again.
        func claimPage(_ page: Int) {
            lastPage = page
        }

        /// Drops a claimed-but-never-rendered page so the next update redraws
        /// whatever page the reader is actually on.
        func resetClaimedPage() {
            lastPage = -1
        }

        func recordRenderedState(
            currentPage: Int,
            fullAttributedText: NSAttributedString?,
            config: TXTViewConfig
        ) {
            lastPage = currentPage
            lastAttributedTextID = fullAttributedText.map(ObjectIdentifier.init)
            lastConfig = config
        }
    }
}

/// Container UIView that holds a UITextView and supports page turn animations.
@MainActor
final class NativePagedContainer: UIView, UIGestureRecognizerDelegate, UITextViewDelegate {
    /// Drops an in-flight page turn when this view leaves the hierarchy, so a
    /// queued page never runs against detached geometry.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            // Queued turns never ran, and `claimPage` already recorded their
            // targets. Forgetting them here keeps the container from believing
            // it is showing a page it never drew.
            PageTurnAnimator.discardPending(for: self)
            discardClaimedPages()
        }
    }

    /// Forgets page targets that were claimed but never rendered.
    private func discardClaimedPages() {
        coordinator?.resetClaimedPage()
    }
    /// Bug #215 / GH #837: per-side `textContainerInset` on the paged
    /// `UITextView`. Exposed as a static constant so the MD container can
    /// subtract `2 × textInset` from the measured GeometryReader proxy
    /// before paginating — pagination must compute pages for the textView's
    /// usable interior (proxy − textContainerInset on both axes), not the
    /// raw container size. Without parity the paginator packs more glyphs
    /// per page than the renderer can display, and the last 1–2 lines get
    /// clipped (Cause 1 in the bug doc).
    static let textInset: CGFloat = 16

    /// Gap that still counts as a double tap. Readium's host waits its own
    /// 0.35s window; both read this so a tap feels the same in every format.
    static let tapDoubleTapWindow: TimeInterval = 0.35

    /// The representable's coordinator for the current mount. Weak: the
    /// representable owns it, and the container only needs it to forget a page
    /// target that never rendered.
    weak var coordinator: NativeTextPagedView.Coordinator?

    let textView: UITextView = {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.textContainerInset = UIEdgeInsets(
            top: NativePagedContainer.textInset,
            left: NativePagedContainer.textInset,
            bottom: NativePagedContainer.textInset,
            right: NativePagedContainer.textInset
        )
        // Bug #215 / GH #837: match NativeTextPaginator's
        // `lineFragmentPadding = 0` (NativeTextPaginator.swift:102). Without
        // this parity each rendered line costs an extra ~5pt of horizontal
        // padding the paginator does not account for; long lines reflow
        // differently between paginator and renderer, drifting page
        // boundaries.
        tv.textContainer.lineFragmentPadding = 0
        tv.translatesAutoresizingMaskIntoConstraints = false
        return tv
    }()

    /// Bug #215 / GH #837: current layout preference; consulted by the tap
    /// recognizer to decide between page-turn (paged) and chrome-toggle
    /// (scroll / nil). Defaults to nil so a freshly-instantiated container
    /// (e.g. in a unit test or a pre-wiring path) is scroll-equivalent.
    var pagedLayout: EPUBLayoutPreference?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(textView)
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: topAnchor),
            textView.leadingAnchor.constraint(equalTo: leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        // The container observes its own text view's selection so a tap can
        // never leave a word selected: only the long-press watcher below may
        // start one. This is a normal delegate, not a gesture-recognizer
        // delegate — hijacking UIKit's own recognizers is what crashed.
        textView.delegate = self

        // Bug #215 — install a single-tap recognizer that routes through
        // `ReaderTapZoneRouter`. The textView keeps `isSelectable = true`
        // so long-press selection still works; the long-press recognizer
        // resolves first because UIKit's default disambiguation lets the
        // long-press hold defer the single tap, and a quick single tap
        // (which doesn't transition the long-press to "began") fires this
        // handler.
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleContentTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false

        // A double tap controls only the bottom reading-settings chrome. Make
        // the single recognizer wait, otherwise UIKit dispatches two ordinary
        // page/chrome taps before it recognizes the double tap.
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleContentDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        tap.require(toFail: doubleTap)
        addGestureRecognizer(tap)
        addGestureRecognizer(doubleTap)
        ownTap = tap
        ownDoubleTap = doubleTap
        // TextKit's own recognisers answer taps with a word selection. They
        // only consult the delegate, so route them through this container for
        // the "long press only" rule to reach them.
        for existing in textView.gestureRecognizers ?? [] {
            guard let builtIn = existing as? UITapGestureRecognizer,
                  builtIn.numberOfTapsRequired == 2 else { continue }
            builtIn.require(toFail: doubleTap)
        }

        // Swipe is the gesture readers reach for first. Paged layout only:
        // in scroll layout the same drag is the scroll, and paging here would
        // move the page instead of the text. The flag is checked at gesture
        // time, so a layout change takes effect without rebuilding.
        // `UISwipeGestureRecognizer` needs the text view's own scroll pan to
        // fail first, and that pan starts on the first horizontal movement
        // instead of failing — which left swipes doing nothing at all in paged
        // mode. A pan that claims itself only once the drag is clearly
        // horizontal competes fairly with scrolling and wins on a page turn.
        let horizontalPan = HorizontalDragRecognizer(target: self, action: #selector(handleHorizontalPan(_:)))
        horizontalPan.delegate = self
        // A screenshot taken the instant the finger moves is wasted work for
        // every accidental nudge; the pan only claims the touch once it is
        // clearly a drag, and `beginFollowingTurn` then captures the sheet.
        horizontalPan.isEnabled = true
        // Once this pan claims a horizontal drag the text must stop following
        // the finger: without it the page turns while the words drift sideways.
        horizontalPan.cancelsTouchesInView = true
        addGestureRecognizer(horizontalPan)
        horizontalPagingPan = horizontalPan

        let watch = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPressWatch(_:)))
        watch.cancelsTouchesInView = false
        watch.delegate = self
        addGestureRecognizer(watch)
        longPressWatch = watch
    }

    /// Tracks long-press starts so a tap recogniser still waiting for its
    /// second tap can be cancelled, instead of swallowing the gesture.
    private var longPressWatch: UILongPressGestureRecognizer?
    /// Our own tap recognisers, so long-press handling never touches the
    /// text view's built-in selection gestures.
    private weak var ownTap: UITapGestureRecognizer?
    private weak var ownDoubleTap: UITapGestureRecognizer?
    /// The horizontal drag that turns pages, gated on paged layout.
    private weak var horizontalPagingPan: HorizontalDragRecognizer?
    /// Sheet currently following the finger, nil between gestures.
    var pageTurnAnimation: PageTurnAnimation = .slide
    private var followingTurn: PageTurnAnimator.DragTurn?
    /// Which way the in-flight drag is pulling.
    private var followingTurnIsForward = true
    /// Peak horizontal speed seen during this drag, so a flick still registers
    /// when the finger has already slowed by the time it lifts.
    private var peakHorizontalVelocity: CGFloat = 0
    /// True between a long press starting and the finger lifting.
    private var selectionInProgress = false
    /// True once this drag has been declared horizontal and its sheet started.
    private var dragDirectionLocked = false

    /// Routes a horizontal swipe through the same tap-zone decision a tap
    /// would make, so swipe, tap and the animation setting all agree.
    @objc private func handleHorizontalPan(_ drag: HorizontalDragRecognizer) {
        // The recogniser has already refused vertical travel and a live
        // selection, so every callback here is a page turn in progress.
        switch drag.state {
        case .began:
            dragDirectionLocked = true
            peakHorizontalVelocity = 0
            let direction: PageTurnAnimator.Direction =
                drag.direction > 0 ? .forward : .backward
            beginFollowingTurn(direction: direction)
        case .changed:
            // Keep the largest magnitude, not the latest sample: a flick
            // registers on its peak speed even after the finger has eased off.
            if abs(drag.horizontalVelocity) > abs(peakHorizontalVelocity) {
                peakHorizontalVelocity = drag.horizontalVelocity
            }
            updateFollowingTurn(drag)
        case .ended:
            defer {
                dragDirectionLocked = false
                peakHorizontalVelocity = 0
            }
            if settleFollowingTurn(drag) { return }
            let width = bounds.width
            guard width > 0 else { return }
            let translationX = drag.translation.x
            let farEnough = abs(translationX) >= width * 0.25
            let flicked = abs(peakHorizontalVelocity) >= 800
            guard farEnough || flicked else { return }
            let forward = farEnough
                ? translationX < 0
                : peakHorizontalVelocity < 0
            NotificationCenter.default.post(
                name: forward ? .readerNextPage : .readerPreviousPage,
                object: nil
            )
        case .cancelled, .failed:
            dragDirectionLocked = false
            peakHorizontalVelocity = 0
            cancelFollowingTurn()
        default:
            break
        }
    }

    /// Abandons the live turn: nothing was committed, so the sheet folds back
    /// to rest over the page the host still holds.
    private func cancelFollowingTurn() {
        followingTurnIsForward = true
        guard let turn = followingTurn else { return }
        followingTurn = nil
        turn.cancel()
    }

    private func beginFollowingTurn(direction: PageTurnAnimator.Direction) {
        followingTurn = nil
        guard pagedLayout == .paged else { return }
        followingTurnIsForward = direction == .forward
        followingTurn = PageTurnAnimator.beginDragTurn(
            container: self,
            animation: pageTurnAnimation,
            direction: direction
        )
    }

    private func updateFollowingTurn(_ drag: HorizontalDragRecognizer) {
        guard let followingTurn, bounds.width > 0 else { return }
        let dx = drag.translation.x
        // A drag against the current direction pulls the sheet back to rest
        // instead of following past the edge.
        let progress = followingTurnIsForward
            ? -dx / bounds.width
            : dx / bounds.width
        followingTurn.update(
            progress: progress,
            touchY: drag.location.y
        )
    }

    /// Applies the release decision. Returns true when a page turn was started,
    /// so the caller stops before posting the old notification path.
    @discardableResult
    private func settleFollowingTurn(_ drag: HorizontalDragRecognizer) -> Bool {
        guard let turn = followingTurn, pagedLayout == .paged else {
            followingTurn = nil
            return false
        }
        let width = bounds.width
        guard width > 0 else {
            followingTurn = nil
            turn.cancel()
            return false
        }
        let dx = drag.translation.x
        let peak = peakHorizontalVelocity
        peakHorizontalVelocity = 0
        let progress = followingTurnIsForward ? -dx / width : dx / width
        let forward = followingTurnIsForward
        let committed = progress >= 0.25 || abs(peak) >= 800
        if committed {
            // The page itself is never advanced here: the host owns the index
            // (`currentPage`), the notification asks for exactly one turn, and
            // the settle below only animates the paper away. Dragging from the
            // view used to advance the navigator's page on its own, so the
            // rendered page and the host's index drifted apart and returning to
            // the book reopened at the page it had been left on before.
            followingTurn = nil
            NotificationCenter.default.post(
                name: forward ? .readerNextPage : .readerPreviousPage,
                object: nil
            )
            turn.settle(progress: 1, threshold: 0.25, velocity: peak)
        } else {
            followingTurn = nil
            turn.cancel()
        }
        return committed
    }

    /// Any selection that did not come from a long press is dropped at once.
    /// A double tap on text made WebKit select a word and open its menu before
    /// the bottom bar appeared; refusing the selection here means nothing is
    /// ever shown to take back.
    func textViewDidChangeSelection(_ textView: UITextView) {
        guard textView.selectedRange.length > 0 else { return }
        guard !selectionInProgress else { return }
        // Deferred by one turn on purpose. Clearing synchronously re-enters
        // selection handling in the middle of UIKit's double-tap recognition
        // and the double tap never reaches the bottom-bar handler.
        let dropped = textView.selectedRange
        DispatchQueue.main.async { [weak textView] in
            guard let textView, textView.selectedRange == dropped else { return }
            textView.selectedRange = NSRange(location: 0, length: 0)
        }
    }

    @objc private func handleLongPressWatch(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            // Remember that this touch became a selection. Toggling the tap
            // recognisers here only reset them to `.possible` and swallowed the
            // gesture that was already in flight, so the next tap after a
            // selection sometimes did nothing at all.
            selectionInProgress = true
        case .ended, .cancelled, .failed:
            // The text view keeps its selection after the finger lifts, so the
            // very next tap is the one that should dismiss it — decided in
            // `handleContentTap`, not by re-enabling recognisers mid-touch.
            selectionInProgress = false
        default:
            break
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        // The paging drag decides for itself and only claims the touch once
        // the finger has committed to a horizontal line. While it is still
        // `.possible` it holds nothing back, so the text view's own pan and
        // selection gestures are free to run; once it has claimed the touch,
        // `cancelsTouchesInView` ends them. Nothing needs to run in parallel.
        false
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === horizontalPagingPan {
            // Paging is paged-layout-only, and never while text is selected:
            // a live selection owns the gesture until the reader dismisses it.
            return pagedLayout == .paged && textView.selectedRange.length == 0
        }
        // Everything else that starts on the text view: only a deliberate long
        // press may select. TextKit answers a tap, a double tap and a swipe
        // with a word selection, which swallowed the double tap that is
        // supposed to open the bottom chrome.
        // Our own tap handlers ride on the container, not the text view; a
        // delegate that refused them would kill the very gestures this rule
        // exists to protect.
        if gestureRecognizer === ownTap || gestureRecognizer === ownDoubleTap { return true }
        guard gestureRecognizer.view === textView else { return true }
        if gestureRecognizer is UILongPressGestureRecognizer { return true }
        if gestureRecognizer is UIPanGestureRecognizer {
            // Drag-to-extend keeps working, but only on an existing selection.
            return textView.selectedRange.length > 0
        }
        return false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    func applyConfig(_ config: TXTViewConfig) {
        textView.backgroundColor = config.backgroundColor
        textView.textColor = config.textColor
        backgroundColor = config.backgroundColor
        // Bug #324 / GH #1546: tint the selection (caret, grab handles,
        // selection-highlight) with the reader theme accent instead of the
        // system default blue. `applyConfig` runs on every theme change, so the
        // refresh path is covered. Only assign when changed (mirrors the other
        // color props' implicit no-op-on-equal behaviour).
        if textView.tintColor != config.accentColor {
            textView.tintColor = config.accentColor
        }
    }

    // MARK: - Content Tap

    /// Bug #215 / GH #837: route a content tap through `ReaderTapZoneRouter`.
    /// `.paged` layout: left zone → `.readerPreviousPage`, right zone →
    /// `.readerNextPage`, center zone → `.readerContentTapped`. `.scroll` or
    /// nil layout: every tap → `.readerContentTapped`. Mirrors
    /// `TXTTextViewBridgeCoordinator.handleContentTap` (PR #1098 / Bug #239).
    /// `@objc` so a `UITapGestureRecognizer` selector can target it; visible
    /// to tests for unit-driven coverage (UIKit's gesture system does not
    /// fire recognizers in an XCTest harness).
    @objc func handleContentDoubleTap(_ gesture: UITapGestureRecognizer) {
        // Double tap shows settings; it must not leave a word selected.
        if let textView = gesture.view as? UITextView {
            textView.selectedRange = NSRange(location: 0, length: 0)
        }
        if #available(iOS 16.0, *) {
            UIMenuController.shared.hideMenu()
        }
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    }

    @objc func handleContentTap(_ gesture: UITapGestureRecognizer) {
        // While text is selected, a tap is how the reader dismisses it. Routing
        // it would turn the page and leave the selection behind — the tap felt
        // like it did nothing because the selection swallowed the first one and
        // the page moved under a highlighted word.
        if textView.selectedRange.length > 0 || selectionInProgress {
            textView.selectedRange = NSRange(location: 0, length: 0)
            if #available(iOS 16.0, *) {
                UIMenuController.shared.hideMenu()
            }
            return
        }
        let location = gesture.location(in: self)
        ReaderTapZoneRouter.dispatch(
            x: location.x,
            totalWidth: bounds.width,
            layout: pagedLayout
        )
    }


    /// Performs page turn animation: snapshots current content, applies new content,
    /// then animates the transition.
    /// Adds the caller's chrome insets on top of the design's text inset so
    /// pagination and rendering agree on the usable interior.
    func applyContentInsets(_ insets: EdgeInsets) {
        // Vertical values arrive as TOTAL distances from the screen edge, the
        // same numbers the curl surface and the paginator use. Adding the 16pt
        // reading inset on top of them here made sliding pages fit one line
        // less than they were cut for.
        let base = Self.textInset
        let next = UIEdgeInsets(
            top: insets.top,
            left: base + insets.leading,
            bottom: insets.bottom,
            right: base + insets.trailing
        )
        // Changing the inset moves the text origin. Re-park the content offset
        // in the same step, otherwise the first line shifts on every layout
        // pass that only re-applies insets (chrome toggle, rotation, resize).
        guard textView.textContainerInset != next else { return }
        textView.textContainerInset = next
        textView.contentOffset = CGPoint(x: 0, y: -next.top)
    }

    func animatePageChange(
        animation: PageTurnAnimation,
        direction: PageTurnAnimator.Direction,
        prepareContent: @escaping (UIView) -> Void,
        applyContent: @escaping () -> Void
    ) {
        // Native text is the one host whose "new page" costs real main-thread
        // time: TextKit re-lays out the whole page when `attributedText` is
        // assigned. Doing that before the animation started is what made a
        // turn feel stuck, so the animator draws the incoming page into a
        // throwaway layer, animates between two stills, and only commits the
        // real text once the stills have landed.
        PageTurnAnimator.performTwoSheet(
            container: self,
            animation: animation,
            direction: direction,
            prepare: prepareContent,
            commit: applyContent
        )
    }
}
#endif
