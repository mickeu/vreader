#if canImport(UIKit)
import SwiftUI
import UIKit

/// Theme controls shown by the reader toolbar's Theme action.
struct ReaderThemePanel: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var store: ReaderSettingsStore

    private var background: UIColor { store.readerBackgroundColor(for: colorScheme) }
    private var foreground: UIColor { store.readerTextColor(for: colorScheme) }

    /// One line per change that must reach the page. A theme tap that lands in
    /// the store but never repaints the reader is otherwise indistinguishable
    /// from a tap that never landed — `settings: theme` lines in `diag.log`
    /// settle which half is broken.
    private func logTheme(_ what: String) {
        let f = { (color: UIColor) in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return "?" }
            return String(format: "%.2f/%.2f/%.2f", r, g, b)
        }
        DiagLog.write(
            "settings: theme \(what) paper=\(store.paperColorIndex) texture=\(store.textureStyle) "
                + "ink=\(store.textColorStyle) bg=\(f(background)) fg=\(f(foreground))"
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            brightnessRow
            Divider()
            paperColorRow
            Divider()
            textureRow
            Divider()
            textColorRow
        }
        .padding(.vertical, 6)
        // A glass card, not `secondarySystemBackground`: that opaque system
        // colour IS the flat white slab on a light sheet. The glass keeps the
        // sheet showing through, which is what the rest of the reader uses.
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 18)
        .presentationDetents([.height(310)])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("readerThemePanel")
    }

    private var brightnessRow: some View {
        HStack(spacing: 14) {
            Text(L10n.text("reader.theme.brightness"))
                .frame(width: 42, alignment: .leading)
            Slider(value: $store.brightness, in: 0.35...1)
                .tint(Color(uiColor: foreground))
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
    }

    private var paperColorRow: some View {
        HStack(spacing: 14) {
            Text(L10n.text("reader.theme.paper.color"))
                .frame(width: 42, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(ReaderThemeAppearance.paperColors.enumerated()), id: \.offset) { index, color in
                        Button {
                            store.paperColorIndex = index
                            logTheme("paper=\(index)")
                        } label: {
                            Circle()
                                .fill(Color(uiColor: color))
                                .frame(width: 24, height: 24)
                                .overlay {
                                    Circle().stroke(Color.primary.opacity(store.paperColorIndex == index ? 0.8 : 0.16), lineWidth: store.paperColorIndex == index ? 2 : 1)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.text("reader.theme.paper.color"))
                    }
                }
                .padding(.vertical, 3)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
    }

    private var textureRow: some View {
        HStack(spacing: 14) {
            Text(L10n.text("reader.theme.texture"))
                .frame(width: 42, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ReaderTextureStyle.selectable(current: store.textureStyle)) { style in
                        Button {
                            // Only the texture is chosen here. The custom photo
                            // is a separate opt-in (`useCustomBackground`) gated
                            // on the Photo theme — flipping it from a texture
                            // pick would switch on a background that has no
                            // image yet, or switch off one the theme still owns.
                            store.textureStyle = style.rawValue
                            logTheme("texture=\(style.rawValue)")
                        } label: {
                            Text(L10n.text(style.localizationKey))
                                .font(.footnote)
                                .lineLimit(1)
                                .padding(.horizontal, 11)
                                .frame(height: 30)
                                .background(store.textureStyle == style.rawValue ? Color(uiColor: foreground) : Color(uiColor: background).opacity(0.55))
                                .foregroundStyle(store.textureStyle == style.rawValue ? Color(uiColor: background) : Color.primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
    }

    private var textColorRow: some View {
        HStack(spacing: 14) {
            Text(L10n.text("reader.theme.text.color"))
                .frame(width: 42, alignment: .leading)
            HStack(spacing: 11) {
                ForEach(ReaderTextColorStyle.allCases) { style in
                    Button {
                        store.textColorStyle = style.rawValue
                        logTheme("ink=\(style.rawValue)")
                    } label: {
                        Group {
                            if style == .automatic {
                                Text(L10n.text("reader.theme.text.auto"))
                                    .font(.caption2)
                            } else {
                                // A type sample rendered in the chosen ink —
                                // a glyph, not copy, so it carries no language.
                                Image(systemName: "textformat.size")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                        }
                        .foregroundStyle(Color(uiColor: ReaderThemeAppearance.textColor(style, over: background)))
                        .frame(minWidth: style == .automatic ? 44 : 28, minHeight: 30)
                        .overlay {
                            Capsule().stroke(Color.primary.opacity(store.textColorStyle == style.rawValue ? 0.7 : 0.12), lineWidth: store.textColorStyle == style.rawValue ? 1.5 : 1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.text(style.localizationKey))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 58)
    }
}

typealias ReaderTextureStyle = ReaderPaperTexture

extension ReaderPaperTexture {
    var localizationKey: String { "reader.texture.\(rawValue)" }

    /// Textures this panel offers. `image` is not a texture of its own — it
    /// marks "composite the custom photo", which needs the Photo theme plus
    /// `useCustomBackground` to draw anything. It is only listed while the
    /// stored style IS `image`, so a legacy value still shows a selected chip
    /// (and picking any other texture moves off it); a fresh install never
    /// sees a chip that would do nothing.
    static func selectable(current: String) -> [ReaderPaperTexture] {
        allCases.filter { $0 != .image || current == $0.rawValue }
    }
}

enum ReaderTextColorStyle: String, CaseIterable, Identifiable {
    case automatic, black, blue, brown, gray
    var id: String { rawValue }
    var localizationKey: String { "reader.theme.text.\(rawValue)" }
}

/// Shared UIKit appearance resolver used by SwiftUI, TXT and Core Text surfaces.
enum ReaderThemeAppearance {
    static let paperColors: [UIColor] = [
        .white,
        UIColor(red: 0xf5 / 255, green: 0xef / 255, blue: 0xe0 / 255, alpha: 1),
        UIColor(red: 0xef / 255, green: 0xe8 / 255, blue: 0xd8 / 255, alpha: 1),
        UIColor(red: 0xe8 / 255, green: 0xe4 / 255, blue: 0xde / 255, alpha: 1),
        UIColor(red: 0xd8 / 255, green: 0xe8 / 255, blue: 0xd0 / 255, alpha: 1),
        UIColor(red: 0xb8 / 255, green: 0xdc / 255, blue: 0xb0 / 255, alpha: 1),
        UIColor(red: 0xc8 / 255, green: 0xe0 / 255, blue: 0xe8 / 255, alpha: 1),
        UIColor(red: 0xe1 / 255, green: 0xd7 / 255, blue: 0xeb / 255, alpha: 1),
        UIColor(red: 0xf0 / 255, green: 0xd9 / 255, blue: 0xdf / 255, alpha: 1),
        UIColor(red: 0xf3 / 255, green: 0xdf / 255, blue: 0xc8 / 255, alpha: 1),
        UIColor(red: 0xdf / 255, green: 0xdf / 255, blue: 0xdf / 255, alpha: 1)
    ]

    static func baseColor(index: Int, scheme: ColorScheme) -> UIColor {
        if scheme == .dark { return UIColor(red: 0x1a / 255, green: 0x18 / 255, blue: 0x15 / 255, alpha: 1) }
        return paperColors[max(0, min(index, paperColors.count - 1))]
    }

    static func textColor(_ style: ReaderTextColorStyle, over background: UIColor) -> UIColor {
        switch style {
        case .automatic:
            var white: CGFloat = 1
            background.getWhite(&white, alpha: nil)
            return white < 0.5 ? .white : UIColor(red: 0x1d / 255, green: 0x1a / 255, blue: 0x14 / 255, alpha: 1)
        case .black: return .black
        case .blue: return UIColor(red: 0x16 / 255, green: 0x3f / 255, blue: 0x68 / 255, alpha: 1)
        case .brown: return UIColor(red: 0x4b / 255, green: 0x2d / 255, blue: 0x18 / 255, alpha: 1)
        case .gray: return UIColor(white: 0.24, alpha: 1)
        }
    }
}
#endif
