// Purpose: drive the Readium navigator one POSITION at a time for the shared
// paged host — the EPUB half of native paging.
//
// The whole file exists because of one timing fact: UIKit starts the curl on
// the runloop turn it asks for a page, so the turn cannot wait for an async
// render. Readium's `go(to:)` is `async`; its page move is not. So the jump is
// started, the runloop is pumped ONLY as long as the main queue still has the
// work Readium just enqueued (never blocking on something that needs the run
// loop we are pumping), and the spread is photographed as soon as it is there.
//
// @coordinates-with: ReadiumPagedPageSource.swift, ReadiumReaderCoordinator.swift,
//   ReadiumEPUBHost+Body.swift

#if canImport(UIKit)
import UIKit
import QuartzCore
// `Publication` is not `Sendable`, so an `await` on its own async method is
// flagged as sending it across actors under Swift 6. Readium's API is not
// annotated for strict concurrency; the call itself is main-actor bound.
@preconcurrency import ReadiumShared
@preconcurrency import ReadiumNavigator

extension ReadiumReaderCoordinator {

    /// The publication's positions, flattened to the flat page order the host
    /// uses. Readium computes them lazily, so this is empty until the first
    /// settle; a source built from an empty list reports one page, which is
    /// correct for a publication still being laid out.
    func loadPositions() async -> [ReadiumShared.Locator] {
        guard let navigator = boundNavigator else { return [] }
        let result = await navigator.publication.positionsByReadingOrder()
        let flat: [ReadiumShared.Locator]
        switch result {
        case .success(let groups):
            flat = groups.flatMap { $0 }
        case .failure(_):
            flat = []
        }
        cachedPositions = flat
        return flat
    }

    /// Puts the navigator on `locator` and returns a picture of what it shows.
    ///
    /// Must be synchronous: UIKit starts the curl on the runloop turn it asks
    /// for a page, so an `await` here photographs the previous spread. Readium
    /// has no synchronous jump, but its paged surface is a plain
    /// `UIScrollView` with one page per position — moving that offset IS the
    /// jump, and it is instant.
    ///
    /// Returns `nil` when the surface is not laid out yet; the caller then
    /// keeps the live view rather than curling a picture of the wrong spread.
    func jumpAndSnapshot(_ locator: ReadiumShared.Locator) -> UIView? {
        guard let navigator = boundNavigator,
              let surface = pagedSurface(in: navigator.view),
              surface.bounds.width > 1
        else { return nil }

        let index = positionIndex(of: locator)
        let width = surface.bounds.width
        // Readium lays pages out along `contentSize`, left to right; the
        // offset for page N is N × the page width.
        surface.setContentOffset(CGPoint(x: CGFloat(index) * width, y: 0), animated: false)
        surface.layoutIfNeeded()
        // The page views are subviews of the surface; painting them is what
        // makes the snapshot show THIS position instead of the old one.
        surface.setNeedsLayout()
        surface.layoutIfNeeded()
        CATransaction.flush()

        guard let snapshot = navigator.view.snapshotView(afterScreenUpdates: true) else {
            return nil
        }
        snapshot.frame = navigator.view.bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        snapshot.isUserInteractionEnabled = false
        DiagLog.write("readium page: jumped to \(index) offset=\(Int(surface.contentOffset.x))")
        return snapshot
    }

    /// Readium's paged surface: the `UIScrollView` that pages the spreads.
    /// Matched by "paging-enabled, not WebKit" — the chapter's own scroll views
    /// belong to the content and never page.
    private func pagedSurface(in root: UIView) -> UIScrollView? {
        var stack: [UIView] = [root]
        while let view = stack.popLast() {
            if let scroll = view as? UIScrollView,
               scroll.isPagingEnabled,
               !NSStringFromClass(type(of: scroll)).contains("WK") {
                return scroll
            }
            stack.append(contentsOf: view.subviews)
        }
        return nil
    }

    /// Flat position index for a locator, matching `ReadiumPagedPageSource`.
    private func positionIndex(of locator: ReadiumShared.Locator) -> Int {
        guard let index = cachedPositions.firstIndex(where: {
            $0.href == locator.href && $0.locations.progression == locator.locations.progression
        }) else { return 0 }
        return index
    }
}

#endif
