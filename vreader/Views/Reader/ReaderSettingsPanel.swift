// Purpose: Slide-up settings panel for reader theme and typography controls.
// Provides theme picker, font size slider, line spacing slider,
// font family picker, CJK spacing toggle, Chinese-conversion picker, and
// live-preview text.
// When paged layout is selected, shows page turn animation picker and auto page turn toggle.
//
// Re-skinned for feature #60 visual-identity v2 (WI-10): wrapped in the
// shared `ReaderSheetChrome` ("Display" title bar + theme-tinted
// surface) instead of a `NavigationStack`. The panel has no push
// destinations — every control is inline — so the design's `Sheet`
// title bar cleanly replaces the nav bar. Every existing section,
// control, binding, gate, `.onChange`, and the background-picker alert
// are preserved unchanged.
//
// Key decisions:
// - Presented as a sheet from the reader bottom chrome's Display button.
// - All changes apply immediately (no "save" button needed).
// - Preview text updates live as settings change.
// - Theme picker (feature #60 WI-11) shows all 5 `ReaderThemeV2`
//   themes (Paper / Sepia / Dark / OLED / Photo) as rounded-square
//   swatches per `vreader-panels.jsx`'s `ReaderSettingsSheet`.
// - Compact layout suitable for half-sheet presentation.
//
// @coordinates-with: ReaderSettingsStore.swift, ReaderContainerView.swift,
//   ReaderSheetChrome.swift, SheetSectionContract.swift, ReaderThemeV2.swift

import PhotosUI
import SwiftUI

