import PhotosUI
import SwiftUI

/// Reader appearance settings, arranged as Liquid Glass controls.
struct ReaderSettingsPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ReaderSettingsStore
    var bookFingerprintKey: String?
    var perBookBaseURL: URL?
    /// Authoritative format of the open book. The conversion gate needs it:
    /// EPUB/AZW3 render through engines that apply their own styling, so the
    /// picker stays disabled there.
    var bookFormat: BookFormat? = nil

    @State private var isPerBookEnabled = false
    /// Value the store was loaded with. The panel's own load writes
    /// `isPerBookEnabled`, and without this the `onChange` below would treat
    /// that read as a user action and rewrite the override on every open.
    @State private var loadedPerBookValue = false
    @State private var activePopover: SettingsPopover?
    /// Theme captured when the popover opens. A sheet is its own presentation
    /// context — it does not inherit this panel's `colorScheme` — so the card
    /// wash has to be handed in rather than resolved inside it.
    @State private var popoverTheme: ReaderPalette = .default

    /// `Identifiable.ID` must be `Hashable`; `Self` is only usable as the id
    /// when the enum says so itself.
    private enum SettingsPopover: Hashable, Identifiable {
        case pageTurn
        case fontFamily
        var id: Self { self }
    }

    private var sheetTheme: ReaderPalette { store.effectiveTheme(for: colorScheme) }

    var sheetChromeTitleForTesting: String? { ReaderSheetKind.display.designTitle }

    var body: some View {
        ReaderSheetChrome(theme: sheetTheme, title: ReaderSheetKind.display.designTitle, onClose: { dismiss() }) {
            ScrollView {
                // Everything below these rows — CJK tracking, the
                // simplified/traditional switch, the per-book toggle and the
                // preview — lives in the font-family popover. Rows run edge to
                // edge like the Contents / Notes lists (each row carries its own
                // 18pt inset); only the group is padded.
                VStack(spacing: 0) {
                    controlGrid
                }
                .padding(.vertical, 4)
            }
        }
        .onAppear {
            loadPerBookState()
            loadedPerBookValue = isPerBookEnabled
        }
        .onChange(of: store.typography.fontSize) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.lineSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.paragraphSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.pageMargin) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.characterSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.firstLineIndentCharacters) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.fontFamily) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.cjkSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.chineseConversion) { _, _ in syncPerBookIfEnabled() }
        // The card binds straight to `isPerBookEnabled`; creating or deleting
        // the per-book override happens here, where the loaded state lives.
        // A change that matches what was loaded is that load, not a tap.
        .onChange(of: isPerBookEnabled) { _, enabled in
            guard enabled != loadedPerBookValue else { return }
            loadedPerBookValue = enabled
            if enabled { savePerBookSnapshot() } else { deletePerBookOverride() }
        }
        .sheet(item: $activePopover) { popover in
            popoverSheet(popover)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerSettingsPanel")
    }

    // MARK: - Popovers

    /// The two popovers, built outside `body`.
    ///
    /// `body`'s modifier chain is already long; inlining both cards blew the
    /// type checker's budget ("unable to type-check this expression in
    /// reasonable time"). One @ViewBuilder function per branch keeps each
    /// expression small — the same split the reader containers use.
    @ViewBuilder
    private func popoverSheet(_ popover: SettingsPopover) -> some View {
        switch popover {
        case .pageTurn:
            PageTurnStyleCard(
                selection: pageTurnBinding,
                onSelect: { activePopover = nil },
                theme: popoverTheme
            )
            // Three rows plus the drag indicator; 340 left ~90pt of empty
            // page under the last row.
            .presentationDetents([.height(280)])
            .presentationDragIndicator(.visible)
        case .fontFamily:
            fontFamilySheet
        }
    }

    private var fontFamilySheet: some View {
        FontFamilyCard(
            selection: $store.typography.fontFamily,
            cjkSpacing: $store.typography.cjkSpacing,
            chineseConversion: $store.chineseConversion,
            chineseConversionEnabled: Self.chineseConversionDisableReason(for: bookFormat) == nil,
            isPerBookEnabled: $isPerBookEnabled,
            previewBackground: Color(store.readerBackgroundColor(for: colorScheme)),
            previewText: Color(store.readerTextColor(for: colorScheme)),
            theme: popoverTheme
        )
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Captures the panel's theme before presenting: a sheet has its own trait
    /// context, so the popover cannot resolve the reading palette itself.
    private func openPopover(_ popover: SettingsPopover) {
        popoverTheme = sheetTheme
        activePopover = popover
    }

    // MARK: - Typography controls

    /// The hairline between rows — the same rule the Contents and Notes sheets
    /// draw. Those panels are rows on the sheet's own glass with a 0.5pt
    /// divider and NO card fill; a per-card `glassEffect` here made the Display
    /// panel a grid of frosted tiles, which is the inconsistency that was
    /// reported. Matching their divisor, rather than inventing a third style,
    /// is what "same as Contents / Notes" means.
    private var rowSeparator: some View {
        Rectangle()
            .fill(Color(sheetTheme.ruleColor))
            .frame(height: 0.5)
    }

    /// Six setting rows, split in two: one expression of six generic row
    /// builders is more than the type checker will take (a long SwiftUI
    /// expression costs superlinear inference time).
    private var controlGrid: some View {
        VStack(spacing: 0) {
            numericRows
            rowSeparator
            navigationRows
        }
    }

    private var numericRows: some View {
        VStack(spacing: 0) {
            valueRow(
                title: "字号",
                key: "reader.setting.font.size",
                value: store.typography.fontSize,
                format: { String(format: "%.0f", $0) },
                decrement: stepFontSize(-1),
                increment: stepFontSize(1)
            ) {
                Image(systemName: "textformat.size")
            }
            rowSeparator
            valueRow(
                title: "行距",
                key: "reader.setting.line.spacing",
                value: store.typography.lineSpacing,
                format: { String(format: "%.1f", $0) },
                decrement: stepLineSpacing(-1),
                increment: stepLineSpacing(1)
            ) {
                Image(systemName: "line.3.horizontal")
            }
            rowSeparator
            valueRow(
                title: "段距",
                key: "reader.setting.paragraph.spacing",
                value: store.typography.paragraphSpacing,
                format: { String(format: "%.1f", $0) },
                decrement: stepParagraphSpacing(-1),
                increment: stepParagraphSpacing(1)
            ) {
                // A pilcrow is a typesetting mark, not copy: rendered verbatim
                // so it is never mistaken for translatable text.
                Text(verbatim: "¶")
            }
            rowSeparator
            valueRow(
                title: "页边距",
                key: "reader.setting.page.margin",
                value: store.typography.pageMargin,
                format: { String(format: "%.0f", $0) },
                decrement: stepPageMargin(-1),
                increment: stepPageMargin(1)
            ) {
                Image(systemName: "arrow.left.and.right")
            }
        }
    }

    private var navigationRows: some View {
        VStack(spacing: 0) {
            navigationRow(title: "字体", value: fontFamilyName) {
                Image(systemName: "textformat")
            } action: {
                openPopover(.fontFamily)
            }
            rowSeparator
            navigationRow(title: "翻页", value: pageTurnStyleName) {
                Image(systemName: "rectangle.on.rectangle")
            } action: {
                openPopover(.pageTurn)
            }
        }
    }

    private func valueRow<Icon: View>(
        title: String,
        key: String,
        value: CGFloat,
        format: @escaping (CGFloat) -> String,
        decrement: @escaping () -> Void,
        increment: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        HStack(spacing: 10) {
            icon()
                .font(.body)
                .foregroundStyle(Color(sheetTheme.subColor))
                .frame(width: 20)
            Text(title)
                .font(.body)
                .foregroundStyle(Color(sheetTheme.inkColor))
                .lineLimit(1)
                // The label yields before the stepper does: a squeezed title is
                // readable, a squeezed value is not.
                .layoutPriority(1)
            Spacer(minLength: 8)
            compactStepButton(label: "−", key: key, settingName: title, isIncrement: false, action: decrement)
            Text(format(value))
                .font(.body.monospacedDigit())
                .foregroundStyle(Color(sheetTheme.inkColor))
                .frame(width: 44, alignment: .center)
            compactStepButton(label: "+", key: key, settingName: title, isIncrement: true, action: increment)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 52)
    }

    private func navigationRow<Icon: View>(
        title: String,
        value: String,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon()
                    .font(.body)
                    .foregroundStyle(Color(sheetTheme.subColor))
                    .frame(width: 20)
                Text(title)
                    .font(.body)
                    .foregroundStyle(Color(sheetTheme.inkColor))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(value)
                    .font(.body)
                    .foregroundStyle(Color(sheetTheme.subColor))
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(sheetTheme.subColor))
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
            .glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// One stepper button. `key` gives it a stable identifier and a spoken
    /// name: four rows each carrying a bare "−" left VoiceOver — and any UI
    /// test — guessing which setting it belongs to.
    private func compactStepButton(
        label: String,
        key: String,
        settingName: String,
        isIncrement: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Circle()
                .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                .frame(width: 36, height: 36)
                .overlay {
                    Text(label)
                        .font(.system(size: 18))
                        .foregroundStyle(Color(sheetTheme.inkColor))
                }
                .glassEffect(.clear.interactive(), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("readerSetting.\(key).\(isIncrement ? "increment" : "decrement")")
        .accessibilityLabel(
            Text(String(format: L10n.text("reader.setting.stepper"), settingName, label))
        )
    }

    // MARK: - Per-book override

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
            firstLineIndentCharacters: store.typography.firstLineIndentCharacters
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

    private var pageTurnBinding: Binding<PageTurnStyle> {
        Binding(
            get: {
                // The layout alone decides scroll; the animation field is
                // meaningless while scrolling and must not override it.
                guard store.epubLayout == .paged else { return .scroll }
                return store.pageTurnAnimation == .curl ? .curl : .slide
            },
            set: { value in
                // Diagnosable: a tap that does not reach the store and a layout
                // that does not reach the reader look identical on screen.
                DiagLog.write("settings: page turn set \(String(describing: value)) from \(String(describing: store.epubLayout)) anim=\(String(describing: store.pageTurnAnimation))")
                switch value {
                case .curl, .slide:
                    store.epubLayout = .paged
                    if let animation = value.animation { store.pageTurnAnimation = animation }
                case .scroll:
                    store.epubLayout = .scroll
                }
                DiagLog.write("settings: page turn now layout=\(String(describing: store.epubLayout)) anim=\(String(describing: store.pageTurnAnimation))")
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

    static func chineseConversionDisableReason(for format: BookFormat?) -> ChineseConversionDisableReason? {
        switch format {
        case .txt, .md: return nil
        case .pdf: return .formatUnsupported
        case .epub, .azw3, nil: return .nativeMode
        }
    }

}
