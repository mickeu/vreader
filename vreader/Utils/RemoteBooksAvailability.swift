// Purpose: App-wide availability flag for RemoteBook features after migration recovery.

import SwiftUI

private struct RemoteBooksUnavailableKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True only after the app preserved a failed migration store and opened a
    /// fresh V12 store. Local library features remain available.
    var remoteBooksUnavailable: Bool {
        get { self[RemoteBooksUnavailableKey.self] }
        set { self[RemoteBooksUnavailableKey.self] = newValue }
    }
}
