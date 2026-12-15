// Purpose: Feature #42 Phase 1 WI-9a — navigation wiring for the Readium EPUB
// host: page-turn (`.readerNextPage` / `.readerPreviousPage`) + jump
// (`.readerNavigateToLocator`) intents drive the live
// `EPUBNavigatorViewController`. Extracted from `ReadiumEPUBHost.swift` to keep
// that file under the ~300-line budget; this file owns the host→coordinator
// indirection (`ReadiumNavCommander`) + the coordinator's nav methods.
//
// Host → coordinator indirection (the mirror of WI-6/WI-8 wiring):
// - WI-6 threads callbacks coordinator → host (`onLocationChange`,
//   `onNavigatorInitFailure`); WI-8 has the host own the `highlightAdapter` via
//   `@State` and the representable bind it to the navigator. Nav needs the
//   REVERSE of the WI-6 direction — host → coordinator — and follows the WI-8
//   ownership shape exactly: the host owns a `ReadiumNavCommander` via `@State`
//   and passes it into the representable; the coordinator registers its
//   navigator-backed handlers into the commander on `attach` and clears them on
//   `detach`. The host's `.onReceive` nav handlers call the commander, which
//   forwards to whatever live navigator is currently bound (or no-ops before
//   `attach` / after `detach`). This keeps the coordinator off the View struct
//   (it survives body recomputation) without the host holding the navigator
//   directly — the same decoupling WI-6/WI-8 use.
//
// Nav dispatch is `async` (Readium's `go*` are `async @MainActor`); the
// commander wraps each call in a `Task` so the synchronous `.onReceive` handler
// stays non-blocking. The async navigator call itself is device-verified (the
// concrete `EPUBNavigatorViewController` has no protocol seam to fake); the
// commander's bind/clear lifecycle + the pure locator mapping are unit-tested.
//
// @coordinates-with ReadiumEPUBHost.swift,
//   ReadiumEPUBReaderViewModel+Navigation.swift, ReaderNotifications.swift

#if canImport(UIKit)
import Foundation
import ReadiumShared
import ReadiumNavigator
import UIKit

/// Host-owned sink for reader navigation intents. The host holds it via `@State`
/// and posts page-turn / jump intents into it; the coordinator binds its
/// navigator-backed handlers on `attach` and clears them on `detach`. No-ops
/// when nothing is bound (before the navigator mounts / after teardown), so a
/// late notification can never reach a torn-down navigator.
@MainActor
final class ReadiumNavCommander {
    /// Set by the coordinator on `attach`; each forwards to the live navigator.
    /// `@MainActor @Sendable` so they survive the navigator-delegate boundary
    /// under `SWIFT_STRICT_CONCURRENCY = complete`.
    private var onNextPage: (@MainActor @Sendable () -> Void)?
    private var onPreviousPage: (@MainActor @Sendable () -> Void)?
    private var onNavigate: (@MainActor @Sendable (ReadiumShared.Locator) -> Void)?
    /// WI-8 (new-highlight): dismisses the navigator's live text selection after
    /// a highlight is created, so the native Readium edit menu clears with the
    /// popover. Bound by the coordinator on `attach`; no-op after `detach`.
    private var onClearSelection: (@MainActor @Sendable () -> Void)?
    /// The live navigator view, so a page turn can animate the reading area
    /// the same way every other format does. Weak: the coordinator owns the
    /// controller.
    @MainActor weak var navigatorView: UIView?

    init() {}

    /// Coordinator → commander binding. Called from `ReadiumReaderCoordinator.attach`.
    func bind(
        next: @escaping @MainActor @Sendable () -> Void,
        previous: @escaping @MainActor @Sendable () -> Void,
        navigate: @escaping @MainActor @Sendable (ReadiumShared.Locator) -> Void,
        clearSelection: @escaping @MainActor @Sendable () -> Void
    ) {
        onNextPage = next
        onPreviousPage = previous
        onNavigate = navigate
        onClearSelection = clearSelection
    }

    /// Drops all handlers so a late intent no-ops after teardown. Called from
    /// `ReadiumReaderCoordinator.detach`.
    func clear() {
        onNextPage = nil
        onPreviousPage = nil
        onNavigate = nil
        onClearSelection = nil
    }

    func nextPage() { onNextPage?() }
    func previousPage() { onPreviousPage?() }
    func navigate(to locator: ReadiumShared.Locator) { onNavigate?(locator) }
    func clearSelection() { onClearSelection?() }
}

// MARK: - Coordinator nav methods

extension ReadiumReaderCoordinator {

    /// Turns to the next page (paginated) or scrolls forward (scroll mode) via
    /// the navigator's `goForward`. No-op + log when no navigator is attached.
    ///
    /// Gate-4 Medium: `boundNavigator` is re-read INSIDE the `Task`, not captured
    /// before the async hop — so if `detach()` (from `dismantleUIViewController`)
    /// nils it between the intent firing and the task executing, the task
    /// no-ops instead of driving a torn-down navigator. `boundNavigator` is weak,
    /// so a deallocated navigator also reads nil.
    func goToNextPage() {
        Task { [weak self] in
            guard let self, !self.turnInFlight, let navigator = self.boundNavigator else { return }
            self.turnInFlight = true
            defer { self.turnInFlight = false }
            // Readium's own transition is a slide. Animating one while the
            // reader chose "curl" would move the page twice — natively, then
            // again in the host's overlay.
            let animated = self.pageTurnAnimation == .slide
            let moved = await navigator.goForward(options: NavigatorGoOptions(animated: animated))
            await self.finishTurnIfNeeded(moved, forward: true)
        }
    }

