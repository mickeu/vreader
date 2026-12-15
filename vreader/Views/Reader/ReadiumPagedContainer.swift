// Purpose: put the Readium navigator inside the shared paged host, so 「仿真」
// curls an EPUB page the same way it curls a text page.
//
// The navigator stays the ONE renderer for the book — this is a container, not
// a second engine. It is mounted as the host's visible content, and each turn
// moves it to the next position before the host takes its picture. That is why
// the navigator's own paging scroll is switched off: two things driving the
// page would fight, and the slide is exactly what 「仿真」 is meant to replace.
//
// @coordinates-with: ReadiumPagedPageSource.swift, PagedHostViewController.swift,
//   ReadiumNavigatorRepresentable.swift, ReadiumReaderCoordinator+Pages.swift

#if canImport(UIKit)
import SwiftUI
import UIKit
import ReadiumShared
import ReadiumNavigator

/// Owns the paged host around a live `EPUBNavigatorViewController`.
@MainActor
final class ReadiumPagedContainer {

    let host: PagedHostViewController
    let navigator: EPUBNavigatorViewController
    private(set) var source: ReadiumPagedPageSource?
    /// The position the reader is on, kept across source rebuilds.
    private(set) var currentIndex = 0
    private var didLoadPositions = false

    init(navigator: EPUBNavigatorViewController) {
        self.navigator = navigator
        host = PagedHostViewController(isCurl: true)
    }

    /// The coordinator that drives the navigator (positions, `go(to:)`).
    /// Assigned by the representable before `attach` so the position load has
    /// somewhere to go.
    private weak var coordinator: ReadiumReaderCoordinator?

    func attach(
        coordinator: ReadiumReaderCoordinator,
        onPageChanged: @escaping (Int) -> Void
    ) {
        self.coordinator = coordinator
        attach(onPageChanged: onPageChanged)
    }

    /// The host's page for a navigator location, so opening mid-book lands on
    /// the right page rather than page one. Called once positions are known.
    func alignToCurrentLocation() {
        guard let source, let navigator = coordinator?.boundNavigator,
              let locator = navigator.currentLocation,
              let index = source.index(of: locator)
        else { return }
        currentIndex = index
        host.apply(source: source, textInsets: .zero, page: index)
    }

    /// Mounts the navigator as the only content of the host's sheet and starts
    /// reading the position list.
    func attach(onPageChanged: @escaping (Int) -> Void) {
        navigator.view.frame = host.view.bounds
        navigator.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // The navigator's view is about to be re-parented under the host:
        // move its view controller with it. Left on the surface while its
        // view sits inside the host, UIKit's appearance-callback hierarchy
        // check raises and aborts the app (the slide→curl crash).
        if navigator.parent !== host {
            // Take the navigator's view out of its current superview (the
            // surface's) BEFORE adopting it: UIKit refuses to add a child whose
            // view still sits in another controller's hierarchy — that is the
            // live 平移→仿真 abort.
            navigator.willMove(toParent: nil)
            navigator.view.removeFromSuperview()
            navigator.removeFromParent()
            host.addChild(navigator)
            host.setContent(navigator.view)
            navigator.didMove(toParent: host)
        } else {
            host.setContent(navigator.view)
        }
        host.onPageChanged = { [weak self] index in
            guard let self else { return }
            self.currentIndex = index
            onPageChanged(index)
        }
        silenceNavigatorPaging()
        loadPositions()
    }

    /// Reads the position list, retrying while it is still empty.
    ///
    /// Readium computes positions lazily: on a cold open the first ask usually
    /// comes back empty, and a source built from that empty list has no page to
    /// show — the reader would sit on a blank sheet forever. An empty answer
    /// therefore does NOT count as loaded, and a short retry chain covers the
    /// window before the first spread settles.
    private func loadPositions(attempt: Int = 0) {
        guard !didLoadPositions else { return }
        let generation = positionsGeneration
        Task { @MainActor in
            let positions = await self.coordinator?.loadPositions() ?? []
            guard generation == self.positionsGeneration else { return }
            guard let coordinator = self.coordinator else { return }
            if positions.isEmpty, attempt < 20 {
                // 0.15s apart, ~1.5s total — long enough for a first settle,
                // short enough that a publication without positions does not
                // spin.
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard generation == self.positionsGeneration else { return }
                self.loadPositions(attempt: attempt + 1)
                return
            }
            guard !positions.isEmpty else {
                DiagLog.write("readium pages: no positions after retries")
                return
            }
            didLoadPositions = true
            // The first `attach` usually runs before Readium has built its paging
            // UIScrollView ("no paging scroll found"), and that scroll then eats
            // every horizontal drag the curl should receive. Silence it again
            // now that the navigator is laid out — idempotent when already off.
            silenceNavigatorPaging()
            let source = ReadiumPagedPageSource(coordinator: coordinator, positions: positions)
            self.source = source
            // Land on the page the navigator is already showing: applying page 0
            // first photographs the first page before the correction jumps back.
            if let locator = navigator.currentLocation, let index = source.index(of: locator) {
                currentIndex = index
            }
            host.apply(source: source, textInsets: .zero, page: currentIndex)
            alignToCurrentLocation()
            DiagLog.write("readium pages: positions=\(positions.count)")
        }
    }

