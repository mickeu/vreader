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
            ForEach(LanguagePreference.allCases) { option in
                Button {
                    storedPreference = option.rawValue
                } label: {
                    HStack {
                        Text(L10n.text(option.displayKey))
                        Spacer()
                        if preference == option {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                                .accessibilityLabel(L10n.text("settings.language.selected"))
                        }
                    }
                }
                .accessibilityIdentifier("settingsLanguage\(option.rawValue)")
                .accessibilityAddTraits(preference == option ? .isSelected : [])
                .glassSettingsRow()
            }
        }
    }
}
