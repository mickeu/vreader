// Purpose: Reads a warm book's current position out of the Foliate renderer in
// the exact shape the normal `relocate` event carries, so replaying it feeds
// the same parser the live path uses.
//
// Key decisions:
// - The payload comes from `readerAPI.getState().lastRelocate`, which the host
//   script records on every real relocate. Reading Foliate's internals here
//   directly was wrong: `foliate-view` has no nested `.view` object, so every
//   derived field silently fell back to its default.
// - Pure JS string; no native state.

#if canImport(UIKit)
import Foundation

/// JavaScript that returns the warm session's last relocate payload.
enum ReaderLocateReplayScript {
    static let js = """
    (function () {
      try {
        var st = readerAPI.getState();
        if (!st || !st.lastRelocate) { return null; }
        return st.lastRelocate;
      } catch (e) { return null; }
    })()
    """
}
#endif