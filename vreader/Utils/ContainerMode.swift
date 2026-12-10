// Purpose: App-wide persistence mode for communicating SwiftData recovery state.

import SwiftUI

/// Describes whether the library's SwiftData store is durable for this launch.
enum ContainerMode: Sendable, Equatable {
    /// The configured persistent store opened normally.
    case normal
    /// A failed migration was preserved and a fresh persistent V12 store opened.
    case recoveredPersistent
    /// Persistent recovery failed; the app is using an ephemeral in-memory store.
    case recoveredInMemory
}

private struct ContainerModeKey: EnvironmentKey {
    static let defaultValue: ContainerMode = .normal
}

extension EnvironmentValues {
    /// The persistence durability mode selected during app launch recovery.
    var containerMode: ContainerMode {
        get { self[ContainerModeKey.self] }
        set { self[ContainerModeKey.self] = newValue }
    }
}
