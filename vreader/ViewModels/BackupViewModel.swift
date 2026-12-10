// Purpose: ViewModel for the WebDAV backup section of WebDAVSettingsView.
// Owns the user-facing backup/restore/list/delete flows: progress reporting,
// error surfacing, and refreshing the on-server backup catalog.
//
// Key decisions:
// - @MainActor + @Observable so SwiftUI binds directly without extra ceremony.
// - Backups happen in detached Tasks; progress is published via @Published-style
//   stored properties updated on the main actor.
// - The provider is injected, not constructed here, so tests can drive a Mock.
//   See WebDAVProviderFactory for the production wiring.
// - Errors surface as a single `errorMessage` string for easy banner display;
//   the underlying error is logged via OSLog.
//
// @coordinates-with: WebDAVSettingsView.swift, WebDAVProviderFactory.swift,
//   BackupProvider.swift, BackupDataCollector.swift, BackupDataRestorer.swift

import Foundation
import OSLog
import SwiftUI

private let log = Logger(subsystem: "com.vreader.app", category: "BackupVM")

@MainActor
@Observable
final class BackupViewModel {

    // MARK: - State

    /// Loaded backups, newest first. Populated by `loadBackups()`.
    var backups: [BackupMetadata] = []

    /// True while `loadBackups()` is in flight.
    var isLoading: Bool = false

    /// True while a backup is being created.
    var isBackingUp: Bool = false

    /// Progress (0.0 → 1.0) of the in-flight backup, if any.
    var backupProgress: Double = 0.0

    /// True while a restore is in flight.
    var isRestoring: Bool = false

    /// Progress (0.0 → 1.0) of the in-flight restore, if any.
    var restoreProgress: Double = 0.0

    /// Surfaced as a banner / inline error in the UI. Cleared by the user or
    /// by the next operation that succeeds.
    var errorMessage: String?

    /// True after a backup completes successfully (resets on next op).
    var lastBackupSucceeded: Bool = false

    // MARK: - Dependencies

    private let provider: BackupProvider

    // MARK: - Init

    init(provider: BackupProvider) {
        self.provider = provider
    }

    // MARK: - Operations

