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
            .glassEffect(
                .regular,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ReaderThemeV2 {
        colorScheme == .dark ? .dark : .paper
    }
}

/// Gives a child row the shared insets, hit target, and separator used inside a
/// `GlassSettingsSection`. The separator is intentionally owned by the group,
/// so the card remains a single glass surface.
private struct GlassSettingsRowModifier: ViewModifier {
    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            content
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
            Rectangle()
                .fill(Color.primary.opacity(0.22))
                .frame(height: 1 / UIScreen.main.scale)
                .padding(.leading, 16)
        }
    }
}

extension View {
    func glassSettingsRow() -> some View {
        modifier(GlassSettingsRowModifier())
    }
}
