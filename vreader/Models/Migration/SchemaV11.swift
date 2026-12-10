// Purpose: Schema version 11 adds the standalone RemoteBook shelf entity.
// This is additive and therefore uses SwiftData's lightweight migration.

import Foundation
import SwiftData

enum SchemaV11: VersionedSchema {
    static let versionIdentifier = Schema.Version(11, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV10.models + [RemoteBook.self]
    }
}
