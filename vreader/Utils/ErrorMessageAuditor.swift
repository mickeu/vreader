// Purpose: Centralizes error → user-facing message mapping.
// Ensures no raw paths, URLs, or technical details leak to the UI.
//
// Key decisions:
// - Delegates to domain-specific userMessage where available (ImportError).
// - For errors with LocalizedError conformance, uses sanitized messages.
// - Unknown errors get a generic fallback.
// - Never exposes file paths, stack traces, or internal identifiers.
//
// @coordinates-with: ImportError.swift, AIError.swift, SyncTypes.swift,
//   KeychainService.swift, SearchIndexStore.swift

import Foundation

/// Sanitizes errors into user-friendly messages for UI display.
enum ErrorMessageAuditor {

    /// The generic fallback message for unrecognized errors.
    static let genericMessage = L10n.text("error.unexpected")

    /// Returns a user-safe error message for any Error.
    /// Never exposes file paths, technical details, or internal state.
    static func sanitize(_ error: Error) -> String {
        switch error {
        // ImportError already has carefully written userMessage
        case let importError as ImportError:
            return importError.userMessage

        case let persistenceError as PersistenceError:
            return sanitizePersistence(persistenceError)

        case let keychainError as KeychainError:
            return sanitizeKeychain(keychainError)

        case let aiError as AIError:
            return sanitizeAI(aiError)

        case let syncError as SyncError:
            return sanitizeSync(syncError)

        case let searchError as SearchIndexError:
            return sanitizeSearch(searchError)

        default:
            return genericMessage
        }
    }

    // MARK: - Private

    private static func sanitizePersistence(_ error: PersistenceError) -> String {
        switch error {
        case .recordNotFound:
            return L10n.text("error.item.not.found")
        case .invalidContent:
            return L10n.text("error.content.could.not.process")
        case .partialBulkInsert(let insertedKeys, _):
            return String(format: L10n.text("error.partial.bulk.insert", comment: ""), insertedKeys.count)
        }
    }

    private static func sanitizeKeychain(_ error: KeychainError) -> String {
        // All keychain errors map to one user-facing message — details are internal.
        L10n.text("error.secure.storage")
    }

    private static func sanitizeAI(_ error: AIError) -> String {
        switch error {
        case .featureDisabled:
            return L10n.text("ai.ai.features.are.currently.disabled")
        case .consentRequired:
            return L10n.text("ai.please.grant.consent.to.use.ai.features")
        case .apiKeyMissing:
            return L10n.text("ai.no.api.key.configured.add.one.in.settings")
        case .providerError:
            return L10n.text("error.ai.service")
        case .networkError:
            return L10n.text("error.network.check.connection")
        case .rateLimited:
            return L10n.text("error.too.many.requests")
        case .contextExtractionFailed:
            return L10n.text("ai.could.not.extract.text.context.for.ai")
        case .invalidResponse:
            return L10n.text("ai.received.an.invalid.response.from.the.ai.provide")
        case .cacheMiss:
            // Internal-only error; should not reach UI. Generic fallback.
            return genericMessage
        case .toolUseUnsupported:
            // Feature #91: capability gate; the chat falls back to the non-tool
            // path, so this should not surface — generic fallback if it does.
            return genericMessage
        }
    }

    private static func sanitizeSync(_ error: SyncError) -> String {
        switch error {
        case .syncDisabled:
            return L10n.text("error.sync.disabled")
        case .networkUnavailable:
            return L10n.text("error.sync.network.unavailable")
        case .authenticationFailed:
            return L10n.text("error.sync.authentication.failed")
        case .quotaExceeded:
            return L10n.text("error.sync.quota.exceeded")
        case .checksumMismatch:
            return L10n.text("error.sync.file.verification")
        case .mergeConflict:
            return L10n.text("error.sync.conflict")
        case .unknown:
            return L10n.text("error.sync")
        }
    }

    private static func sanitizeSearch(_ error: SearchIndexError) -> String {
        switch error {
        case .databaseOpenFailed:
            return L10n.text("error.search.index.open")
        case .queryFailed:
            return L10n.text("error.search.query")
        case .indexFailed:
            return L10n.text("error.search.index")
        }
    }
}
