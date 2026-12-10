// Purpose: Main AI assistant panel UI.
// Shows action buttons, response text, and state-dependent content.
//
// Key decisions:
// - Minimal V1 UI — action buttons and text display.
// - Shows consent view when consent is required.
// - Shows disabled message when feature flag is off.
// - Loading state shows progress indicator.
// - Response text is scrollable.
//
// @coordinates-with: AIAssistantViewModel.swift, AIConsentView.swift

import SwiftUI

/// Main AI assistant panel view.
struct AIAssistantView: View {
    let viewModel: AIAssistantViewModel

    var body: some View {
        VStack(spacing: 16) {
            switch viewModel.state {
            case .idle:
                Text(L10n.text("ai.select.an.action.to.get.ai.assistance"))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text(L10n.text("ai.ai.assistant.ready.select.an.action.to.get.ai.as")))

            case .loading:
                ProgressView(L10n.text("ai.processing"))
                    .accessibilityLabel(Text(L10n.text("ai.ai.is.processing.your.request")))

            case .streaming:
                ScrollView {
                    Text(viewModel.responseText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(Text(String(format: L10n.text("ai.ai.response.viewmodel.responsetext", comment: ""), viewModel.responseText)))
                }

            case .complete:
                ScrollView {
                    Text(viewModel.responseText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .accessibilityLabel(Text(String(format: L10n.text("ai.ai.response.complete.viewmodel.responsetext", comment: ""), viewModel.responseText)))
                }

            case .error(let message):
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                    Text(message)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(String(format: L10n.text("ai.ai.error.message", comment: ""), message)))

            case .consentRequired:
                AIConsentView {
                    viewModel.grantConsent()
                }

            case .featureDisabled:
                VStack(spacing: 8) {
                    Image(systemName: "wand.and.stars.inverse")
                        .foregroundStyle(.secondary)
                    Text(L10n.text("ai.ai.features.are.currently.disabled"))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(L10n.text("ai.ai.features.are.currently.disabled")))
            }
        }
        .padding()
    }
}
