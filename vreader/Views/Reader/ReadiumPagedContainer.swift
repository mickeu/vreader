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
        host.setContent(navigator.view)
        host.onPageChanged = { [weak self] index in
            guard let self else { return }
            self.currentIndex = index
            onPageChanged(index)
        }
        silenceNavigatorPaging()
        loadPositions()
    }

    private func loadPositions() {
        guard !didLoadPositions else { return }
        Task { @MainActor in
            let positions = await self.coordinator?.loadPositions() ?? []
            didLoadPositions = true
            guard let coordinator = self.coordinator else { return }
            let source = ReadiumPagedPageSource(coordinator: coordinator, positions: positions)
            self.source = source
            host.apply(source: source, textInsets: .zero, page: currentIndex)
            alignToCurrentLocation()
            DiagLog.write("readium pages: positions=\(positions.count)")
        }
    }


    /// Readium's paged surface slides the next spread in. 「仿真」 replaces that
    /// with the host's curl, so the slide has to go — only the paging carrier,
    /// never a chapter's own scroll view (text selection lives there).
    private func silenceNavigatorPaging() {
        var stack: [UIView] = [navigator.view]
        while let view = stack.popLast() {
            if let scroll = view as? UIScrollView,
               !NSStringFromClass(type(of: scroll)).contains("WK"),
               scroll.isPagingEnabled {
                scroll.isScrollEnabled = false
                DiagLog.write("readium pages: silenced \(NSStringFromClass(type(of: scroll)))")
                return
            }
            stack.append(contentsOf: view.subviews)
        }
        DiagLog.write("readium pages: no paging scroll found")
    }
}

#endif
