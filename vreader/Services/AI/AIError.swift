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
            return String.l10n(.aiAiFeaturesAreCurrentlyDisabled)
        case .consentRequired:
            return String.l10n(.aiPleaseGrantConsentToUseAiFeatures)
        case .apiKeyMissing:
            return String.l10n(.aiNoApiKeyConfiguredAddOneInSettings)
        case .providerError(let message):
            return NSLocalizedString("ai.ai.provider.error.message", comment: "")
        case .networkError(let message):
            return NSLocalizedString("ai.network.error.message", comment: "")
        case .rateLimited(let retryAfter):
            if let seconds = retryAfter {
                return NSLocalizedString("ai.rate.limited.try.again.in.seconds.seconds", comment: "")
            }
            return String.l10n(.aiRateLimitedPleaseTryAgainLater)
        case .contextExtractionFailed:
            return String.l10n(.aiCouldNotExtractTextContextForAi)
        case .invalidResponse:
            return String.l10n(.aiReceivedAnInvalidResponseFromTheAiProvide)
        case .cacheMiss:
            return String.l10n(.aiNoCachedResponseAvailable)
        case .toolUseUnsupported:
            return String.l10n(.aiThisAiProviderDoesNotSupportToolCalling)
        }
    }
}
