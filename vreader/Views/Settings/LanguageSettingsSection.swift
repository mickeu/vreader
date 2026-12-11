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
        let spec = Self.spec(for: option)
        Button {
            storedPreference = option.rawValue
        } label: {
            HStack(spacing: SettingsRowMetrics.tileToTitleSpacing) {
                iconTile(spec)
                Text(L10n.text(option.displayKey))
                    .font(.system(size: SettingsRowMetrics.titleFontSize))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.tint)
                        // Line the tick up with the toggle switches in the AI
                        // card below, which sit 34pt from the card edge.
                        // Same width as the switch's touch target, so the
                        // tick lines up with the capsule's visual centre.
                        .frame(width: PillSwitchMetrics.hitTargetSize,
                               height: PillSwitchMetrics.hitTargetSize,
                               alignment: .center)
                }
            }
            // Own the whole row as the hit target. Without this the stacked
            // buttons inside one glass card collapse into a single hit region
            // and any tap in the card selects the first option only.
            .frame(maxWidth: .infinity, alignment: .leading)
            // Same 16pt gutter as every other row in the sheet.
            .padding(.horizontal, 16)
            .padding(.vertical, SettingsRowMetrics.verticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settingsLanguage\(option.rawValue)")
        .accessibilityLabel(L10n.text(option.displayKey))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// Design-faithful 30pt rounded tile, identical to the AI and Reading
    /// rows below so the whole sheet shares one icon vocabulary.
    private func iconTile(_ spec: SettingsRowSpec) -> some View {
        RoundedRectangle(cornerRadius: SettingsRowMetrics.iconTileCornerRadius, style: .continuous)
            .fill(spec.background.color)
            .frame(width: SettingsRowMetrics.iconTileSize, height: SettingsRowMetrics.iconTileSize)
            .overlay {
                Image(systemName: spec.symbolName)
                    .font(.system(size: SettingsRowMetrics.iconGlyphSize, weight: .regular))
                    .foregroundStyle(.white)
            }
    }

    private static func spec(for option: LanguagePreference) -> SettingsRowSpec {
        switch option {
        case .system: return SettingsRowPalette.languageSystem
        case .zhHans: return SettingsRowPalette.languageZhHans
        }
    }

    private var rowSeparator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.22))
            .frame(height: 1 / UIScreen.main.scale)
            // Start the rule at the title, not the card edge, so the icon
            // column reads as one continuous strip.
            .padding(.leading, 16 + SettingsRowMetrics.iconTileSize + SettingsRowMetrics.tileToTitleSpacing)
            // A hairline must not eat taps meant for the row beside it.
            .allowsHitTesting(false)
    }
}
