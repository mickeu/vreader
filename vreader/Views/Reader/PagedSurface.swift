// Purpose: the one paged surface every format shares. A page is whatever the
// format can draw; the turn — the system curl, the side tap, the drag that
// follows the finger — is the same code for all of them.
//
// Before this, four formats each grew their own turn: TXT/MD had the system
// page controller with a Core Text page, EPUB slid a screenshot, AZW3 slid a
// web view, PDF slid under its own pan. Every fix to "the page jumps" or "the
// curl does not follow" had to be made four times, and three of the four were
// always a version behind.
//
// The split is deliberate:
//   * `PagedPageSource` answers "how many pages" and "give me page N".
//   * `PagedPageView` draws ONE page and nothing else — no gestures.
//   * `PagedHostViewController` owns the system page controller, the two
//     gestures, and the page-index bookkeeping.
//
// A format that wants paging implements the source and supplies a page view;
// it never touches the turn.
//
// @coordinates-with: CurlPagedTextView.swift, CoreTextPageView.swift,
//   NativeTextPageNavigator.swift, NativeEPUBPageSource.swift

#if canImport(UIKit)
import UIKit

/// A view that renders exactly one page and owns no gestures of its own.
///
/// Gestures belong to the host: a page that installed its own would have to
/// re-learn the double-tap/selection coexistence rules on every format, and
/// the two that did drifted.
@MainActor
protocol PagedPageView: UIView {
    /// Called when the page becomes the visible one, and whenever the host
    /// re-applies its insets or size.
    func applyPageInsets(_ insets: UIEdgeInsets)
}

/// A page whose content is drawn by something the page does not own — Readium
/// keeps one navigator for the whole book, not one per page.
///
/// The host photographs a page the instant UIKit asks for it, and UIKit starts
/// the curl on that same runloop turn. So a renderer that has not been put on
/// this page yet cannot be caught up by waiting: the wait would land after the
/// first curl frames. `renderNow()` is therefore synchronous — it jumps the
/// renderer, forces one layout pass and returns with the right spread on
/// screen, ready to be photographed.
@MainActor
protocol RenderedPageView: PagedPageView {
    /// Puts the shared renderer on this page SYNCHRONOUSLY and returns a view
    /// that shows this page's content, ready to be photographed. `nil` when the
    /// renderer cannot be moved (nothing to photograph yet).
    func renderedSnapshot() -> UIView?
}

/// Supplies pages to `PagedHostViewController`.
@MainActor
protocol PagedPageSource: AnyObject {
    /// Total pages, or 0 while pagination is still running.
    var pageCount: Int { get }
    /// A freshly built view for `index`. The host keeps at most three alive.
    func pageView(at index: Int) -> PagedPageView?
    /// UTF-16 offset of the first character of `index` within the book, for
    /// the selection card and position persistence. Nil when the format has
    /// no character offsets (EPUB's rendered pages, PDF).
    func characterOffset(at index: Int) -> Int?
    /// The text of `index`, when the format can name it (TXT/MD). Nil
    /// otherwise; the selection card then works from the page view itself.
    func pageText(at index: Int) -> String?
    /// The paper colour behind the page. The controller is transparent so the
    /// sheet can reach under the chrome; this is what fills it.
    var pageBackground: UIColor { get }
}

/// A page that can answer "which word is under this point". Only text pages
/// can; EPUB's rendered pages and PDF have their own selection models.
@MainActor
protocol SelectablePageView: PagedPageView {
    func wordRange(at point: CGPoint) -> NSRange?
    func highlight(_ range: NSRange)
}

extension PagedPageSource {
    func characterOffset(at index: Int) -> Int? { nil }
    func pageText(at index: Int) -> String? { nil }
}

#endif
