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

            Text("ai.ai.assistant")
                .font(.headline)

            Text("ai.to.use.ai.features.text.from.your.current.readin")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("ai.i.agree.enable.ai") {
                onConsent()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("aiConsentButton")

            Text("ai.you.can.revoke.consent.at.any.time.in.settings")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding()
        .accessibilityIdentifier("aiConsentView")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("ai.ai.consent.required.text.from.your.reading.posit"))
    }
}
