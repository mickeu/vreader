// Purpose: Main settings sheet presented from the library toolbar.
// Re-skinned for feature #60 visual-identity v2 (WI-10): the design's
// `Sheet` chrome (`ReaderSheetChrome`) with a centred "Settings" title
// and a Done trailing slot, a paper surface, and the four design
// section groups (Cloud & Sync / AI / Reading / About).
//
// Feature #67 WI-4: mounts the design's profile-header card
// (`SettingsProfileCard`) as the first `Form` row, restyles the
// Cloud & Sync / Reading / About rows to the design's colored-icon
// `SettingsIconRow` (`SettingsRowPalette` data), and wires the Stats
// pill to post `Notification.Name.openReadingStatsRequested` —
// which the view itself observes to present `ReadingDashboardView`.
//
// Key decisions:
// - Presented as a sheet from the gear icon in the LibraryView nav bar.
// - The Library is not theme-switchable, so the sheet uses the `.paper`
//   theme — matching the design `SettingsSheet`'s `THEMES.paper`
//   default.
// - An inner `NavigationStack` is kept (with its root nav bar hidden)
//   so the row `NavigationLink`s still push their detail screens; the
//   `ReaderSheetChrome` title bar sits above it. Pushed detail screens
//   show their own nav bar for the back button.
// - The `Form` keeps every existing `NavigationLink` destination; the
//   AI group is the feature-#50 `AISettingsSection` composite (its
//   restyle ships in feature #67 WI-5).
// - The profile card is rendered as the FIRST row of the `Form`,
//   inside its own header-less `Section` with `.listRowBackground(.clear)`,
//   explicit insets, and a hidden separator — so it renders as the
//   design's free-standing 14pt-radius card above the grouped sections
//   while staying inside the single `Form` scroll region (no fixed
//   header / no `ScrollView` rewrite).
// - The header card's two numbers (`bookCount`, `monthReadingSeconds`)
//   come from `SettingsHeaderViewModel` (`@State`), loaded in a `.task`
//   from the optional `\.persistenceActor` Environment.
// - Stats hand-off: the card's `onOpenStats` posts a notification; the
//   view's own observer toggles `isShowingStats` and presents
//   `ReadingDashboardView` over a freshly-built
//   `ReadingDashboardViewModel(aggregator: ReadingStatsAggregator(...))`.
//   Posting + observing the same notification keeps the architecture-bus
//   contract intact while satisfying the design's "Settings → Stats"
//   entry-point.
// - AISettingsViewModel created once and owned by this view.
// - About section shows app version from Bundle.
//
// @coordinates-with: LibraryView.swift, ReaderSheetChrome.swift,
//   SheetSectionContract.swift, AISettingsSection.swift,
//   AISettingsViewModel.swift, ReplacementRulesView.swift,
//   BookSourceListView.swift, WebDAVSettingsView.swift,
//   HTTPTTSSettingsView.swift, SettingsProfileCard.swift,
//   SettingsHeaderViewModel.swift, SettingsRowStyle.swift,
//   SettingsRowPalette.swift, SettingsNotifications.swift,
//   ReadingDashboardView.swift, ReadingDashboardViewModel.swift,
//   ReadingStatsAggregator.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

import SwiftUI
import SwiftData

