// Purpose: Builds the app's SwiftData `ModelContainer`, deciding whether the
// migration plan is needed and recovering safely when an upgrade fails.

import Foundation
import OSLog
import SwiftData

/// The result of opening the persistent store.
struct ModelContainerOpenResult {
    let container: ModelContainer
    /// Whether remote-source shelves remain available in this recovery launch.
    let remoteBooksUnavailable: Bool
    /// Distinguishes durable migration recovery from an ephemeral in-memory fallback.
    let containerMode: ContainerMode
    let recoveryMessage: String?
}

/// Constructs the SwiftData `ModelContainer`.
enum ModelContainerFactory {
    private static let logger = Logger(subsystem: "com.vreader.app", category: "ModelContainer")

    static func shouldApplyMigrationPlan(
        storeURL: URL?,
        fileManager: FileManager = .default
    ) -> Bool {
        guard let storeURL else { return false }
        return fileManager.fileExists(atPath: storeURL.path)
    }

    /// Opens V12 normally. If an existing store cannot be migrated, preserves
    /// every SQLite sidecar, then creates a new V12 store so local use remains
    /// possible. Do not try to open a V11/V12 store as V10: SwiftData validates
    /// the store metadata against the requested schema and will reject a newer
    /// version; using V10 would therefore not be a reliable read-only fallback.
    static func makeContainerWithRecovery(
        schema: Schema,
        configuration: ModelConfiguration,
        fileManager: FileManager = .default
    ) throws -> ModelContainerOpenResult {
        do {
            return ModelContainerOpenResult(
                container: try makeContainer(schema: schema, configuration: configuration),
                remoteBooksUnavailable: false,
                containerMode: .normal,
                recoveryMessage: nil
            )
        } catch {
            let primaryError = error
            logger.error("V12 store open/migration failed: \(String(describing: error), privacy: .public)")

            // In-memory tests and fresh stores have nothing useful to preserve.
            guard let storeURL = configuration.url,
                  fileManager.fileExists(atPath: storeURL.path) else {
                throw primaryError
            }

            do {
                try preserveFailedStore(at: storeURL, fileManager: fileManager)
                let recovered = try ModelContainer(for: schema, configurations: [configuration])
                logger.notice("Opened fresh V12 store after preserving failed migration store")
                return ModelContainerOpenResult(
                    container: recovered,
                    remoteBooksUnavailable: true,
                    containerMode: .recoveredPersistent,
                    recoveryMessage: L10n.text("app.library.migration.recovered")
                )
            } catch {
                logger.error("Migration recovery also failed: \(String(describing: error), privacy: .public)")

                // A full volume can prevent creation of the replacement store.
                // Keep the app launchable without touching the preserved files.
                do {
                    let inMemoryConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
                    let emergencyContainer = try ModelContainer(
                        for: schema,
                        configurations: [inMemoryConfiguration]
                    )
                    logger.fault("Opened emergency in-memory store after persistent recovery failed")
                    return ModelContainerOpenResult(
                        container: emergencyContainer,
                        remoteBooksUnavailable: true,
                        containerMode: .recoveredInMemory,
                        recoveryMessage: L10n.text("app.library.migration.recovered")
                    )
                } catch {
                    logger.fault("Emergency in-memory store also failed: \(String(describing: error), privacy: .public)")
                    throw primaryError
                }
            }
        }
    }

    /// Builds the primary container, applying the plan only to an existing store.
    static func makeContainer(
        schema: Schema,
        configuration: ModelConfiguration
    ) throws -> ModelContainer {
        if shouldApplyMigrationPlan(storeURL: configuration.url) {
            return try ModelContainer(
                for: schema,
                migrationPlan: VReaderMigrationPlan.self,
                configurations: [configuration]
            )
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Moves SQLite's store and sidecars away atomically enough for recovery.
    /// The preserved files are deliberately retained for a later repair/export.
    private static func preserveFailedStore(at storeURL: URL, fileManager: FileManager) throws {
        let stamp = ISO8601DateFormatter()
            .string(from: .now)
            .replacingOccurrences(of: ":", with: "-")
        let suffix = ".migration-failed-\(stamp)"
        for suffixPart in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: storeURL.path + suffixPart)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let destination = URL(fileURLWithPath: source.path + suffix)
            try fileManager.moveItem(at: source, to: destination)
        }
    }
}
