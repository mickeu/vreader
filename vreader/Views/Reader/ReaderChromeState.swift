import Observation

/// Reader-wide state for the bottom settings chrome.
/// The top reader chrome is intentionally outside this state.
@Observable
final class ReaderChromeState {
    /// The bottom settings bar starts hidden: opening a book shows the page,
    /// not the settings panel. A double tap on the content reveals it.
    var bottomBarVisible = false

    func openBottomBar() {
        bottomBarVisible = true
    }

    func closeBottomBar() {
        bottomBarVisible = false
    }
}
