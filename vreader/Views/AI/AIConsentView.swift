// Purpose: Consent prompt shown before first AI feature use.
// Explains what data will be sent and requires explicit opt-in.
//
// Key decisions:
// - Informational text explains data sharing clearly.
// - Single "I Agree" button to grant consent.
// - No dismiss without action — user must explicitly consent or navigate away.
// - Uses AIConsentManager directly for simplicity in V1.
//
// @coordinates-with: AIConsentManager.swift, AIAssistantView.swift

import SwiftUI

/// Consent prompt for AI features.
struct AIConsentView: View {
    let onConsent: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield")
                .font(.largeTitle)
                .foregroundStyle(.blue)

            Text(L10n.text("ai.ai.assistant"))
                .font(.headline)

            Text(L10n.text("ai.to.use.ai.features.text.from.your.current.readin"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(L10n.text("ai.i.agree.enable.ai")) {
                onConsent()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("aiConsentButton")

            Text(L10n.text("ai.you.can.revoke.consent.at.any.time.in.settings"))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding()
        .accessibilityIdentifier("aiConsentView")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L10n.text("ai.ai.consent.required.text.from.your.reading.posit")))
    }
}
