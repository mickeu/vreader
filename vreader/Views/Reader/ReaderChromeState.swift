import Observation

/// Reader-wide state for the bottom settings chrome.
/// The top reader chrome is intentionally outside this state.
@Observable
final class ReaderChromeState {
    var bottomBarVisible = true

    func openBottomBar() {
        bottomBarVisible = true
    }

    func closeBottomBar() {
        bottomBarVisible = false
    }
}
