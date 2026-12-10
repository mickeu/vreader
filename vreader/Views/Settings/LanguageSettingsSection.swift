import SwiftUI

/// In-app language picker. It writes the preference immediately; the app root
/// observes the same defaults key and redraws all localized visible strings.
struct LanguageSettingsSection: View {
    @AppStorage(LanguagePreference.defaultsKey) private var storedPreference = LanguagePreference.system.rawValue

    private var preference: LanguagePreference {
        LanguagePreference(rawValue: storedPreference) ?? .system
    }

    var body: some View {
        GlassSettingsSection(
            title: L10n.text("settings.language"),
            footer: L10n.text("settings.language.detail")
        ) {
            ForEach(Array(LanguagePreference.allCases.enumerated()), id: \.element.id) { index, option in
                if index > 0 {
                    rowSeparator
                }
                row(for: option)
            }
        }
    }

    @ViewBuilder
    private func row(for option: LanguagePreference) -> some View {
        let isSelected = preference == option
        Button {
            storedPreference = option.rawValue
        } label: {
            HStack {
                Text(L10n.text(option.displayKey))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
            // Own the whole row as the hit target. Without this the stacked
            // buttons inside one glass card collapse into a single hit region
            // and any tap in the card selects the first option only.
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settingsLanguage\(option.rawValue)")
        .accessibilityLabel(L10n.text(option.displayKey))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var rowSeparator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.22))
            .frame(height: 1 / UIScreen.main.scale)
            .padding(.leading, 16)
    }
}
