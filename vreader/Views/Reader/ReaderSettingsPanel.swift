import PhotosUI
import SwiftUI

/// Reader appearance settings, arranged as Liquid Glass controls.
struct ReaderSettingsPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ReaderSettingsStore
    var bookFingerprintKey: String?
    var perBookBaseURL: URL?
    var formatCapabilities: FormatCapabilities? = nil
    var bookFormat: BookFormat? = nil

    @State private var isPerBookEnabled = false
    @State private var activePopover: SettingsPopover?

    /// `Identifiable.ID` must be `Hashable`; `Self` is only usable as the id
    /// when the enum says so itself.
    private enum SettingsPopover: Hashable, Identifiable {
        case pageTurn
        case fontFamily
        var id: Self { self }
    }

    private var sheetTheme: ReaderThemeV2 { store.effectiveTheme(for: colorScheme) }
    private var foreground: UIColor { store.readerTextColor(for: colorScheme) }

    var sheetChromeTitleForTesting: String? { "设置" }

    var body: some View {
        ReaderSheetChrome(theme: sheetTheme, title: "设置", onClose: { dismiss() }) {
            ScrollView {
                VStack(spacing: 20) {
                    controlGrid
                    cjkCard
                    conversionCard
                    if bookFingerprintKey != nil { perBookCard }
                    previewCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .onAppear { loadPerBookState() }
        .onChange(of: store.typography.fontSize) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.lineSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.paragraphSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.pageMargin) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.characterSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.firstLineIndentCharacters) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.fontFamily) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.cjkSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.chineseConversion) { _, _ in syncPerBookIfEnabled() }
        .sheet(item: $activePopover) { popover in
            switch popover {
            case .pageTurn:
                PageTurnStyleCard(selection: pageTurnBinding) { activePopover = nil }
                    .presentationDetents([.height(260)])
                    .presentationDragIndicator(.visible)
            case .fontFamily:
                FontFamilyCard(
                    selection: $store.typography.fontFamily,
                    cjkSpacing: $store.typography.cjkSpacing,
                    chineseConversion: $store.chineseConversion,
                    isPerBookEnabled: $isPerBookEnabled,
                    previewBackground: Color(store.readerBackgroundColor(for: colorScheme)),
                    previewText: Color(store.readerTextColor(for: colorScheme)),
                    onPerBookChange: updatePerBookSetting
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerSettingsPanel")
    }

    // MARK: - Typography controls

    private var controlGrid: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                compactValueCard(
                    value: store.typography.fontSize,
                    format: { String(format: "%.0f", $0) },
                    decrement: stepFontSize(-1),
                    increment: stepFontSize(1)
                ) {
                    Image(systemName: "textformat.size")
                        .font(.system(size: 13, weight: .medium))
                }
                compactValueCard(
                    value: store.typography.lineSpacing,
                    format: { String(format: "%.1f", $0) },
                    decrement: stepLineSpacing(-1),
                    increment: stepLineSpacing(1)
                ) {
                    Image(systemName: "line.3.horizontal")
                }
            }
            HStack(spacing: 12) {
                compactValueCard(
                    value: store.typography.paragraphSpacing,
                    format: { String(format: "%.1f", $0) },
                    decrement: stepParagraphSpacing(-1),
                    increment: stepParagraphSpacing(1)
                ) {
                    Text("¶").font(.body)
                }
                compactValueCard(
                    value: store.typography.pageMargin,
                    format: { String(format: "%.0f", $0) },
                    decrement: stepPageMargin(-1),
                    increment: stepPageMargin(1)
                ) {
                    Image(systemName: "arrow.left.and.right")
                }
            }
            HStack(spacing: 12) {
                compactNavigationCard(value: fontFamilyName) {
                    Image(systemName: "textformat")
                        .font(.system(size: 13, weight: .medium))
                } action: {
                    activePopover = .fontFamily
                }
                compactNavigationCard(value: pageTurnStyleName) {
                    Image(systemName: "rectangle.on.rectangle")
                } action: {
                    activePopover = .pageTurn
                }
            }
        }
    }

    private func compactValueCard<Icon: View>(
        value: CGFloat,
        format: @escaping (CGFloat) -> String,
        decrement: @escaping () -> Void,
        increment: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        HStack(spacing: 6) {
            icon()
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            compactStepButton(label: "−", action: decrement)
            Text(format(value))
                .font(.headline.monospacedDigit())
                .frame(maxWidth: .infinity)
            compactStepButton(label: "+", action: increment)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func compactNavigationCard<Icon: View>(
        value: String,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                icon()
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                Text(value)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func compactStepButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.title3.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func settingTitle(_ title: String) -> some View {
        Text(title)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Additional settings

    private var cjkCard: some View {
        SettingsGlassCard {
            Toggle("中日韩字符间距", isOn: $store.typography.cjkSpacing)
                .tint(Color.accentColor)
            Text("为中日韩字符增加额外字距，提升可读性。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var conversionCard: some View {
        SettingsGlassCard {
            Picker("", selection: $store.chineseConversion) {
                Text("无").tag(ChineseConversionDirection.none)
                Text("简→繁").tag(ChineseConversionDirection.simpToTrad)
                Text("繁→简").tag(ChineseConversionDirection.tradToSimp)
            }
            .pickerStyle(.segmented)
            .disabled(chineseConversionDisableReason != nil)
            Text("在简体与繁体之间转换中文文本。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var perBookCard: some View {
        SettingsGlassCard {
            Toggle("本书的自定义设置", isOn: $isPerBookEnabled)
                .tint(Color.accentColor)
                .onChange(of: isPerBookEnabled) { _, enabled in
                    if enabled { savePerBookSnapshot() } else { deletePerBookOverride() }
                }
            Text(isPerBookEnabled ? "字体、间距和主题改动只应用于本书。" : "所有书籍共用同一组设置。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            settingTitle("预览")
            Text("敏捷的棕色狐狸跳过懒狗。")
                .font(previewFont)
                .tracking(store.cjkLetterSpacing)
                .lineSpacing(store.lineSpacingPoints)
                .foregroundStyle(Color(store.uiTextColor))
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var pageTurnBinding: Binding<PageTurnStyle> {
        Binding(
            get: {
                // The layout alone decides scroll; the animation field is
                // meaningless while scrolling and must not override it.
                guard store.epubLayout == .paged else { return .scroll }
                return store.pageTurnAnimation == .curl ? .curl : .slide
            },
            set: { value in
                switch value {
                case .curl, .slide:
                    store.epubLayout = .paged
                    if let animation = value.animation { store.pageTurnAnimation = animation }
                case .scroll:
                    store.epubLayout = .scroll
                }
            }
        )
    }

    private var pageTurnStyleName: String { L10n.text(pageTurnBinding.wrappedValue.localizationKey) }

    private var fontFamilyName: String {
        switch store.typography.fontFamily {
        case .system, .inter: return "系统"
        case .serif, .sourceSerif4: return "衬线"
        case .monospace: return "等宽"
        }
    }

    private func stepFontSize(_ direction: CGFloat) -> () -> Void {
        { store.typography.fontSize = SettingsSliderRow.quantize(store.typography.fontSize + direction, in: TypographySettings.fontSizeRange, step: 1) }
    }

    private func stepLineSpacing(_ direction: CGFloat) -> () -> Void {
        { store.typography.lineSpacing = SettingsSliderRow.quantize(store.typography.lineSpacing + direction * 0.1, in: TypographySettings.lineSpacingRange, step: 0.1) }
    }

    private func stepParagraphSpacing(_ direction: CGFloat) -> () -> Void {
        { store.typography.paragraphSpacing = SettingsSliderRow.quantize(store.typography.paragraphSpacing + direction * 0.1, in: TypographySettings.paragraphSpacingRange, step: 0.1) }
    }

    private func stepPageMargin(_ direction: CGFloat) -> () -> Void {
        { store.typography.pageMargin = SettingsSliderRow.quantize(store.typography.pageMargin + direction, in: TypographySettings.pageMarginRange, step: 1) }
    }


    enum ChineseConversionDisableReason: Equatable { case nativeMode, formatUnsupported }

    private var chineseConversionDisableReason: ChineseConversionDisableReason? {
        Self.chineseConversionDisableReason(for: bookFormat)
    }

    static func chineseConversionDisableReason(for format: BookFormat?) -> ChineseConversionDisableReason? {
        switch format {
        case .txt, .md: return nil
        case .pdf: return .formatUnsupported
        case .epub, .azw3, nil: return .nativeMode
        }
    }

    private func updatePerBookSetting(_ enabled: Bool) {
        if enabled { savePerBookSnapshot() } else { deletePerBookOverride() }
    }

    private func loadPerBookState() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        isPerBookEnabled = PerBookSettingsStore.settings(for: key, baseURL: baseURL) != nil
    }

    private func savePerBookSnapshot() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        let override = PerBookSettingsOverride(
            fontSize: store.typography.fontSize,
            fontName: store.typography.fontFamily.rawValue,
            lineSpacing: store.typography.lineSpacing,
            letterSpacing: store.typography.cjkSpacing ? store.typography.fontSize * 0.05 : 0,
            paragraphSpacing: store.typography.paragraphSpacing,
            pageMargin: store.typography.pageMargin,
            characterSpacing: store.typography.characterSpacing,
            firstLineIndentCharacters: store.typography.firstLineIndentCharacters,
            themeName: store.effectiveTheme(for: colorScheme).rawValue
        )
        try? PerBookSettingsStore.save(override, for: key, baseURL: baseURL)
    }

    private func deletePerBookOverride() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        PerBookSettingsStore.delete(for: key, baseURL: baseURL)
        store.reconcileFromDefaults()
    }

    private func syncPerBookIfEnabled() {
        guard isPerBookEnabled else { return }
        savePerBookSnapshot()
    }

    private var previewFont: Font {
        let size = store.typography.fontSize
        switch store.typography.fontFamily {
        case .system: return .system(size: size)
        case .monospace: return .system(size: size, design: .monospaced)
        case .serif, .sourceSerif4, .inter:
            return Font(ReaderTypography.body(for: store.typography.fontFamily, size: size))
        }
    }
}

private struct SettingsGlassCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 10) { content }
            .padding(14)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}