    /// Turns to the previous page / scrolls backward via `goBackward`.
    func goToPreviousPage() {
        Task { [weak self] in
            guard let self, !self.turnInFlight, let navigator = self.boundNavigator else { return }
            self.turnInFlight = true
            defer { self.turnInFlight = false }
            let animated = self.pageTurnAnimation == .slide
            let moved = await navigator.goBackward(options: NavigatorGoOptions(animated: animated))
            await self.finishTurnIfNeeded(moved, forward: false)
        }
    }

    /// One turn at a time.
    ///
    /// Two quick taps at a chapter's last page both see `goForward == false`
    /// and both then jump to the neighbour's start — the reader ends up two
    /// chapters on. The flag is held for the whole turn, cross-chapter jump
    /// included, so the second tap is simply dropped.
    private var turnInFlight = false

    /// Carries a turn over a spine boundary.
    ///
    /// Readium's `goForward` stops at the end of the resource it is showing and
    /// reports that it did not move; nothing in the reader turned that into
    /// "the next chapter", so the last page of every chapter was a wall — the
    /// reader said "翻不下去了" and stayed there. A turn that did not move is
    /// therefore continued at the reading-order neighbour's own start (forward)
    /// or end (backward), which is exactly where the next/previous page of the
    /// book is.
    ///
    /// Paged layout only. In scroll layout the same `false` means "the resource
    /// has been scrolled to its edge", which `handleContinuousScrollBoundary`
    /// already answers with its own drag-direction and in-flight guards; taking
    /// that signal here too would jump a chapter on every scroll to the bottom.
    private func finishTurnIfNeeded(_ moved: Bool, forward: Bool) async {
        guard !moved, currentLayout == .paged else { return }
        guard let navigator = boundNavigator else { return }
        guard let target = chapterTurnTarget(forward: forward) else {
            // The book's first/last page: nothing to turn to, and that silence
            // is correct.
            return
        }
        _ = await navigator.go(to: target, options: NavigatorGoOptions(animated: false))
    }

    /// Resolves a reading-order href the same way the rest of the reader does
    /// (publication-relative), so it addresses the resource `go(to:)` expects.
    private func publicationURL(for href: String) -> AnyURL? {
        RelativeURL(path: href)?.anyURL
    }

    /// The locator one chapter over from the current position, or nil at the
    /// end of the book.
    private func chapterTurnTarget(forward: Bool) -> ReadiumShared.Locator? {
        guard let navigator = boundNavigator else { return nil }
        let order = navigator.publication.readingOrder
        guard order.count > 1 else { return nil }
        guard let current = navigator.currentLocation else { return nil }
        // `Link.href` is the publication-relative path, `Locator.href` the
        // resolved absolute one, so they are compared as URLs rather than as
        // strings (and relativized the way the locator was resolved).
        let currentPath = current.href.url.path
        guard let index = order.firstIndex(where: {
            guard let resolved = publicationURL(for: $0.href) else { return false }
            let resolvedPath = resolved.url.path
            guard !resolvedPath.isEmpty, !currentPath.isEmpty else {
                // An empty path on either side would match every entry, and the
                // wrong chapter is worse than no turn at all.
                return false
            }
            // Publication-relative hrefs on both sides, so equality is the
            // whole test. Suffix matching would let `Appendix/ch1.xhtml` stand
            // in for `Text/ch1.xhtml` and jump to the wrong chapter.
            return resolvedPath == currentPath
        }) else {
            return nil
        }
        let targetIndex = forward ? index + 1 : index - 1
        guard targetIndex >= 0, targetIndex < order.count else { return nil }
        let link = order[targetIndex]
        guard let mediaType = link.mediaType else { return nil }
        guard let href = RelativeURL(path: link.href) else { return nil }
        // A backward turn has to land on the END of the previous chapter,
        // otherwise the reader arrives at the top of it and has to page all the
        // way down again. `progression` is Readium's own position field, so 0
        // and 1 are the two ends of the resource.
        return ReadiumShared.Locator(
            href: href,
            mediaType: mediaType,
            title: link.title,
            locations: ReadiumShared.Locator.Locations(progression: forward ? 0 : 1)
        )
    }

    /// Jumps to a Readium locator (TOC / bookmark / search result) via `go(to:)`.
    func navigate(to readiumLocator: ReadiumShared.Locator) {
        Task { [weak self] in
            guard let navigator = self?.boundNavigator else { return }
            _ = await navigator.go(to: readiumLocator, options: NavigatorGoOptions(animated: true))
        }
    }

    /// WI-8 (new-highlight): clears the navigator's live text selection (a
    /// `SelectableNavigator` API) so the native Readium edit menu dismisses after
    /// a highlight is created. Synchronous (no async hop); no-op when no navigator
    /// is bound (weak — a deallocated navigator also reads nil).
    func clearActiveSelection() {
        boundNavigator?.clearSelection()
    }
}
#endif
