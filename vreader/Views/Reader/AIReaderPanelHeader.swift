// Purpose: Feature #60 visual-identity v2 (WI-10) — the AI sheet's
// custom header row. Extracted from `AIReaderPanel` to keep that file
// under the ~300-line guideline.
//
// Mirrors the design `AISheet`'s header (`vreader-panels.jsx`): a
// sparkle accent-gradient avatar, the "AI Assistant" / "with this
// book's context" titles, the feature-#50 in-reader provider picker,
// and a close button.
//
// @coordinates-with: AIReaderPanel.swift, AIProviderPicker.swift,
//   ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

#if canImport(UIKit)
import SwiftUI

/// The AI sheet's design header row (feature #60 WI-10).
struct AIReaderPanelHeader: View {
    /// Visual-identity-v2 theme tokens for the header.
    let theme: ReaderThemeV2
    /// The feature-#50 in-reader provider picker's view model.
    @Bindable var providerPickerViewModel: AIProviderPickerViewModel
    /// Sheet-dismiss action.
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            sparkleAvatar
            titles
            Spacer(minLength: 0)
            // Feature #50 WI-7: in-reader provider picker — preserved
            // through the WI-10 re-skin so the user can still flip the
            // active provider without leaving the reader. Persists to
            // the shared ProviderProfileStore; every in-flight
            // AIService call picks the new provider up via
            // resolveProvider.
            AIProviderPicker(viewModel: providerPickerViewModel)
            closeButton
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    // MARK: - Parts

    /// The design's accent-gradient sparkle disc.
    private var sparkleAvatar: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [
                        Color(theme.accentColor),
                        Color(theme.accentColor).opacity(0.67),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 28, height: 28)
            .overlay(
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }

    /// The "AI Assistant" + "with this book's context" title stack.
    private var titles: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.text("ai.ai.assistant"))
                .font(Font(ReaderTypography.body(for: .sourceSerif4, size: 17)))
                .fontWeight(.semibold)
                .foregroundStyle(Color(theme.inkColor))
            Text(L10n.text("reader.with.this.book.s.context"))
                .font(.system(size: 11))
                .foregroundStyle(Color(theme.subColor))
        }
    }

    /// The circular close button — the design `AISheet`'s dismiss
    /// affordance.
    private var closeButton: some View {
        Button(action: onDismiss) {
            // Same 44pt target / 30pt disc as every sheet's close button, so
            // the AI panel does not answer to a different size.
            ZStack {
                Color.clear
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(
                        theme.isDark
                            ? Color(red: 1.0, green: 0.42, blue: 0.40)
                            : Color(red: 0.82, green: 0.26, blue: 0.24)
                    )
                    .frame(width: 30, height: 30)
                    .background(
                        Circle().fill(
                            theme.isDark
                                ? Color.white.opacity(0.10)
                                : Color.black.opacity(0.06)
                        )
                    )
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.text("reader.close")))
        .accessibilityIdentifier("aiPanelDoneButton")
    }
}
#endif
