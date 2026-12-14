import SwiftUI

/// Compact Liquid Glass card for choosing a page-turn style.
/// The three ways a reader can move between pages. Scroll is a layout, not a
/// transition, so it cannot live in `PageTurnAnimation`; this is the single
/// value the card, the panel row and the reader all agree on.
enum PageTurnStyle: Hashable {
    case curl
    case slide
    case scroll

    var animation: PageTurnAnimation? {
        switch self {
        case .curl: return .curl
        case .slide: return .slide
        case .scroll: return nil
        }
    }

    var localizationKey: String {
        switch self {
        case .curl: return "reader.animation.curl"
        case .slide: return "reader.animation.slide"
        case .scroll: return "reader.animation.scroll"
        }
    }

    var descriptionKey: String { localizationKey + ".description" }
}

struct PageTurnStyleCard: View {
    @Binding var selection: PageTurnStyle
    let onSelect: () -> Void
    var theme: ReaderThemeV2 = .paper

    var body: some View {
        ScrollView {
            SettingsChoiceCard {
                ForEach(Array([PageTurnStyle.curl, .slide, .scroll].enumerated()), id: \.element) { index, style in
                    if index > 0 { SettingsRowSeparator(theme: theme) }
                    SettingsChoiceRow(
                        title: L10n.text(style.localizationKey),
                        subtitle: L10n.text(style.descriptionKey),
                        isSelected: selection == style,
                        theme: theme,
                        action: {
                            DiagLog.write("settings: page turn row tapped \(style.localizationKey)")
                            selection = style
                            onSelect()
                        }
                    )
                }
            }
        }
        .accessibilityIdentifier("pageTurnStyleCard")
    }
}

/// Compact Liquid Glass card for choosing a reading font family.
struct FontFamilyCard: View {
    @Binding var selection: ReaderFontFamily
    @Binding var cjkSpacing: Bool
    @Binding var chineseConversion: ChineseConversionDirection
    /// False for formats whose engine cannot apply the conversion (EPUB/AZW3/
    /// PDF). The picker keeps its place so the list does not reflow; it greys
    /// out with the reason underneath.
    let chineseConversionEnabled: Bool
    /// One source of truth: the panel owns this flag, loads it from the store
    /// and writes the override from its own `onChange`. A card-local copy would
    /// drift from it whenever the sheet is re-presented.
    @Binding var isPerBookEnabled: Bool
    let previewBackground: Color
    let previewText: Color
    /// Sheet theme — the card wash follows dark/light like the panel body.
    var theme: ReaderThemeV2 = .paper

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("字体")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                SettingsRowSeparator(theme: theme)
                GlassSegmentedPicker(
                    options: [("系统", ReaderFontFamily.system), ("衬线", ReaderFontFamily.serif), ("等宽", ReaderFontFamily.monospace)],
                    selection: $selection,
                    theme: theme
                )
                settingsToggle("中日韩字符间距", isOn: $cjkSpacing)
                helpText("为中日韩字符增加额外字距，提升可读性。")
                SettingsRowSeparator(theme: theme)
                GlassSegmentedPicker(
                    options: [("无", ChineseConversionDirection.none), ("简→繁", ChineseConversionDirection.simpToTrad), ("繁→简", ChineseConversionDirection.tradToSimp)],
                    selection: $chineseConversion,
                    theme: theme,
                    disabledHint: chineseConversionEnabled
                        ? nil
                        : L10n.text("reader.disabled.chinese.conversion.is.not.yet.available"),
                    isEnabled: chineseConversionEnabled
                )
                .opacity(chineseConversionEnabled ? 1 : 0.4)
                helpText(chineseConversionEnabled
                         ? "在简体与繁体之间转换中文文本。"
                         : L10n.text("reader.disabled.chinese.conversion.is.not.yet.available"))
                settingsToggle("本书的自定义设置", isOn: $isPerBookEnabled)
                helpText(isPerBookEnabled ? "字体、间距和主题改动只应用于本书。" : "所有书籍共用同一组设置。")
                SettingsRowSeparator(theme: theme)
                VStack(alignment: .leading, spacing: 8) {
                    Text("预览").font(.footnote).foregroundStyle(.secondary)
                    Text("敏捷的棕色狐狸跳过懒狗。\n排版对舒适阅读很重要。")
                        .foregroundStyle(previewText)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(previewBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            // Rows on the sheet's own glass with a hairline between them —
            // the Display panel's shape, and the Contents / Notes lists'.
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .accessibilityIdentifier("fontFamilyCard")
    }

    private func settingsToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .padding(14)
    }

    private func helpText(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The hairline between setting rows — the same rule the Contents and Notes
/// sheets draw. One definition so the Display panel and its popovers cannot
/// drift apart again.
private struct SettingsRowSeparator: View {
    let theme: ReaderThemeV2

    var body: some View {
        Rectangle()
            .fill(Color(theme.ruleColor))
            .frame(height: 0.5)
    }
}

private struct GlassSegmentedPicker<Value: Hashable>: View {
    let options: [(String, Value)]
    @Binding var selection: Value
    /// The sheet theme — the raised segment follows it, not the app appearance.
    var theme: ReaderThemeV2 = .paper

    private var segmentFill: Color {
        theme.isDark ? Color.white.opacity(0.16) : Color.white
    }
    /// Spoken on every segment while the control is disabled: a greyed control
    /// with no reason is a dead end under VoiceOver.
    var disabledHint: String? = nil
    var isEnabled = true

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { title, value in
                hinted(
                    Button { selection = value } label: {
                        Text(title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background {
                                if selection == value {
                                    // A raised segment, not an appearance
                                    // colour: white on the light wash, a
                                    // brighter white on the dark one — the same
                                    // read as the Contents sheet's segmented
                                    // control.
                                    Capsule().fill(segmentFill)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == value ? .isSelected : [])
                )
            }
        }
        .padding(4)
        .disabled(!isEnabled)
        .glassEffect(.clear.interactive(), in: Capsule())
    }

    /// Asks for the segment without a hint when there is none: an empty hint
    /// is still an entry in the accessibility tree.
    @ViewBuilder
    private func hinted<V: View>(_ segment: V) -> some View {
        if isEnabled {
            segment
        } else if let disabledHint {
            segment.accessibilityHint(Text(disabledHint))
        } else {
            segment
        }
    }
}

private struct SettingsChoiceCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
    }
}

private struct SettingsChoiceRow: View {
    let title: String
    var subtitle: String? = nil
    let isSelected: Bool
    var isEnabled = true
    /// The sheet theme, so the selected fill steps the same wash as its card.
    var theme: ReaderThemeV2 = .paper
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body.weight(.medium))
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if isSelected { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Selection is a filled shape, not a second sheet of glass: the card
            // already is the glass, and stacking another pane on every row was
            // both the extra layer and the thing that ate the taps.
            .background {
                if isSelected {
                    // A wash inside the row, not a card of its own: the
                    // Contents sheet marks the current chapter the same way
                    // (accent-tinted row) instead of raising a second pane.
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(theme.accentColor).opacity(theme.isDark ? 0.12 : 0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .disabled(!isEnabled)
    }
}
