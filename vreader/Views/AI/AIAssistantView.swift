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
                Text(LKey.aiSelectAnActionToGetAiAssistance)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text(LKey.aiAiAssistantReadySelectAnActionToGetAiAs))

            case .loading:
                ProgressView("Processing...")
                    .accessibilityLabel(Text(LKey.aiAiIsProcessingYourRequest))

            case .streaming:
                ScrollView {
                    Text(viewModel.responseText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(Text(LKey.aiAiResponseViewmodelResponsetext))
                }

            case .complete:
                ScrollView {
                    Text(viewModel.responseText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .accessibilityLabel(Text(LKey.aiAiResponseCompleteViewmodelResponsetext))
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
                .accessibilityLabel(Text(LKey.aiAiErrorMessage))

            case .consentRequired:
                AIConsentView {
                    viewModel.grantConsent()
                }

            case .featureDisabled:
                VStack(spacing: 8) {
                    Image(systemName: "wand.and.stars.inverse")
                        .foregroundStyle(.secondary)
                    Text(LKey.aiAiFeaturesAreCurrentlyDisabled)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(LKey.aiAiFeaturesAreCurrentlyDisabled))
            }
        }
        .padding()
    }
}