/// App settings screen presented as a sheet (feature #60 WI-10 re-skin,
/// feature #67 WI-4 profile card + row restyle).
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.persistenceActor) private var persistenceActor
    @Environment(\.modelContext) var modelContext

    @State private var viewModel = AISettingsViewModel()
    @State private var headerViewModel = SettingsHeaderViewModel()

    /// The Stats-dashboard sheet's state machine — owns the
    /// `isShowing` flag and the current `ReadingDashboardViewModel`.
    /// Production opens supply `makeProductionStatsViewModel()` as
    /// the per-open builder; tests substitute a stub builder.
    @State var statsPresenter = SettingsStatsPresenter()

    /// The version row opens the content-update sheet (content packs, not the
    /// app binary — that still needs a signed install).
    @State private var showContentUpdate = false

    /// Settings keeps the system's native Liquid Glass appearance. Text and
    /// controls therefore use semantic system colors rather than the reader's
    /// fixed light-paper palette, which would become dark ink on a dark Form.

    @Environment(\.colorScheme) private var colorScheme

    /// A semantic theme only for components that require a theme token. It
    /// follows the current system appearance, so its foreground tokens retain
    /// contrast on the native Form/Liquid Glass surface.
    private var theme: ReaderThemeV2 {
        colorScheme == .dark ? .dark : .paper
    }

    /// The resolved Settings theme exposed to the stats-sheet extension.
    var paperTheme: ReaderThemeV2 { theme }

    /// The section labels this view declares *directly*, in render
    /// order — exposed for the WI-10 composition test. The design
    /// `SettingsSheet` shows four groups; this sheet renders the
    /// Cloud & Sync / Reading / About groups itself and delegates the
    /// "AI" group to the established feature-#50 `AISettingsSection`
    /// composite.
    var sectionsForTesting: [String] {
        ["Cloud & Sync", "ui.reading", "ui.support"]
    }

    /// The `SettingsRowPalette` spec keys for each row this view
    /// directly renders, in render order — exposed for the feature #67
    /// WI-4 composition test. The AI group's keys (WI-5) are owned by
    /// `AISettingsSection.rowPaletteKeysForTesting`.
    var rowPaletteKeysForTesting: [String] {
        [
            SettingsRowPalette.webDAVBackup.paletteKey,
            SettingsRowPalette.bookSources.paletteKey,
            SettingsRowPalette.replacementRules.paletteKey,
            SettingsRowPalette.httpTTS.paletteKey,
            SettingsRowPalette.diagnostics.paletteKey,
            SettingsRowPalette.helpFeedback.paletteKey,
            SettingsRowPalette.version.paletteKey
        ]
    }

    /// The mounted profile card — exposed for the WI-4 composition test.
    /// Constructed lazily off `headerViewModel`'s observable state so
    /// the test reads the same shape the body renders.
    var profileCardForTesting: SettingsProfileCard {
        SettingsProfileCard(
            theme: theme,
            bookCount: headerViewModel.bookCount,
            monthReadingSeconds: headerViewModel.monthReadingSeconds,
            onOpenStats: statsHandoffActionForTesting
        )
    }

    /// The closure wired to the profile card's `onOpenStats` — posts
    /// `Notification.Name.openReadingStatsRequested` (no `userInfo`).
    /// Exposed for the WI-4 `SettingsViewStatsHandoffTests`.
    var statsHandoffActionForTesting: () -> Void {
        {
            NotificationCenter.default.post(
                name: .openReadingStatsRequested,
                object: nil
            )
        }
    }

    var body: some View {
        ReaderSheetChrome(
            theme: theme,
            title: ReaderSheetKind.appSettings.designTitle,
            onClose: { dismiss() },
            // Existing UI tests look for this identifier on the settings
            // sheet's close button.
            closeAccessibilityIdentifier: "settingsDoneButton"
        ) {
            settingsStack
        }

        .accessibilityIdentifier("settingsView")
        .task {
            await headerViewModel.load(persistence: persistenceActor)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openReadingStatsRequested)) { _ in
            statsPresenter.present(build: makeProductionStatsViewModel)
        }
        .sheet(isPresented: $showContentUpdate) {
            ContentUpdateSheet()
        }
        .sheet(
            isPresented: $statsPresenter.isShowing,
            onDismiss: {
                // Clear the VM on swipe-dismiss so the next open
                // allocates a fresh presenter. The Done button's
                // explicit `.dismiss()` path clears too, but `.sheet`'s
                // native swipe-down bypasses that closure — this
                // `onDismiss:` covers it.
                statsPresenter.handleSheetOnDismiss()
            }
        ) {
            statsSheetContent
        }
    }

    // MARK: - Settings body

    /// An inner `NavigationStack` so the row `NavigationLink`s still
    /// push. Its root nav bar is hidden — the `ReaderSheetChrome` title
    /// bar replaces it — but pushed detail screens keep their own nav
    /// bar so the back button works.
    private var settingsStack: some View {
        NavigationStack {
            // A plain scroll view, not a `Form`: a `List` row is a single hit
            // target, so every control inside one glass card (two language
            // options, or a toggle plus a link) shared one tap region and only
            // the first control ever responded. The cards keep the grouped
            // appearance; the rows inside them are now individually tappable.
            ScrollView {
                VStack(spacing: 18) {
                    profileCardSection
                    cloudAndSyncSection
                    languageSection
                    aiSection
                    readingSection
                    supportSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollContentBackground(.hidden)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            // Consent can be granted from the AI assistant's own sheet; re-read
            // it every time this page appears so the switch never shows the
            // answer from before that.
            .onAppear { viewModel.refreshConsentFromStore() }
        }
    }

    // MARK: - Profile card (feature #67 WI-4)

    /// The header-less section that renders the design's profile card
    /// as the first `Form` row. The card carries its own card
    /// background, so the list row background is hidden, the row
    /// separator is suppressed, and the row's insets are the design's
    /// 14pt edge.
    @ViewBuilder
    private var profileCardSection: some View {
        GlassSettingsSection {
            SettingsProfileCard(
                theme: theme,
                bookCount: headerViewModel.bookCount,
                monthReadingSeconds: headerViewModel.monthReadingSeconds,
                onOpenStats: statsHandoffActionForTesting
            )
            .glassSettingsRow()
        }
    }

    // MARK: - Cloud & Sync (design `SettingsSheet` group 1)

    /// Backup + content-source destinations — the design's "Cloud &
    /// Sync" group. (The design's OPDS-catalogs row routes through the
    /// Library nav bar, not this sheet, so it is not duplicated here.)
    @ViewBuilder
    private var cloudAndSyncSection: some View {
        GlassSettingsSection(title: L10n.text("settings.cloud.sync")) {
            NavigationLink {
                WebDAVSettingsView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.webDAVBackup.symbolName),
                    iconBackground: SettingsRowPalette.webDAVBackup.background.color,
                    title: L10n.text("settings.webdav.backup"),
                    showsChevron: false
                )
            }
            .accessibilityIdentifier("settingsWebDAV")
            .glassSettingsRow()

            NavigationLink {
                BookSourceListView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.bookSources.symbolName),
                    iconBackground: SettingsRowPalette.bookSources.background.color,
                    title: L10n.text("booksource.book.sources"),
                    showsChevron: false
                )
            }
            .accessibilityIdentifier("settingsBookSources")
            .glassSettingsRow()
        }
    }

    // MARK: - Language

    private var languageSection: some View {
        LanguageSettingsSection()
    }

    // MARK: - AI (design `SettingsSheet` group 2)

    private var aiSection: some View {
        AISettingsSection(viewModel: viewModel)
    }

    // MARK: - Reading (design `SettingsSheet` group 3)

    /// Reading-feature destinations — the design's "Reading" group.
    @ViewBuilder
    private var readingSection: some View {
        GlassSettingsSection(title: L10n.text("settings.reading")) {
            NavigationLink {
                ReplacementRulesView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.replacementRules.symbolName),
                    iconBackground: SettingsRowPalette.replacementRules.background.color,
                    title: L10n.text("settings.replacement.rules"),
                    showsChevron: false
                )
            }
            .accessibilityIdentifier("settings.replacement.rules")
            .glassSettingsRow()

            NavigationLink {
                HTTPTTSSettingsView()
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.httpTTS.symbolName),
                    iconBackground: SettingsRowPalette.httpTTS.background.color,
                    title: L10n.text("settings.http.tts"),
                    showsChevron: false
                )
            }
            .accessibilityIdentifier("settingsHTTPTTS")
            .glassSettingsRow()
        }
    }

    // MARK: - Support (design `DiagSupportGroup`, #1597 — feature #96 WI-2)

    /// The Support group at the bottom of the sheet. Per the committed #1597
    /// design (`design-notes/diagnostics-log-viewer.md`), the former "About"
    /// group is REGROUPED under "Support" with the new Diagnostics row first —
    /// so the scripted bug-report ask ("Settings → Diagnostics → tap share") is
    /// one direct row. The existing Help & Feedback + Version rows are retained
    /// (the design mock collapsed About to a single version row; this is a
    /// non-destructive superset). Pinned to `vreader-diagnostics.jsx`
    /// `DiagSupportGroup`.
    @ViewBuilder
    private var supportSection: some View {
        GlassSettingsSection(title: L10n.text("settings.support")) {
            NavigationLink {
                DiagnosticsLogView(theme: theme)
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.diagnostics.symbolName),
                    iconBackground: SettingsRowPalette.diagnostics.background.color,
                    title: L10n.text("settings.diagnostics"),
                    detail: L10n.text("settings.diagnostics.detail"),
                    showsChevron: false
                )
            }
            .accessibilityIdentifier("settings.diagnostics")
            .glassSettingsRow()

            Link(destination: Self.feedbackURL) {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.helpFeedback.symbolName),
                    iconBackground: SettingsRowPalette.helpFeedback.background.color,
                    title: L10n.text("ui.help.feedback"),
                    detail: L10n.text("settings.feedback.detail"),
                    showsChevron: true
                )
            }
            .accessibilityIdentifier("settingsHelpFeedback")
            .glassSettingsRow()

            // Tappable: the row is where a reader looks for "am I current".
            // It opens the content-pack check, which is what can be updated
            // without a new signed build.
            Button {
                showContentUpdate = true
            } label: {
                SettingsIconRow(
                    theme: theme,
                    icon: Image(systemName: SettingsRowPalette.version.symbolName),
                    iconBackground: SettingsRowPalette.version.background.color,
                    title: L10n.text("settings.version"),
                    trailingValue: Self.appVersion,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settingsVersion")
            .glassSettingsRow()
        }
    }

    // MARK: - Private

    /// Where the Help & Feedback row sends people: the project's public
    /// issue tracker, so a report lands somewhere the author actually reads.
    private static var feedbackURL: URL {
        URL(string: "https://github.com/mickeu/vreader/issues")!
    }

    private static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        guard !build.isEmpty, let number = Int(build) else { return version }
        // "Build 07" rather than a bare 8-digit stamp: the build number is a
        // short counter again, and two digits keep it aligned across releases.
        return "\(version) · Build \(String(format: "%02d", number))"
    }
}

