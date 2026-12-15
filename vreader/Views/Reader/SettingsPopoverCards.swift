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
    var theme: ReaderPalette = .default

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
    var theme: ReaderPalette = .default

    var body: some View {
        // A form, not a list: each control is a labelled card on the sheet's
        // own glass. Flattening this into hairline rows (the Display panel's
        // shape) turned the sheet into a tall empty page with a stretched
        // segmented control — the controls are wide, and a row layout leaves
        // them nothing to hold onto.
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // No title: the sheet's own header already says 「字体」, and a
                // card repeating it read as a second, smaller sheet.
                card {
                    GlassSegmentedPicker(
                        options: [("系统", ReaderFontFamily.system), ("衬线", ReaderFontFamily.serif), ("等宽", ReaderFontFamily.monospace)],
                        selection: $selection,
                        theme: theme
                    )
                    // No visible title here (the sheet's header already says
                    // 「字体」), so the control carries the name itself.
                    .accessibilityLabel("字体样式")
                }
                card("中日韩字符间距") {
                    Toggle("", isOn: $cjkSpacing)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        // The visible title lives outside the control, so
                        // VoiceOver had nothing to name it with.
                        .accessibilityLabel("中日韩字符间距")
                    helpText("为中日韩字符增加额外字距，提升可读性。")
                }
                card("中文转换") {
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
                }
                card("本书的自定义设置") {
                    Toggle("", isOn: $isPerBookEnabled)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityLabel("本书的自定义设置")
                    helpText(isPerBookEnabled ? "字体、间距和主题改动只应用于本书。" : "所有书籍共用同一组设置。")
                }
                card("预览") {
                    Text("敏捷的棕色狐狸跳过懒狗。\n排版对舒适阅读很重要。")
                        .foregroundStyle(previewText)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(previewBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .accessibilityIdentifier("fontFamilyCard")
    }

    /// One labelled block. The title sits above the control, the card wash is
    /// the sheet family's (`cardWashColor`), and the radius matches the
    /// Display panel's rows so the sheets still read as one app.
    @ViewBuilder
    private func card<Content: View>(
        _ title: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(theme.inkColor))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardWashColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
    let theme: ReaderPalette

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
    var theme: ReaderPalette = .default

    /// The selected segment: an opaque platform colour on the track, so the
    /// label stays readable in both themes. A translucent wash made the
    /// selection invisible on the light sheet.
    private var segmentFill: Color {
        Color(uiColor: .tertiarySystemBackground)
    }
    /// The track the segments sit in — must be visibly darker than the card,
    /// otherwise the control has no edge.
    private var trackFill: Color {
        Color.primary.opacity(0.08)
    }
    /// The light-sheet selection needs a raised edge against both its white
    /// fill and the card wash; the dark sheet retains its existing treatment.
    private var segmentShadow: Color {
        Color.primary.opacity(0.12)
    }
    /// Spoken on every segment while the control is disabled: a greyed control
    /// with no reason is a dead end under VoiceOver.
    var disabledHint: String? = nil
    var isEnabled = true

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.0) { title, value in
                hinted(
                    Button { selection = value } label: {
                        Text(title)
                            .font(.system(size: 14, weight: selection == value ? .semibold : .regular))
                            .foregroundStyle(selection == value ? Color(theme.inkColor) : Color(theme.subColor))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            // A rounded rect, not a capsule: across a full-width
                            // control a capsule reads as a pill floating in the
                            // row, which is what made the sheet look broken.
                            .background {
                                if selection == value {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(segmentFill)
                                        .shadow(color: segmentShadow, radius: 3, y: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityAddTraits(selection == value ? .isSelected : [])
                )
            }
        }
        .padding(3)
        .background(trackFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(
                    Color.primary.opacity(0.08),
                    lineWidth: 0.5
                )
        }
        .disabled(!isEnabled)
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
    var theme: ReaderPalette = .default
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
                        .fill(Color(theme.accentColor).opacity(0.10))
                }
            }
            .contentShape(Rectangle())
            .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .disabled(!isEnabled)
    }
}