/// Settings panel for reader appearance.
struct ReaderSettingsPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    /// Sheet dismissal — drives the `ReaderSheetChrome` close button
    /// (feature #60 WI-10). The system swipe-down dismiss still works
    /// too; this is the design `Sheet`'s explicit close affordance.
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ReaderSettingsStore
    /// Held as state so SwiftUI tracks the observable: reading the singleton
    /// directly in `body` subscribes to nothing and the row never refreshed.
    @State private var pagePositionRelay = PagePositionRelay.shared
    /// Fingerprint key for the currently open book (nil if no per-book support).
    var bookFingerprintKey: String?
    /// Base URL for per-book settings storage.
    var perBookBaseURL: URL?
    /// Capabilities of the current book's format. Used to gate settings whose
    /// effect depends on the active rendering path. When nil, the panel falls
    /// back to "available everywhere" — preserves backward compat for callers
    /// (and tests/previews) that don't supply the value.
    var formatCapabilities: FormatCapabilities? = nil
    /// The book's format identity. The Chinese-conversion gate is purely
    /// format-driven (feature #54 — TXT/MD have a native conversion path;
    /// EPUB/AZW3 do not yet; PDF never). When nil, that gate falls back to
    /// the conservative "disabled" default.
    var bookFormat: BookFormat? = nil
    /// Whether per-book settings are currently enabled for this book.
    @State private var isPerBookEnabled = false
    /// Photo picker state for theme background (feature #32).
    @State private var backgroundPickerItem: PhotosPickerItem?
    /// Bug #134: surface theme-background load/save/remove failures.
    @State private var backgroundErrorMessage: String?

    /// The design theme for the sheet chrome — the reader's current
    /// `ReaderThemeV2` so the Display sheet's surface tint follows the
    /// book's theme. (Feature #60 WI-11: `store.effectiveTheme` is now
    /// `ReaderThemeV2`, so no `asV2` projection is needed.)
    private var sheetTheme: ReaderThemeV2 { store.effectiveTheme(for: colorScheme) }

    /// Bug #285 / GH #1265: the panel's native `List` chrome (Section
    /// headers, `Toggle` / `Picker` / plain-`Text` labels, footers) was
    /// never theme-tinted — it stayed on the system `label` /
    /// `secondaryLabel` colours, which wash out against the fixed cream
    /// sheet surface in the light-family themes (worst in Sepia). The
    /// committed design `vreader-panels.jsx` colours every label from
    /// theme tokens (`SectionLabel` → `t.sub`; primary control labels →
    /// `t.ink`). This palette routes the native chrome through the
    /// active theme's tokens to restore that designed colouring.
    ///
    /// Exposed (not private) so `ReaderSettingsPanelContrastTests` can
    /// assert the resolved colours clear the project's two-bar WCAG
    /// convention over the panel surface — the same composition-test
    /// seam as `themePickerThemes`.
    struct ChromeLabelPalette {
        /// Primary row labels (Toggle / Picker / plain-Text) — the
        /// theme's `ink` token (design's primary control colour).
        let primary: UIColor
        /// Section headers + footer captions — the theme's `sub` token
        /// (design's `SectionLabel` / secondary colour).
        let secondary: UIColor
        /// Destructive-action label colour. The list-wide
        /// `.foregroundStyle(primary)` would otherwise repaint the
        /// destructive "Remove Background" button's system red in the
        /// theme ink (Gate-4 round-1 Medium). The design's `SettingsSheet`
        /// renders danger rows as `#c44` (`vreader-panels.jsx`:
        /// `danger ? '#c44' : t.ink`) — a documented design value that
        /// also clears 4.43:1 over the cream sheet (vs. ~3.35:1 for the
        /// system red it replaces). Theme-independent, matching the design.
        let destructive: UIColor

        init(theme: ReaderThemeV2) {
            self.primary = theme.inkColor
            self.secondary = theme.subColor
            // Design's danger colour `#c44` == `#cc4444`.
            self.destructive = UIColor(
                red: 0xcc / 255, green: 0x44 / 255, blue: 0x44 / 255, alpha: 1
            )
        }
    }

    /// The resolved chrome-label palette for the active sheet theme.
    private var chromePalette: ChromeLabelPalette {
        ChromeLabelPalette(theme: sheetTheme)
    }

    /// SwiftUI `Color` for primary native chrome labels (Toggle / Picker
    /// / plain-Text row labels).
    private var primaryLabelColor: Color { Color(chromePalette.primary) }
    /// SwiftUI `Color` for secondary native chrome (Section headers, footers).
    private var secondaryLabelColor: Color { Color(chromePalette.secondary) }
    /// SwiftUI `Color` for destructive-action labels — keeps the
    /// "Remove Background" affordance red despite the list-wide ink
    /// `.foregroundStyle` (Gate-4 round-1 Medium; design's `#c44`).
    private var destructiveLabelColor: Color { Color(chromePalette.destructive) }

    /// The re-skinned panel's `ReaderSheetChrome` title — exposed for
    /// the WI-10 composition test.
    var sheetChromeTitleForTesting: String? {
        ReaderSheetKind.display.designTitle
    }

    var body: some View {
        ReaderSheetChrome(
            theme: sheetTheme,
            title: ReaderSheetKind.display.designTitle,
            onClose: { dismiss() }
        ) {
            List {
                displaySectionList
            }
            .listStyle(.insetGrouped)
            // Liquid Glass: the grouped List keeps its native backdrop so
            // the system draws the panel's glass surface.
            // Bug #285 / GH #1265: tint the native List chrome from the
            // theme tokens (the design colours every label from
            // `vreader-panels.jsx`). The list-wide `.foregroundStyle`
            // sets primary row labels (Toggle / Picker / plain-Text) to
            // the `ink` token; Section headers and footers carry an
            // explicit `secondaryLabelColor` (`sub`) at their declaration
            // sites. `.tint` carries the theme accent onto the control
            // glyphs (Toggle knobs, selected segmented-Picker fill).
            .foregroundStyle(primaryLabelColor)
            .tint(Color(sheetTheme.accentColor))
            // OFF toggle tracks (and the segmented troughs below) use the
            // `controlTrack` token (Bug #298 / GH #1329): the accent `.tint`
            // only colors the ON / selected state, so the OFF surface fell
            // through to the near-invisible system `.systemFill`.
            .toggleStyle(ControlTrackToggleStyle(theme: sheetTheme))
        }
        .onAppear { loadPerBookState() }
        .onChange(of: store.typography.fontSize) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.lineSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.fontFamily) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.typography.cjkSpacing) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.theme) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: store.chineseConversion) { _, _ in syncPerBookIfEnabled() }
        .onChange(of: backgroundPickerItem) { _, newItem in
            // Bug #134: surface failures instead of silently swallowing.
            guard let item = newItem else { return }
            Task {
                let data: Data
                do {
                    guard let loaded = try await item.loadTransferable(type: Data.self) else {
                        backgroundErrorMessage = L10n.text("reader.selected.image.no.data")
                        backgroundPickerItem = nil
                        return
                    }
                    data = loaded
                } catch {
                    backgroundErrorMessage = L10n.text("error.image.load")
                    backgroundPickerItem = nil
                    return
                }
                guard let image = UIImage(data: data) else {
                    backgroundErrorMessage = L10n.text("error.image.decode")
                    backgroundPickerItem = nil
                    return
                }
                do {
                    try ThemeBackgroundStore.saveBackground(image, for: store.effectiveTheme(for: colorScheme).rawValue)
                    store.useCustomBackground = true
                    // Feature #60 WI-12 (#795): signal cached readers
                    // (EPUB `data:` URL, ThemeBackgroundView) to re-read
                    // the file — `theme` / `useCustomBackground` are
                    // unchanged on a re-pick, so they need this nudge.
                    store.customBackgroundRevision += 1
                } catch {
                    backgroundErrorMessage = L10n.text("error.background.save")
                }
                backgroundPickerItem = nil
            }
        }
        .alert(L10n.text("ui.background"),
            isPresented: .init(
                get: { backgroundErrorMessage != nil },
                set: { if !$0 { backgroundErrorMessage = nil } }
            )
        ) {
            Button(L10n.text("ui.ok")) { backgroundErrorMessage = nil }
        } message: {
            Text(backgroundErrorMessage ?? "")
        }
        // Bug #209 / GH #804: `.accessibilityElement(children: .contain)`
        // makes the panel one container element so the identifier names
        // that single element (resolvable as `app.otherElements`) instead
        // of propagating onto — and duplicating across — the panel's
        // title, Close button, and settings list.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerSettingsPanel")
    }

    // MARK: - Theme

    /// The themes the picker offers — Feature #60 WI-11: all 5
    /// `ReaderThemeV2` cases (Paper / Sepia / Dark / OLED / Photo), in
    /// the design bundle's `THEMES` declaration order. Exposed
    /// `static` for the WI-11 composition-contract test.
    static var themePickerThemes: [ReaderThemeV2] { ReaderThemeV2.allCases }

    /// Human label for a theme swatch caption — matches the design
    /// bundle's `name` field (`vreader-themes.jsx`).
    static func themeDisplayName(_ theme: ReaderThemeV2) -> String {
        switch theme {
        case .paper: return L10n.text("reader.paper")
        case .sepia: return L10n.text("reader.sepia")
        case .dark:  return L10n.text("reader.dark")
        case .oled:  return L10n.text("reader.oled")
        case .photo: return L10n.text("reader.photo")
        }
    }

    /// The Display sheet's section list. Extracted from the `List` builder so
    /// the 15-section tuple type is erased behind `some View`: inlining the
    /// builder plus the `.foregroundStyle` / `.tint` / `.toggleStyle` modifier
    /// chain on the `List` exceeded the Swift type-checker's single-expression
    /// budget ("unable to type-check in reasonable time").
    @ViewBuilder
    private var displaySectionList: some View {
        // 阅读页跟随系统深浅色（原生模式），不再提供手动主题 / 自定义背景。
        epubLayoutSection
        if store.epubLayout == .paged {
            pageTurnAnimationSection
            pagePositionSection
            // Bug #156 / GH #456: only render the Auto Page Turn toggle for
            // formats whose reader host actually wires `AutoPageTurner`. Today
            // that's TXT and MD only — EPUB / PDF / AZW3 / MOBI / Unified hosts
            // don't observe `store.autoPageTurn`, so the toggle would silently
            // no-op for those formats. Defaulting to "show" when capabilities
            // aren't supplied keeps tests/previews/legacy callers working.
            if formatCapabilities?.contains(.autoPageTurn) ?? true {
                autoPageTurnSection
            }
        }
        fontSizeSection
        lineSpacingSection
        fontFamilySection
        cjkSection
        chineseConversionSection
        if bookFingerprintKey != nil { perBookSection }
        previewSection
    }

    // MARK: - Slider step buttons (glass +/-)

    private func stepFontSize(_ direction: CGFloat) -> () -> Void {
        { store.typography.fontSize = SettingsSliderRow.quantize(
            store.typography.fontSize + direction, in: TypographySettings.fontSizeRange, step: 1) }
    }

    private func stepLineSpacing(_ direction: CGFloat) -> () -> Void {
        { store.typography.lineSpacing = SettingsSliderRow.quantize(
            store.typography.lineSpacing + direction * 0.1, in: TypographySettings.lineSpacingRange, step: 0.1) }
    }

    /// A Section header tinted with the theme's `sub` token (Bug #285 /
    /// GH #1265 — matches the design's `SectionLabel` = `t.sub`). Section
    /// header `Text` ignores the list-wide `.foregroundStyle`, so the
    /// colour is applied explicitly here.
    @ViewBuilder
    private func sectionHeader(_ title: String) -> some View {
        Text(title).foregroundStyle(secondaryLabelColor)
    }

    /// A Section footer caption tinted with the theme's `sub` token
    /// (Bug #285). Footers are secondary text per the design.
    @ViewBuilder
    private func sectionFooter(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(secondaryLabelColor)
    }

    // MARK: - EPUB Layout

    @ViewBuilder
    private var epubLayoutSection: some View {
        Section {
            ThemedSegmentedPicker(
                options: [(L10n.text("reader.epub.scroll"), EPUBLayoutPreference.scroll),
                          (L10n.text("reader.epub.paged"), EPUBLayoutPreference.paged)],
                // Same reason as the page-turn picker: write through to
                // UserDefaults explicitly, because the store's `didSet` is not
                // reliable under @Observable.
                selection: Binding(
                    get: { store.epubLayout },
                    set: { newValue in
                        store.epubLayout = newValue
                        UserDefaults.standard.set(
                            newValue.rawValue,
                            forKey: ReaderSettingsStore.epubLayoutKey
                        )
                    }
                ),
                theme: sheetTheme,
                accessibilityLabel: L10n.text("reader.epub.layout")
            )
        } footer: {
            sectionFooter(L10n.text("ui.scroll.uses.continuous.vertical.scrolling.paged.uses.horizon"))
        }
    }

    // MARK: - Page Turn Animation (B11)

    @ViewBuilder
    /// Page position, shown in the settings card instead of the bottom bar.
    @ViewBuilder
    private var pagePositionSection: some View {
        if let position = pagePositionRelay.text,
           pagePositionRelay.bookKey == bookFingerprintKey {
            GlassSettingsSection(title: L10n.text("reader.settings.page.position")) {
                HStack {
                    Text(L10n.text("reader.settings.page.position"))
                        .font(.subheadline)
                    Spacer()
                    Text(position)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var pageTurnAnimationSection: some View {
        Section {
            ThemedSegmentedPicker(
                options: [(L10n.text("reader.animation.slide"), PageTurnAnimation.slide),
                          (L10n.text("reader.animation.curl"), PageTurnAnimation.curl)],
                // Written to UserDefaults explicitly. The store's own `didSet`
                // never fired reliably under the @Observable macro, so the
                // choice stayed in memory for one session and every later read
                // came back as the default — which is why "仿真" behaved like
                // "平移" no matter what the reader picked.
                selection: Binding(
                    get: { store.pageTurnAnimation },
                    set: { newValue in
                        store.pageTurnAnimation = newValue
                        UserDefaults.standard.set(
                            newValue.rawValue,
                            forKey: ReaderSettingsStore.pageTurnAnimationKey
                        )
                    }
                ),
                theme: sheetTheme,
                accessibilityLabel: L10n.text("reader.animation.a11y")
            )
        }
    }

    // MARK: - Auto Page Turn (B10)

    @ViewBuilder
    private var autoPageTurnSection: some View {
        Section {
            Toggle(L10n.text("reader.auto.page.turn"), isOn: $store.autoPageTurn)
                .accessibilityLabel(Text(L10n.text("reader.auto.page.turn.f462a")))
                .accessibilityIdentifier("autoPageTurnToggle")

            if store.autoPageTurn {
                HStack {
                    Text(L10n.text("reader.interval"))
                    Spacer()
                    Slider(
                        value: $store.autoPageTurnInterval,
                        in: 1...60,
                        step: 1
                    )
                    .frame(maxWidth: 160)
                    .accessibilityLabel(Text(L10n.text("reader.auto.page.turn.interval")))
                    .accessibilityIdentifier("autoPageTurnIntervalSlider")
                    Text(String(format: L10n.text("reader.int.store.autopageturninterval.s", comment: ""), String(Int(store.autoPageTurnInterval))))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(secondaryLabelColor)
                        .frame(width: 32)
                }
            }
        } footer: {
            sectionFooter(L10n.text("ui.automatically.turn.pages.at.the.set.interval.pauses.on.user."))
        }
    }

    // MARK: - Font Size

    /// Feature #66 WI-1: the design's custom accent-track `SettingsSliderRow`
    /// (`vreader-panels.jsx` `SliderRow`) replaces the native `Slider`.
    @ViewBuilder
    private var fontSizeSection: some View {
        Section {
            HStack(spacing: 10) {
                GlassStepButton(systemImage: "minus", action: stepFontSize(-1))
                SettingsSliderRow(
                    value: Binding(
                        get: { store.typography.fontSize },
                        set: { store.typography.fontSize = $0 }
                    ),
                    range: TypographySettings.fontSizeRange,
                    step: 1,
                    leading: .text("Aa", size: 12),
                    trailing: .text("Aa", size: 22),
                    accessibilityLabel: L10n.text("ui.font.size"),
                    theme: sheetTheme
                )
                GlassStepButton(systemImage: "plus", action: stepFontSize(1))
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            sectionHeader(L10n.text("ui.font.size"))
        }
    }

    // MARK: - Line Spacing

    /// Feature #66 WI-1: `SettingsSliderRow` replaces the native `Slider`.
    /// The design's `lines-tight` / `lines-loose` SVG pictograms map to
    /// the closest stable SF Symbols (dense block vs three spaced lines).
    @ViewBuilder
    private var lineSpacingSection: some View {
        Section {
            HStack(spacing: 10) {
                GlassStepButton(systemImage: "minus", action: stepLineSpacing(-1))
                SettingsSliderRow(
                    value: Binding(
                        get: { store.typography.lineSpacing },
                        set: { store.typography.lineSpacing = $0 }
                    ),
                    range: TypographySettings.lineSpacingRange,
                    step: 0.1,
                    leading: .symbol("text.justify"),
                    trailing: .symbol("line.3.horizontal"),
                    accessibilityLabel: L10n.text("ui.line.spacing"),
                    theme: sheetTheme
                )
                GlassStepButton(systemImage: "plus", action: stepLineSpacing(1))
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            sectionHeader(L10n.text("ui.line.spacing"))
        }
    }

    // MARK: - Font Family

    /// Feature #66 WI-2: the design's `TypefacePillToggle`
    /// (`vreader-panels.jsx` "Font" pill) replaces the native segmented
    /// `Picker`. Behavior-preserving re-skin — it presents the same three
    /// `ReaderFontFamily` options this picker offered (System / Serif /
    /// Monospace), not the design's 2-option reduction (plan §2).
    @ViewBuilder
    private var fontFamilySection: some View {
        Section {
            TypefacePillToggle(
                selection: $store.typography.fontFamily,
                accessibilityLabel: L10n.text("ui.font"),
                theme: sheetTheme
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            sectionHeader(L10n.text("ui.font"))
        }
    }

    // MARK: - CJK Spacing

    @ViewBuilder
    private var cjkSection: some View {
        Section {
            Toggle(L10n.text("reader.cjk.character.spacing"), isOn: $store.typography.cjkSpacing)
                .accessibilityLabel(Text(L10n.text("reader.cjk.character.spacing.f76bb")))
        } footer: {
            sectionFooter(L10n.text("ui.adds.extra.spacing.between.cjk.characters.for.improved.reada"))
        }
    }

    // MARK: - Chinese Conversion (E04)

    /// Why the picker is disabled, used to pick the right footer/hint copy.
    /// Returns nil when the picker is enabled.
    /// Internal (not private) so `ReaderSettingsPanelChineseConversionGateTests` can test directly.
    enum ChineseConversionDisableReason: Equatable {
        case nativeMode        // EPUB/AZW3 — no native conversion path yet (#54 Phase D)
        case formatUnsupported // format never supports conversion (PDF)
    }
    private var chineseConversionDisableReason: ChineseConversionDisableReason? {
        Self.chineseConversionDisableReason(for: bookFormat)
    }

    /// Testable static helper — the Chinese-conversion picker gate.
    ///
    /// Purely format-driven (feature #54 retired the Native/Unified toggle, so
    /// the gate no longer depends on a reading mode):
    /// - **TXT / MD** → `nil` (enabled). Both apply `SimpTradTransform` natively
    ///   before `TXTAttributedStringBuilder` / `MDFileLoader` parse.
    /// - **EPUB / AZW3** → `.nativeMode`. These are JS-rendered and have no
    ///   native conversion path yet — feature #54 Phase D wires one.
    /// - **PDF** → `.formatUnsupported`. No text-transform path at all.
    /// - **nil / unknown format** → `.nativeMode` (conservative — no proven
    ///   native conversion path).
    ///
    /// - Important: `SimpTradTransform` (Hans-Hant ICU) produces 1:1 UTF-16
    ///   mappings for BMP CJK characters, so reading-position and highlight
    ///   offsets saved in source-text coordinates remain valid in the
    ///   transformed display text.
    static func chineseConversionDisableReason(
        for format: BookFormat?
    ) -> ChineseConversionDisableReason? {
        switch format {
        case .txt, .md:
            return nil
        case .pdf:
            return .formatUnsupported
        case .epub, .azw3, nil:
            return .nativeMode
        }
    }

    @ViewBuilder
    private var chineseConversionSection: some View {
        Section {
            ThemedSegmentedPicker(
                options: [(L10n.text("reader.conversion.none"), ChineseConversionDirection.none),
                          (L10n.text("reader.conversion.simp.to.trad"), ChineseConversionDirection.simpToTrad),
                          (L10n.text("reader.conversion.trad.to.simp"), ChineseConversionDirection.tradToSimp)],
                selection: $store.chineseConversion,
                theme: sheetTheme,
                accessibilityLabel: L10n.text("reader.chinese.text.conversion"),
                accessibilityIdentifier: "chineseTextPicker"
            )
            .disabled(chineseConversionDisableReason != nil)
            .accessibilityHint(chineseConversionAccessibilityHint)
        } footer: {
            chineseConversionFooter
        }
    }

    private var chineseConversionAccessibilityHint: String {
        switch chineseConversionDisableReason {
        case nil:
            return L10n.text("reader.choose.conversion.direction.between.simplified.a")
        case .nativeMode:
            return L10n.text("reader.disabled.chinese.conversion.is.not.yet.available")
        case .formatUnsupported:
            return L10n.text("reader.disabled.this.book.s.format.does.not.support.tex")
        }
    }

    @ViewBuilder
    private var chineseConversionFooter: some View {
        switch chineseConversionDisableReason {
        case nil:
            sectionFooter(L10n.text("ui.convert.chinese.text.between.simplified.and.traditional.scri"))
        case .nativeMode:
            sectionFooter(L10n.text("ui.chinese.text.conversion.is.not.yet.available.for.this.book.s"))
        case .formatUnsupported:
            sectionFooter(L10n.text("ui.not.supported.for.this.book.s.format"))
        }
    }

    // MARK: - Per-Book Settings (A05)

    @ViewBuilder
    private var perBookSection: some View {
        Section {
            Toggle(L10n.text("reader.custom.settings.for.this.book"), isOn: $isPerBookEnabled)
                .accessibilityLabel(Text(L10n.text("reader.custom.settings.for.this.book")))
                .onChange(of: isPerBookEnabled) { _, newValue in
                    if newValue { savePerBookSnapshot() } else { deletePerBookOverride() }
                }
        } footer: {
            sectionFooter(isPerBookEnabled
                ? L10n.text("reader.font.spacing.and.theme.changes.apply.only.to.thi")
                : L10n.text("reader.all.books.share.same.settings"))
        }
    }

    private func loadPerBookState() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        isPerBookEnabled = PerBookSettingsStore.settings(for: key, baseURL: baseURL) != nil
    }

    private func savePerBookSnapshot() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        // `readingMode` is intentionally omitted (feature #54 removed the
        // picker); the `PerBookSettingsOverride.readingMode` field is
        // removed entirely in WI-5.
        let override = PerBookSettingsOverride(
            fontSize: store.typography.fontSize,
            fontName: store.typography.fontFamily.rawValue,
            lineSpacing: store.typography.lineSpacing,
            letterSpacing: store.typography.cjkSpacing ? store.typography.fontSize * 0.05 : 0,
            themeName: store.effectiveTheme(for: colorScheme).rawValue
        )
        try? PerBookSettingsStore.save(override, for: key, baseURL: baseURL)
    }

    private func deletePerBookOverride() {
        guard let key = bookFingerprintKey, let baseURL = perBookBaseURL else { return }
        PerBookSettingsStore.delete(for: key, baseURL: baseURL)
        // Bug #147: re-resolve from globals so the live reader reflects
        // the new state immediately. Without this, the live store keeps
        // whatever values were applied while the override was active
        // until the user closes and reopens the reader.
        store.reconcileFromDefaults()
    }

    private func syncPerBookIfEnabled() {
        guard isPerBookEnabled else { return }
        savePerBookSnapshot()
    }

    // MARK: - Preview

    @ViewBuilder
    private var previewSection: some View {
        Section {
            Text(previewText)
                .font(previewFont)
                .tracking(store.cjkLetterSpacing)
                .lineSpacing(store.lineSpacingPoints)
                .foregroundStyle(Color(store.uiTextColor))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(store.uiBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } header: {
            sectionHeader(L10n.text("ui.preview"))
        }
    }

    private var previewText: String {
        if store.typography.cjkSpacing {
            return "The quick brown fox jumps over the lazy dog.\n\u{6587}\u{5B57}\u{306E}\u{8868}\u{793A}\u{30B5}\u{30F3}\u{30D7}\u{30EB}\u{3067}\u{3059}\u{3002}"
        }
        return L10n.text("reader.the.quick.brown.fox.jumps.over.the.lazy.dog.typo")
    }

    /// SwiftUI Font preview for the settings panel's typography preview.
    /// Per Feature #60 WI-1, resolves via `ReaderTypography.body(...)` for
    /// non-system cases so the dormant `.sourceSerif4` and `.inter`
    /// families show the correct fallback face (Georgia / system sans)
    /// until WI-1b bundles the binaries.
    private var previewFont: Font {
        let size = store.typography.fontSize
        switch store.typography.fontFamily {
        case .system:
            return .system(size: size)
        case .monospace:
            return .system(size: size, design: .monospaced)
        case .serif, .sourceSerif4, .inter:
            return Font(ReaderTypography.body(
                for: store.typography.fontFamily, size: size
            ))
        }
    }
}

/// A glass circular step button (+/-) for slider rows.
struct GlassStepButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .buttonStyle(.plain)
    }
}
