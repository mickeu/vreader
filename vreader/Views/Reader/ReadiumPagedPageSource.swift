// Purpose: the Readium EPUB navigator as a page source for the shared paged
// host, so 「仿真」 works on EPUB the way it works on TXT.
//
// Readium's own paged surface is a horizontally paging `UIScrollView` that
// slides the next spread in. Silencing that pan (the old `ReadiumCurlPager`)
// only stopped the slide: the turn still went through the notification path,
// which curls one snapshot of the whole navigator and lands on the same
// controller — on device that reads as "no curl at all", the page lifting as
// one sheet while the navigator slides underneath.
//
// Paging here means: every Readium position is a page, `PagedHostViewController`
// performs the turn, and each page is the live navigator moved to that
// position with a snapshot curtain over it.
//
// @coordinates-with: PagedSurface.swift, PagedHostViewController.swift,
//   ReadiumReaderCoordinator+Pages.swift

#if canImport(UIKit)
import UIKit
import ReadiumShared
import ReadiumNavigator

/// One Readium position, drawn by the live navigator.
///
/// The navigator is ONE view shared by every page — one WebContent process per
/// chapter, and duplicating it per page would multiply them. So a page does not
/// own content: the host asks the coordinator to put the navigator on this
/// position and photograph it, and the photograph is what the turn curls.
@MainActor
final class ReadiumPagedPageView: UIView, RenderedPageView {

    let locator: ReadiumShared.Locator
    /// Installed by the source: put the shared navigator on `locator` and
    /// photograph it. Synchronous on purpose — see `RenderedPageView`.
    var snapshotter: ((ReadiumShared.Locator) -> UIView?)?

    init(locator: ReadiumShared.Locator) {
        self.locator = locator
        super.init(frame: .zero)
        isOpaque = true
    }

    func renderedSnapshot() -> UIView? {
        let picture = snapshotter?(locator)
        // The page keeps the picture: the host curls the page view, and the
        // shared navigator lives one level down (under the page controller),
        // so a picture taken of the host's subtree would never contain it.
        if let picture {
            still?.removeFromSuperview()
            DiagLog.write("readium snap page bounds=\(Int(bounds.width))x\(Int(bounds.height))")
            // The navigator is the whole screen (852) while a page is only the
            // reading band below the chrome (799). Setting the 852 picture's
            // frame to 799 SCALES it — the page visibly shrank on every turn.
            // Keep its own size and line it up with the page's bottom edge;
            // the surplus top is clipped.
            let shot = picture.bounds.size
            picture.frame = CGRect(
                x: 0, y: bounds.height - shot.height, width: shot.width, height: shot.height
            )
            picture.autoresizingMask = []
            picture.isUserInteractionEnabled = false
            clipsToBounds = true
            addSubview(picture)
            still = picture
        }
        return picture
    }

    private weak var still: UIView?

    /// A snapshot taken before the page was mounted gets a zero frame: follow
    /// the page's size on every layout pass so the picture fills it once
    /// UIPageViewController gives the page its bounds.
    override func layoutSubviews() {
        super.layoutSubviews()
        // Only give a not-yet-sized picture its first frame. Re-framing on
        // every layout squashed it while UIKit scaled the page during a curl
        // (the page visibly shrank mid-turn).
        guard let still, still.frame.isEmpty else { return }
        still.frame = bounds
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    /// The host sizes the sheet; Readium lays itself out against its own
    /// insets, so there is nothing to inset here.
    func applyPageInsets(_ insets: UIEdgeInsets) {}
}

/// Supplies the navigator's positions to `PagedHostViewController`.
@MainActor
final class ReadiumPagedPageSource: PagedPageSource {

    private weak var coordinator: ReadiumReaderCoordinator?
    /// Flat order over `positionsByReadingOrder` — the same flattening
    /// `PositionsService.positions()` does for a "next page" request.
    private let positions: [ReadiumShared.Locator]

    var pageCount: Int { max(positions.count, 1) }

    init(coordinator: ReadiumReaderCoordinator, positions: [ReadiumShared.Locator]) {
        self.coordinator = coordinator
        self.positions = positions
    }

    var pageBackground: UIColor {
        coordinator?.pageBackgroundColor ?? .systemBackground
    }

    func pageView(at index: Int) -> PagedPageView? {
        guard positions.indices.contains(index) else { return nil }
        let page = ReadiumPagedPageView(locator: positions[index])
        page.snapshotter = { [weak self] locator in
            self?.coordinator?.jumpAndSnapshot(locator)
        }
        return page
    }

    /// The index of the position this locator belongs to, so a host jump
    /// (restore, TOC) lands on the right page.
    func index(of locator: ReadiumShared.Locator) -> Int? {
        positions.firstIndex { $0.locations.progression == locator.locations.progression && $0.href == locator.href }
    }

    /// Readium positions ARE the locator. Fabricating a character offset from
    /// a position index would be a lie the selection card would then use.
    func characterOffset(at index: Int) -> Int? { nil }

}

#endif
