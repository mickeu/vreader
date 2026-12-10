import SwiftUI
import UIKit

/// A Settings group with one native Liquid Glass surface for all of its rows.
/// The title and optional footer remain outside the glass card, matching the
/// platform's grouped-settings hierarchy while keeping the group visually whole.
struct GlassSettingsSection<Content: View>: View {
    private let title: String
    private let footer: String?
    private let content: Content

    init(
        title: String = "",
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                SettingsSectionHeader(theme: theme, title: title)
                    .padding(.horizontal, 16)
            }

            VStack(spacing: 0) {
                content
            }
            // The glass sits behind the rows, not over them: a glass layer
            // placed above would swallow taps and route every hit in the card
            // to the first control, so one card could only ever select its
            // first option.
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.clear)
                    .glassEffect(
                        .regular,
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
            }

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ReaderThemeV2 {
        colorScheme == .dark ? .dark : .paper
    }
}

/// Gives a child row the shared insets and separator used inside a
/// `GlassSettingsSection`. The separator is intentionally owned by the group,
/// so the card remains a single glass surface.
///
/// The row deliberately does not widen its own hit area: a row that swallows
/// the whole card width would make every control in the card share one hit
/// region, which is why two buttons in one card used to select the first one
/// no matter where they were tapped.
private struct GlassSettingsRowModifier: ViewModifier {
    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            content
                .frame(minHeight: 44)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
            Rectangle()
                .fill(Color.primary.opacity(0.22))
                .frame(height: 1 / UIScreen.main.scale)
                .padding(.leading, 16)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    func glassSettingsRow() -> some View {
        modifier(GlassSettingsRowModifier())
    }
}
