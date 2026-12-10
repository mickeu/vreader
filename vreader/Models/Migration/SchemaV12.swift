// Purpose: Schema version 12 adds paragraph-anchor progress fields to RemoteBook.
// This is additive and therefore uses SwiftData's lightweight migration.

import Foundation
import SwiftData

enum SchemaV12: VersionedSchema {
    static let versionIdentifier = Schema.Version(12, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV11.models
    }
}
