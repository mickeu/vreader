// Purpose: Service for library refresh operations — file existence verification
// and refresh throttling. Does NOT rescan file bytes (Section 9.1).
//
// Key decisions:
// - Refresh verifies file existence + updates lightweight timestamps only.
// - Full metadata re-parse is a separate manual "Rebuild Metadata" action.
// - Throttled: minimum 5s between refreshes (configurable for tests).
// - FileExistenceChecking protocol enables mock injection for tests.
// - Uses @unchecked Sendable with NSLock for mutable throttle state.
//   This is safe because: (1) the class is final, (2) all mutable state (_lastRefreshTime)
//   is guarded by the same lock, (3) the lock scope is minimal (no await inside lock).

import Foundation

/// Protocol for file existence checking, enabling mock injection in tests.
protocol FileExistenceChecking: Sendable {
    func fileExists(atPath path: String) -> Bool
}

/// Default implementation using FileManager.
struct DefaultFileExistenceChecker: FileExistenceChecking {
    func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }
}

/// Service for library refresh operations.
