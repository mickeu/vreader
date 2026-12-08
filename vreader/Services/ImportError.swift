// Purpose: Structured domain errors for the book import pipeline.
// Each case maps to a user-facing message via the `userMessage` computed property.
//
// @coordinates-with: BookImporter.swift, ImportJobQueue.swift

import Foundation

/// Structured errors for the import pipeline.
enum ImportError: Error, Equatable, Sendable {
    /// File format is not supported for import.
    case unsupportedFormat(String)

    /// TXT file appears to be a binary file masquerading as text.
    case binaryMasquerade

    /// File could not be read (missing, permissions, etc.).
    case fileNotReadable(String)

    /// SHA-256 hash computation failed.
    case hashComputationFailed(String)

    /// A book with the same fingerprint already exists in the library.
    /// Note: V1 importer returns `ImportResult(isDuplicate: true)` instead of throwing this.
    /// Reserved for future use by external callers or strict-mode import.
    case duplicateBook(fingerprintKey: String)

    /// Atomic copy to sandbox failed.
    case sandboxCopyFailed(String)

    /// TXT encoding could not be detected.
    case encodingDetectionFailed

    /// Import was cancelled by the user.
    case cancelled

    /// Security-scoped resource access was denied.
    case securityScopeAccessDenied

    /// Book not found in persistence for the given key.
    case bookNotFound(String)

    /// Persistence operation failed during import.
    case persistenceFailed

    /// User-facing error message suitable for display in UI.
    /// Keeps messages generic to avoid leaking system/path details.
    var userMessage: String {
        switch self {
        case .unsupportedFormat(let ext):
            let displayExt = ext.isEmpty ? "unknown" : ext
            return String(format: NSLocalizedString("importerror.swift.the.file.format", comment: ""), displayExt)
        case .binaryMasquerade:
            return String(localized: "importerror.swift.this.file.appears.to.be.a.binary.file.not.a.text")
        case .fileNotReadable:
            return String(localized: "importerror.swift.the.file.could.not.be.read.it.may.be.missing.or.")
        case .hashComputationFailed:
            return String(localized: "importerror.swift.could.not.verify.file.integrity")
        case .duplicateBook:
            return String(localized: "importerror.swift.this.book.is.already.in.your.library")
        case .sandboxCopyFailed:
            return String(localized: "importerror.swift.could.not.save.the.file.to.the.library")
        case .encodingDetectionFailed:
            return String(localized: "importerror.swift.could.not.detect.the.text.file.encoding")
        case .cancelled:
            return String(localized: "importerror.swift.import.was.cancelled")
        case .securityScopeAccessDenied:
            return String(localized: "importerror.swift.permission.to.access.this.file.was.denied")
        case .bookNotFound:
            return String(localized: "importerror.swift.the.book.could.not.be.found.in.the.library")
        case .persistenceFailed:
            return String(localized: "importerror.swift.could.not.save.the.book.to.the.library")
        }
    }

    /// Diagnostic message with technical details for internal logging.
    var diagnosticMessage: String {
        switch self {
        case .fileNotReadable(let reason):
            return "fileNotReadable: \(reason)"
        case .hashComputationFailed(let reason):
            return "hashComputationFailed: \(reason)"
        case .sandboxCopyFailed(let reason):
            return "sandboxCopyFailed: \(reason)"
        case .bookNotFound(let key):
            return "bookNotFound: \(key)"
        case .persistenceFailed:
            return "persistenceFailed"
        default:
            return userMessage
        }
    }
}