    /// Fetches the catalog of backups from the server. Newest first.
    func loadBackups() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            backups = try await provider.listBackups()
        } catch {
            log.error("listBackups failed: \(String(describing: error), privacy: .public)")
            errorMessage = userMessage(for: error, action: L10n.text("backup.action.load"))
        }
    }

    /// Creates a new backup and uploads it to the server. Refreshes the list on success.
    func performBackup() async {
        isBackingUp = true
        backupProgress = 0.0
        errorMessage = nil
        lastBackupSucceeded = false
        defer { isBackingUp = false }

        do {
            _ = try await provider.backup { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.backupProgress = progress
                }
            }
            lastBackupSucceeded = true
            await loadBackups()
        } catch {
            log.error("backup failed: \(String(describing: error), privacy: .public)")
            errorMessage = userMessage(for: error, action: L10n.text("backup.action.backup"))
        }
    }

    // MARK: - Selective restore (feature #47 WI-6)

    /// Loaded library manifest from the most recent `loadManifest(for:)` call.
    /// Nil before any load OR when the backup has no manifest (legacy
    /// pre-#46 backup) OR when the load failed (errorMessage set).
    var loadedManifest: [BackupLibraryEntry]?

    /// True while `loadManifest(for:)` is in flight.
    var isLoadingManifest: Bool = false

    /// True while `performSelectiveRestore(...)` is in flight.
    var isRestoringSelectively: Bool = false

    /// Most recent selective-restore summary. UI uses this to show
    /// "N imported · M marked for download" after the picker resolves.
    var lastSelectiveRestoreSummary: SelectiveRestoreSummary?

    /// Fetches and decodes `library-manifest.json` from the chosen
    /// backup. Sets `loadedManifest` to the decoded list on success,
    /// nil on any error. The picker view binds to `loadedManifest` and
    /// `errorMessage`.
    func loadManifest(for backupId: UUID) async {
        guard let webdav = provider as? WebDAVProvider else {
            errorMessage = L10n.text("error.restore.requires.webdav")
            return
        }
        isLoadingManifest = true
        errorMessage = nil
        loadedManifest = nil
        defer { isLoadingManifest = false }
        do {
            loadedManifest = try await webdav.loadManifest(backupId: backupId)
            if loadedManifest == nil {
                errorMessage = L10n.text("error.restore.no.recoverable.books")
            }
        } catch {
            log.error("loadManifest failed: \(String(describing: error), privacy: .public)")
            errorMessage = userMessage(for: error, action: L10n.text("backup.action.load.manifest"))
        }
    }

    /// Picker-driven restore. `selectedKeys` is the user's tick set;
    /// every other manifest entry lands as a `.remoteOnly` row that
    /// the lazy-download coordinator fetches on tap.
    func performSelectiveRestore(
        backupId: UUID,
        selectedKeys: Set<String>,
        persistence: PersistenceActor
    ) async {
        guard let webdav = provider as? WebDAVProvider else {
            errorMessage = L10n.text("error.restore.requires.webdav")
            return
        }
        isRestoringSelectively = true
        restoreProgress = 0.0
        errorMessage = nil
        lastSelectiveRestoreSummary = nil
        defer { isRestoringSelectively = false }
        do {
            let summary = try await webdav.restoreSelectively(
                backupId: backupId,
                selectedKeys: selectedKeys,
                persistence: persistence
            ) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.restoreProgress = progress
                }
            }
            lastSelectiveRestoreSummary = summary
        } catch {
            log.error("restoreSelectively failed: \(String(describing: error), privacy: .public)")
            errorMessage = userMessage(for: error, action: L10n.text("backup.action.selective.restore"))
        }
    }

    /// Restores the given backup. Caller is responsible for confirming destructive intent.
    func performRestore(backupId: UUID) async {
        isRestoring = true
        restoreProgress = 0.0
        errorMessage = nil
        defer { isRestoring = false }

        do {
            try await provider.restore(backupId: backupId) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.restoreProgress = progress
                }
            }
        } catch {
            log.error("restore failed: \(String(describing: error), privacy: .public)")
            errorMessage = userMessage(for: error, action: L10n.text("backup.action.restore"))
        }
    }

    /// Deletes the given backup from the server. Refreshes the list on success.
    func deleteBackup(id: UUID) async {
        errorMessage = nil
        do {
            try await provider.deleteBackup(id: id)
            await loadBackups()
        } catch {
            log.error("deleteBackup failed: \(String(describing: error), privacy: .public)")
            errorMessage = userMessage(for: error, action: L10n.text("backup.action.delete"))
        }
    }

    // MARK: - Helpers

    private func userMessage(for error: Error, action: String) -> String {
        let details: String
        if let backupError = error as? BackupError {
            details = backupError.userMessage
        } else if let restoreError = error as? BackupRestoreError {
            details = restoreError.userMessage
        } else {
            details = ErrorMessageAuditor.sanitize(error)
        }
        return String(format: L10n.text("backup.error.with.action"), action, details)
    }
}

extension BackupRestoreError {
    var userMessage: String {
        switch self {
        case .unsupportedSchemaVersion(let section, let actual, let supported):
            return String(format: L10n.text("backupviewmodel.swift.backup.section.section.uses.schema.v.actual.this", comment: ""), section, actual, supported)
        case .partialFailure(let section, let failed, let total):
            return String(format: L10n.text("backup.restore.partial.failure"), failed, total, section)
        }
    }
}

// MARK: - BackupError UI Surface

extension BackupError {
    /// User-visible explanation; never includes paths or stack details.
    var userMessage: String {
        switch self {
        case .archiveCorrupted: return L10n.text("backupviewmodel.swift.the.backup.archive.is.corrupted")
        case .archiveCreationFailed: return L10n.text("backupviewmodel.swift.could.not.create.the.backup.archive")
        case .backupNotFound: return L10n.text("backupviewmodel.swift.backup.not.found.on.the.server")
        case .storageUnavailable(let msg): return String(format: L10n.text("backupviewmodel.swift.server.unavailable.msg", comment: ""), msg)
        case .cancelled: return L10n.text("backup.cancelled")
        case .restorePartiallyFailed(let sections):
            return String(format: L10n.text("backupviewmodel.swift.these.sections.didn.t.restore.sections.other.sec", comment: ""), sections)
        }
    }
}
