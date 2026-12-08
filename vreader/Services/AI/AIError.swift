// Purpose: Error taxonomy for the AI assistant feature.
// Maps every failure mode to a user-friendly message and a programmatic case.
//
// Key decisions:
// - Each gate (feature flag, consent, API key) has its own error case.
// - Provider and network errors carry underlying messages for debugging.
// - rateLimited includes optional retry-after for backoff.
// - cacheMiss is internal-only — never surfaced to the user.
// - Conforms to LocalizedError for SwiftUI error display.
//
// @coordinates-with: AIService.swift, AIAssistantViewModel.swift

import Foundation

/// Errors from the AI assistant subsystem.
enum AIError: Error, LocalizedError, Sendable, Equatable {
    /// The AI assistant feature flag is disabled.
    case featureDisabled

    /// The user has not granted consent for AI features.
    case consentRequired

    /// No API key is stored in the Keychain.
    case apiKeyMissing

    /// The AI provider returned an error.
    case providerError(String)

    /// A network-level error occurred.
    case networkError(String)

    /// The provider rate-limited the request.
    case rateLimited(retryAfterSeconds: Int?)

    /// Context extraction around the locator failed.
    case contextExtractionFailed

    /// The provider returned an unparseable response.
    case invalidResponse

    /// No cached response found. Internal only — not user-facing.
    case cacheMiss

    /// Feature #91: the active provider does not support tool/function calling,
    /// so the agentic loop cannot run. The chat falls back to the non-tool path —
    /// this is the default `AIProvider.sendToolRequest` behavior for any provider
    /// that doesn't override it.
    case toolUseUnsupported

    var errorDescription: String? {
        switch self {
        case .featureDisabled:
            return String(localized: "ai.ai.features.are.currently.disabled")
        case .consentRequired:
            return String(localized: "ai.please.grant.consent.to.use.ai.features")
        case .apiKeyMissing:
            return String(localized: "ai.no.api.key.configured.add.one.in.settings")
        case .providerError(let message):
            return String(format: NSLocalizedString("ai.ai.provider.error.message", comment: ""), message)
        case .networkError(let message):
            return String(format: NSLocalizedString("ai.network.error.message", comment: ""), message)
        case .rateLimited(let retryAfter):
            if let seconds = retryAfter {
                return String(format: NSLocalizedString("ai.rate.limited.try.again.in.seconds.seconds", comment: ""), seconds)
            }
            return String(localized: "ai.rate.limited.please.try.again.later")
        case .contextExtractionFailed:
            return String(localized: "ai.could.not.extract.text.context.for.ai")
        case .invalidResponse:
            return String(localized: "ai.received.an.invalid.response.from.the.ai.provide")
        case .cacheMiss:
            return String(localized: "ai.no.cached.response.available")
        case .toolUseUnsupported:
            return String(localized: "ai.this.ai.provider.does.not.support.tool.calling")
        }
    }
}