    /// Re-reads the position list after a preference change.
    ///
    /// Font size, line height and margins change how Readium paginates, so the
    /// positions the page source holds no longer match what the navigator
    /// shows. Debounced: a slider drag submits preferences many times a second
    /// and each rebuild costs a full position pass.
    private var refreshTask: Task<Void, Never>?
    /// Bumped on every load / refresh / teardown. An in-flight pass whose
    /// generation no longer matches must not write state: a reflow refresh
    /// started while the previous chain was still sleeping would otherwise let
    /// the older result overwrite the newer position list.
    private var positionsGeneration = 0

    func refreshPositionsAfterReflow() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard let self, !Task.isCancelled else { return }
            // Invalidate whatever is in flight even if the first load has not
            // finished yet: its positions were computed for the OLD layout, and
            // letting it land would keep a stale list forever.
            self.positionsGeneration &+= 1
            self.didLoadPositions = false
            self.source = nil
            self.loadPositions()
        }
    }

    /// Drops everything this container attached, so a torn-down reader does not
    /// leave the navigator mounted inside a dead host.
    func tearDown() {
        refreshTask?.cancel()
        refreshTask = nil
        positionsGeneration &+= 1
        didLoadPositions = true
        host.onPageChanged = nil
        host.tearDown()
        navigator.view.removeFromSuperview()
        // The host adopted the navigator for the curl; hand it back so the
        // surface can adopt it again as its own child.
        if navigator.parent === host {
            navigator.willMove(toParent: nil)
            navigator.removeFromParent()
        }
        restoreNavigatorPaging()
        source = nil
        coordinator = nil
    }


    /// Readium's paged surface slides the next spread in. 「仿真」 replaces that
    /// with the host's curl, so the slide has to go — only the paging carrier,
    /// never a chapter's own scroll view (text selection lives there).
    /// Gives Readium's own paging scroll its drag back, so a live switch from
    /// 「仿真」 out to 「平移」 still slides on the navigator's surface.
    /// The paging scroll we turned off, so `restoreNavigatorPaging` turns the
    /// SAME object back on instead of hunting by `isPagingEnabled` (Readium may
    /// flip that flag itself while reflowing, and then nothing matches).
    private weak var silencedPaging: UIScrollView?
    /// The value the paging scroll had before we turned it off — restored
    /// verbatim: Readium may itself have disabled paging, and forcing `true`
    /// would override that.
    private var silencedPagingWasEnabled = true

    private func restoreNavigatorPaging() {
        // Only the object we actually silenced is restored, with the value it
        // had before: a tree scan here would switch on a scroll Readium itself
        // disabled, and an empty weak ref means we never turned one off.
        guard let silenced = silencedPaging else { return }
        silenced.isScrollEnabled = silencedPagingWasEnabled
        silencedPaging = nil
    }

    private func silenceNavigatorPaging() {
        var stack: [UIView] = [navigator.view]
        while let view = stack.popLast() {
            if let scroll = view as? UIScrollView,
               !NSStringFromClass(type(of: scroll)).contains("WK"),
               scroll.isPagingEnabled {
                silencedPagingWasEnabled = scroll.isScrollEnabled
                scroll.isScrollEnabled = false
                silencedPaging = scroll
                DiagLog.write("readium pages: silenced \(NSStringFromClass(type(of: scroll)))")
                return
            }
            stack.append(contentsOf: view.subviews)
        }
        DiagLog.write("readium pages: no paging scroll found")
    }
}

/// The controller the representable actually returns: it owns the live
/// navigator and can swap the paged host in and out while the reader is open.
/// `UIPageViewController` needs a curl host built up front, so without this
/// the choice of 「平移」/「仿真」 was only picked up at the next open.
@MainActor
final class ReadiumNavigatorSurface: UIViewController {

    let navigator: EPUBNavigatorViewController
    private(set) var container: ReadiumPagedContainer?

    init(navigator: EPUBNavigatorViewController) {
        self.navigator = navigator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        guard navigator.parent == nil else { return }
        addChild(navigator)
        navigator.view.frame = view.bounds
        navigator.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(navigator.view)
        navigator.didMove(toParent: self)
    }

    /// Attaches / detaches the curl host against the same navigator, so a
    /// live switch between 「平移」 and 「仿真」 takes effect without reopening.
    func setCurl(_ on: Bool, coordinator: ReadiumReaderCoordinator) {
        guard on != (container != nil) else { return }
        if on {
            let container = ReadiumPagedContainer(navigator: navigator)
            self.container = container
            coordinator.pagedContainer = container
            addChild(container.host)
            container.host.view.frame = view.bounds
            container.host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(container.host.view)
            container.host.didMove(toParent: self)
            // `attach` moves the navigator view inside the host and reads the
            // position list; its first ask is usually empty, so the retry
            // chain there covers the window before the first spread settles.
            container.attach(coordinator: coordinator) { page in
                DiagLog.write("readium page turned: \(page)")
            }
        } else {
            guard let container else { return }
            // `tearDown` removes the navigator view from the host; then the
            // surface puts the live navigator back as the only child.
            container.tearDown()
            container.host.willMove(toParent: nil)
            container.host.view.removeFromSuperview()
            container.host.removeFromParent()
            self.container = nil
            coordinator.pagedContainer = nil
            // `tearDown` detached the navigator from the host; adopt it back.
            if navigator.parent == nil {
                addChild(navigator)
                navigator.view.frame = view.bounds
                navigator.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                view.addSubview(navigator.view)
                navigator.didMove(toParent: self)
            }
        }
    }
}

#endif
