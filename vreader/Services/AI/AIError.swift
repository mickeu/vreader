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
            return L10n.text("ai.ai.features.are.currently.disabled")
        case .consentRequired:
            return L10n.text("ai.please.grant.consent.to.use.ai.features")
        case .apiKeyMissing:
            return L10n.text("ai.no.api.key.configured.add.one.in.settings")
        case .providerError(let message):
            return String(format: L10n.text("ai.ai.provider.error.message", comment: ""), message)
        case .networkError(let message):
            return String(format: L10n.text("ai.network.error.message", comment: ""), message)
        case .rateLimited(let retryAfter):
            if let seconds = retryAfter {
                return String(format: L10n.text("ai.rate.limited.try.again.in.seconds.seconds", comment: ""), seconds)
            }
            return L10n.text("ai.rate.limited.please.try.again.later")
        case .contextExtractionFailed:
            return L10n.text("ai.could.not.extract.text.context.for.ai")
        case .invalidResponse:
            return L10n.text("ai.received.an.invalid.response.from.the.ai.provide")
        case .cacheMiss:
            return L10n.text("ai.no.cached.response.available")
        case .toolUseUnsupported:
            return L10n.text("ai.this.ai.provider.does.not.support.tool.calling")
        }
    }
}
