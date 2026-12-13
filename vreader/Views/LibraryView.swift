// Purpose: Main library view displaying the user's book collection,
// re-skinned for feature #60 visual identity v2 (WI-9 — container pass).
//
// The container shell is the system's own: a native navigation bar with
// a four-item toolbar, a `{N} books · {M} reading` counts line, a
// toggleable search bar, filter chips, a "Continue reading" rail, and
// the grid/list body.
//
// Behavior is preserved verbatim across the re-skin — feature #47
// lazy-download row taps, OPDS catalogs, AI chat, collections, the
// context menu, cover picker, pull-to-refresh, swipe-to-delete, the
// empty state, and every bug-fix `.onReceive` observer still work.
//
// Key decisions:
// - Liquid Glass: the system `.navigationBar` is the chrome
//   (`libraryToolbar`). The designed-pill shell and its painted
//   backdrop were removed so every bar, card and sheet is drawn by iOS.
// - Search / filter derivations live in `LibraryContainerModel` (a
//   pure value type) so they are unit-testable without a render.
// - The sheet / alert / importer chain and the notification-observer
//   chain are extracted into `LibraryViewSheets` / `LibraryViewObservers`
//   view modifiers — the body would otherwise exceed the Swift
//   type-checker's complexity ceiling.
//
// @coordinates-with: LibraryViewModel.swift, BookCardView.swift, BookRowView.swift,
//   LibrarySearchBar.swift, LibraryFilterChips.swift,
//   ContinueReadingRail.swift, LibraryContainerModel.swift,
//   LibraryViewSheets.swift, LibraryViewObservers.swift,
//   ReaderContainerView.swift

import SwiftUI
import SwiftData
import OSLog

private let log = Logger(subsystem: "com.vreader.app", category: "LibraryView")
import UniformTypeIdentifiers

/// Main library view for the book collection.
struct LibraryView: View {
    // NOTE: several `@State` / `@Environment` members below are
    // `internal` (no `private`) rather than `private` so the
    // `LibraryView+Body.swift` extension file (grid / list / context
    // menu) can read them. This mirrors `ReaderContainerView`'s split
    // with `ReaderContainerView+Sheets.swift`.
    @Environment(\.modelContext) var modelContext
    @Environment(\.remoteBooksUnavailable) private var remoteBooksUnavailable
    @Environment(\.containerMode) private var containerMode
    @State var viewModel: LibraryViewModel
    @State var bookToDelete: LibraryBookItem?
    /// The sole SwiftUI sheet route for Library. Keeping one presentation
    /// host avoids iOS 27 dropping sheets when modifiers are stacked.
    @State var activeSheet: LibrarySheetRoute?
    @State var isShowingImporter = false
    /// Bug #93: cache the general-chat VM across sheet open/close cycles
    /// so multi-turn history is preserved when the user dismisses and
    /// re-opens the chat. Created lazily on first sheet open and reused
    /// for the rest of the LibraryView's lifetime.
    @State private var generalChatVM: AIChatViewModel?
    @State private var activeFilter: LibraryFilter = .allBooks
    /// Feature #60 WI-9: raw search text. Empty unless the search bar
    /// is open and the user has typed. `LibraryContainerModel` trims it.
    @State private var searchQuery: String = ""
    @State private var libraryTXTSearchViewModel = LibraryTXTSearchViewModel()
    /// The in-flight index open for the current query; the generation it
    /// belongs to lives in the view model.
    @State private var libraryTXTSearchPreparation: Task<Void, Never>?
    /// Feature #60 WI-9: whether the toggleable search bar is shown.
    @State private var isSearchVisible: Bool = false
    @State var collectionRecords: [CollectionRecord] = []
    @State private var allTags: [String] = []
    @State private var allSeries: [String] = []
    /// Fingerprint keys of books with new chapters detected by UpdateChecker (D07a).
    @State private var booksWithUpdates: Set<String> = []
    /// Owns the custom-cover PhotosPicker flow (feature #61 WI-2): the
    /// picker state plus a coverVersion counter the card / row / rail
    /// views observe. Not `private` — `LibraryView+Body.swift` reads it.
    @State var coverPickCoordinator = CoverPickCoordinator()
    /// Coalesces successful Files / Share Sheet imports into one visible confirmation.
    @State var importFeedback = LibraryImportFeedback()
    @State private var isShowingImportFeedback = false
    /// Feature #56 WI-14 — per-book translate-entire-book progress
    /// snapshots mirrored from `BookTranslationCoordinator.shared` via
    /// `.readerBookTranslationProgressDidChange`. Drives the optional
    /// `LibraryCardTranslateBadge` overlay on each `BookCardView`.
    /// Cards without an entry render with the default `.idle` progress
    /// (badge hidden) so existing rows stay visually identical for
    /// books that haven't been translated.
    @State var translationProgressByBook: [String: BookTranslationProgress] = [:]
    /// Tracks NavigationStack path so the library chrome can hide during push transitions.
    @State private var navigationPath = NavigationPath()
    /// This query must remain valid even when the migration-recovery store is
    /// fresh: SchemaV12 includes RemoteBook, so SwiftData creates an empty
    /// entity table and the query returns an empty array.
    @Query private var remoteShelfBooks: [RemoteBook]
    /// Set before appending to navigationPath so the chrome hides before the push animation starts (bug #72).
    @State private var isPushingReader = false
    /// "Clean up missing files" confirmation (empty-shell shelf rows left by
    /// an uninstall/reinstall). Count is captured when the dialog opens so
    /// the copy stays stable while the sweep runs.
    @State private var isConfirmingMissingCleanup = false
    @State private var missingCleanupCount = 0
    let syncMonitor: SyncStatusMonitor?

    init(viewModel: LibraryViewModel, syncMonitor: SyncStatusMonitor? = nil) {
        _viewModel = State(initialValue: viewModel)
        self.syncMonitor = syncMonitor
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if viewModel.isInitialLoad {
                    ProgressView()
                        .controlSize(.large)
                        .accessibilityIdentifier("libraryLoadingIndicator")
                } else {
                    libraryContent
                }
            }
            // Liquid Glass: no painted shell and no custom nav bar — the
            // system draws the toolbar glass over the library content.
            .navigationTitle(Text(L10n.text("app.library")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { libraryToolbar }
            .confirmationDialog(
                L10n.text("library.clean.up.missing.title"),
                isPresented: $isConfirmingMissingCleanup,
                titleVisibility: .visible
            ) {
                Button(L10n.text("library.clean.up.missing.confirm"), role: .destructive) {
                    _ = Task { @MainActor in
                        let count = await viewModel.deleteMissingFileBooks()
                        if count > 0 {
                            viewModel.setError(String(
                                format: L10n.text("library.clean.up.missing.done"), count))
                        }
                    }
                }
                Button(L10n.text("backup.cancel"), role: .cancel) {}
            } message: {
                Text(String(
                    format: L10n.text("library.clean.up.missing.count"), missingCleanupCount))
            }
            .navigationDestination(for: LibraryBookItem.self) { book in
                ReaderContainerView(book: book)
            }
            .navigationDestination(for: RemoteBook.self) { remoteBook in
                RemoteShelfReaderEntryView(remoteBook: remoteBook)
            }
            .refreshable {
                await viewModel.refresh()
                await checkForBookSourceUpdates()
            }
            .task {
                viewModel.modelContainer = modelContext.container
                await viewModel.loadBooks()
                // Load collections eagerly for the chip row + context
                // menu "Add to Collection" (bug #85; feature #60 WI-9).
                let persistence = PersistenceActor(modelContainer: modelContext.container)
                collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
            }
            .onChange(of: navigationPath) { _, newPath in
                // A warm running while the reader opens competes with it for
                // the main actor; the books it would fill are not on screen
                // any more.
                if !newPath.isEmpty { BookPrewarmer.cancelAll() }
                // Reset chrome visibility when returning from reader (bug #72)
                if newPath.isEmpty { isPushingReader = false }
                // Opening a book leaves the library behind the reader, so the
                // scan keeps running: stopping it there would hand back a
                // result set silently missing its tail. Coming back to the
                // root re-runs the query when the previous pass was cut short,
                // so the results on screen are always the whole library's.
                if newPath.isEmpty,
                   !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   !libraryTXTSearchViewModel.hasCompleted {
                    startLibraryTXTSearch(searchQuery)
                }
            }
            .onChange(of: viewModel.isEmpty) { _, isEmpty in
                // When the last book is removed, the Search pill is
                // dropped from the nav bar — clear any open search so
                // a re-import in the same session doesn't return with
                // the search bar unexpectedly expanded (Gate 4 round 2).
                if isEmpty {
                    isSearchVisible = false
                    searchQuery = ""
                    libraryTXTSearchViewModel.cancel()
                }
            }
            .onChange(of: searchQuery) { _, query in
                startLibraryTXTSearch(query)
            }
            .onReceive(NotificationCenter.default.publisher(
                for: .readerBookTranslationProgressDidChange)) { notification in
                // Feature #56 WI-14 — mirror translate-entire-book
                // progress so each library card's
                // `LibraryCardTranslateBadge` overlay reflects the live
                // job state. Filter by `fingerprintKey`; a notification
                // missing the key (defensive) is ignored.
                guard let key = notification.userInfo?["fingerprintKey"] as? String,
                      let completed = notification.userInfo?["completed"] as? Int,
                      let total = notification.userInfo?["total"] as? Int,
                      let phaseRaw = notification.userInfo?["phase"] as? String,
                      let phase = BookTranslationProgress.Phase(rawValue: phaseRaw)
                else { return }
                translationProgressByBook[key] = BookTranslationProgress(
                    phase: phase, completed: completed, total: total)
            }
            .modifier(LibraryViewObservers(
                viewModel: viewModel,
                activeSheet: $activeSheet,
                isPushingReader: $isPushingReader,
                navigationPath: $navigationPath,
                importFeedback: importFeedback,
                isShowingImportFeedback: $isShowingImportFeedback
            ))
            .modifier(LibraryViewSheets(
                viewModel: viewModel,
                bookToDelete: $bookToDelete,
                activeSheet: $activeSheet,
                isShowingImporter: $isShowingImporter,
                activeFilter: $activeFilter,
                collectionRecords: $collectionRecords,
                allTags: $allTags,
                allSeries: $allSeries,
                coverPickCoordinator: coverPickCoordinator,
                resolvedGeneralChatVM: resolvedGeneralChatVM
            ))
            .background(LibraryImportPresenter(isPresented: $isShowingImporter, viewModel: viewModel))
        }
    }

    // MARK: - Constants

    static let importableTypes: [UTType] = {
        var types: [UTType] = [.epub, .pdf, .plainText]
        if let md = UTType("net.daringfireball.markdown") {
            types.append(md)
        }
        // Kindle types are declared in Info.plist by project.yml.
        if let azw3 = UTType("com.amazon.azw3") {
            types.append(azw3)
        }
        if let mobi = UTType("com.amazon.mobi-pocket") {
            types.append(mobi)
        }
        // Accept generic data so document providers that do not surface the
        // custom UTI still allow .azw3/.mobi/.azw/.prc to reach the importer.
        types.append(.data)
        return types
    }()

    // MARK: - Container composition (feature #60 WI-9)

    /// The re-skinned container shell — nav bar, title, subtitle,
    /// optional search bar, filter chips, then the scrollable region
    /// holding the optional Continue-reading rail + the grid/list body.
    ///
    /// The nav bar + title stay mounted for the empty-library state so
    /// the user keeps access to Settings / OPDS / Collections / AI /
    /// Import (the pre-#60 toolbar stayed visible when empty too). The
    /// search bar and filter chips are suppressed when empty — there is
    /// nothing to search or filter — but the empty-state CTA replaces
    /// the grid / list body.
    private var libraryContent: some View {
        VStack(spacing: 0) {
            if let errorMessage = viewModel.errorMessage {
                libraryErrorBanner(errorMessage)
            }

            // Liquid Glass: the title lives in the system bar; only the
            // counts line stays in content.
            titleBlock

            if containerMode == .recoveredInMemory {
                Section {
                    Label(L10n.text("app.library.temporary.storage.notice"), systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, LibraryCardTokens.shellContentPadding)
                .padding(.vertical, 8)
            } else if remoteBooksUnavailable {
                Text(L10n.text("app.library.remote.books.unavailable"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, LibraryCardTokens.shellContentPadding)
                    .padding(.vertical, 8)
            }

            if viewModel.isEmpty && (remoteBooksUnavailable || remoteShelfBooks.filter(\.isInShelf).isEmpty) {
                emptyState
            } else {
                if !remoteBooksUnavailable && !remoteShelfBooks.filter(\.isInShelf).isEmpty {
                    remoteShelfSection
                }
                if isSearchVisible {
                    LibrarySearchBar(query: $searchQuery)
                        .padding(.bottom, 12)
                    if containerModel.normalizedQuery != nil {
                        LibraryTXTSearchResultsView(
                            query: searchQuery,
                            viewModel: libraryTXTSearchViewModel,
                            onSelect: openBook(_:at:)
                        )
                    }
                }
                LibraryFilterChips(
                    activeFilter: $activeFilter,
                    collections: collectionRecords
                )
                .padding(.bottom, 14)

                scrollableBody
            }
        }
    }

    /// Persistent, in-context error feedback that does not depend on UIKit
    /// alert presentation succeeding while another sheet is active.
    private func libraryErrorBanner(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                viewModel.clearError()
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(L10n.text("library.error.banner.dismiss"))
            .accessibilityIdentifier("libraryErrorBannerDismissButton")
        }
        .padding(.horizontal, LibraryCardTokens.shellContentPadding)
        .padding(.vertical, 10)
        .background(Color.red.opacity(0.12))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("libraryErrorBanner")
    }

    private var remoteShelfSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text("booksource.remote.books"))
                .font(.headline)
                .padding(.horizontal, LibraryCardTokens.shellContentPadding)
            ForEach(remoteShelfBooks.filter(\.isInShelf)) { remoteBook in
                NavigationLink(value: remoteBook) {
                    HStack(spacing: 12) {
                        RemoteBookCoverThumbnail(coverURL: remoteBook.coverURL, title: remoteBook.title)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(remoteBook.title).font(.headline)
                            if let author = remoteBook.author { Text(author).font(.subheadline).foregroundStyle(.secondary) }
                            Text(L10n.text("booksource.remote.badge")).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, LibraryCardTokens.shellContentPadding)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 12)
    }

    /// Pure derivation layer for the current search + filter state.
    /// Not `private` — `LibraryView+Body.swift` (the grid/list/context-
    /// menu extension) reads it.
    var containerModel: LibraryContainerModel {
        LibraryContainerModel(
            searchQuery: searchQuery,
            activeFilter: activeFilter
        )
    }

    /// Books visible in the grid / list under the active filter + query.
    /// Not `private` — consumed by `LibraryView+Body.swift`.
    var displayedBooks: [LibraryBookItem] {
        containerModel.matchingBooks(in: viewModel.books)
    }

    /// The `{N} books · {M} reading` counts line under the system title.
    private var titleBlock: some View {
        let counts = containerModel.subtitleCounts(for: viewModel.books)
        return Text(subtitleText(for: counts))
            .font(.system(size: LibraryCardTokens.subtitleFontSize))
            .foregroundStyle(LibraryCardTokens.subText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .padding(.horizontal, LibraryCardTokens.shellContentPadding)
            .accessibilityIdentifier("librarySubtitle")
    }

    /// The `{N} books · {M} reading` string. Pluralized so a single-book
    /// library doesn't read "1 books".
    private func subtitleText(
        for counts: LibraryContainerModel.SubtitleCounts
    ) -> String {
        // One templated string per language — English needs the plural, and
        // Chinese does not, so neither language's grammar leaks into code.
        return String(format: L10n.text("app.books.reading.counts"),
                      counts.total, counts.reading)
    }

    /// The system toolbar — settings, import, overflow menu, view toggle.
    /// Search and the secondary actions live in the overflow menu, which
    /// keeps the bar at four items on a phone-width screen.
    @ToolbarContentBuilder
    private var libraryToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                activeSheet = .settings
            } label: {
                Label(L10n.text("app.settings"), systemImage: "gearshape")
            }
            .accessibilityIdentifier("settingsToolbarButton")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                isShowingImporter = true
            } label: {
                Label(L10n.text("app.import.books"), systemImage: "plus")
            }
            .accessibilityIdentifier("importBooksToolbarButton")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                libraryMenuItems
            } label: {
                Label(L10n.text("app.more"), systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("libraryMoreMenuButton")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                viewModel.toggleViewMode()
            } label: {
                Label(
                    viewModel.viewMode == .grid
                        ? L10n.text("app.switch.to.list.view")
                        : L10n.text("app.switch.to.grid.view"),
                    systemImage: viewModel.viewMode == .grid
                        ? "list.bullet"
                        : "square.grid.2x2")
            }
            .accessibilityIdentifier("viewModeToggle")
        }
    }

    /// Overflow menu — Search plus the secondary Library actions.
    @ViewBuilder
    private var libraryMenuItems: some View {
        Button {
            isSearchVisible.toggle()
            if !isSearchVisible {
                searchQuery = ""
                libraryTXTSearchViewModel.cancel()
                libraryTXTSearchPreparation?.cancel()
                libraryTXTSearchPreparation = nil
            }
        } label: {
            Label(L10n.text("library.search.title.author.content"), systemImage: "magnifyingglass")
        }
        .disabled(viewModel.isEmpty)
        .accessibilityIdentifier("librarySearchToggleButton")

        Button {
            openCollections()
        } label: {
            Label(L10n.text("library.collections"), systemImage: "folder")
        }
        .accessibilityIdentifier("collectionsToolbarButton")

        Button {
            activeSheet = .opdsCatalogs
        } label: {
            Label(L10n.text("library.opds.catalogs"), systemImage: "globe")
        }
        .accessibilityIdentifier("opdsCatalogsToolbarButton")

        if isAIChatAvailable {
            Button {
                activeSheet = .aiChat
            } label: {
                Label(L10n.text("library.ai.chat"), systemImage: "bubble.left.and.bubble.right")
            }
            .accessibilityIdentifier("aiChatToolbarButton")
        }

        // Empty-shell cleanup: after an uninstall/reinstall the store can
        // come back without `ImportedBooks/`, leaving rows that can't open.
        // This sweeps them in one tap.
        Divider()

        Button(role: .destructive) {
            let missingCount = viewModel.missingFileBooks.count
            guard missingCount > 0 else {
                viewModel.setError(L10n.text("library.clean.up.missing.none"))
                return
            }
            missingCleanupCount = missingCount
            isConfirmingMissingCleanup = true
        } label: {
            Label(L10n.text("library.clean.up.missing.action"),
                  systemImage: "trash.slash")
        }
        .accessibilityIdentifier("cleanUpMissingFilesButton")
    }

    /// The scrollable region — the optional Continue-reading rail and
    /// the "All books" sort header above the grid / list body. Grid
    /// mode scrolls via a `ScrollView` + `LazyVGrid`; list mode is a
    /// native `List` (so `.swipeActions` swipe-to-delete survives the
    /// re-skin — see `LibraryView+Body.swift`).
    @ViewBuilder
    private var scrollableBody: some View {
        switch viewModel.viewMode {
        case .grid:
            ScrollView {
                VStack(spacing: 0) {
                    continueReadingRail
                    LibrarySectionHeader(sortOrder: $viewModel.sortOrder)
                    gridBody
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        case .list:
            listBody
        }
    }

    /// The Continue-reading rail — shown only under `.allBooks` with no
    /// query (design parity) AND when at least one book is in progress.
    @ViewBuilder
    var continueReadingRail: some View {
        if containerModel.showsContinueReadingRail {
            let inProgress = containerModel
                .continueReadingBooks(in: viewModel.books)
            if !inProgress.isEmpty {
                ContinueReadingRail(
                    books: sortedContinueReading(inProgress),
                    coverVersion: coverPickCoordinator.coverVersion,
                    onOpen: openBook
                )
            }
        }
    }

    /// Continue-reading cards ordered most-recently-read first — the
    /// design sorts the rail by `lastRead`. Books with no last-read
    /// timestamp sort after those that have one.
    private func sortedContinueReading(
        _ books: [LibraryBookItem]
    ) -> [LibraryBookItem] {
        books.sorted { lhs, rhs in
            switch (lhs.lastReadAt, rhs.lastReadAt) {
            case let (l?, r?): return l > r
            case (_?, nil):    return true
            case (nil, _?):    return false
            case (nil, nil):
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title)
                    == .orderedAscending
            }
        }
    }

    // MARK: - Collections

    /// Loads tags / series / collections, then presents the sidebar.
    private func openCollections() {
        Task {
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            collectionRecords = (try? await persistence.fetchAllCollections()) ?? []
            allTags = (try? await persistence.fetchAllTags()) ?? []
            allSeries = (try? await persistence.fetchAllSeriesNames()) ?? []
            activeSheet = .collections
        }
    }

    // MARK: - AI Chat

    /// Whether the AI chat button should be visible in the nav bar.
    private var isAIChatAvailable: Bool {
        AIReaderAvailability.isAvailable(
            featureFlags: FeatureFlags.shared,
            keychainService: KeychainService(),
            consentManager: AIConsentManager()
        )
    }

    /// Bug #93: lazily resolves the general-chat VM, caching it in
    /// `@State` so it survives sheet dismiss/re-present.
    private var resolvedGeneralChatVM: AIChatViewModel {
        if let existing = generalChatVM { return existing }
        let vm = makeGeneralChatViewModel()
        DispatchQueue.main.async {
            generalChatVM = vm
        }
        return vm
    }

    /// Creates an AIChatViewModel for general (non-book) chat.
    private func makeGeneralChatViewModel() -> AIChatViewModel {
        let service = AIService(
            featureFlags: FeatureFlags.shared,
            consentManager: AIConsentManager(),
            keychainService: KeychainService(),
            profileStore: ProviderProfileStore.shared
        )
        let vm = AIChatViewModel(aiService: service, bookFingerprint: nil)
        // Feature #91: when agenticTools is ON, build a library-only agentic registry
        // (no open book → no search_current_book; search_other_books + get_book_content
        // span the whole library) OFF-MAIN, then inject it. nil → non-agentic chat.
        if FeatureFlags.shared.agenticTools {
            let persistence = PersistenceActor(modelContainer: modelContext.container)
            Task { @MainActor [weak vm] in
                let registry = try? await AgenticToolRegistryBuilder.buildLive(
                    currentBook: nil, library: persistence)
                vm?.setAgenticRegistry(registry)
            }
        }
        return vm
    }

    // MARK: - Update Checker (D07a)

    /// Checks enabled BookSources for new chapters on tracked books.
    private func checkForBookSourceUpdates() async {
        // TODO: Wire up once books track their source URL and chapter count.
        // For now this is a no-op infrastructure hook for pull-to-refresh.
    }

    /// Opens the search index and starts the body search for one query.
    ///
    /// Opening the store is the expensive half and cannot be interrupted, so
    /// the work is bound to a token: a query typed while an earlier one was
    /// still opening discards that earlier result instead of letting it
    /// finish late and restart the search for the text the reader has already
    /// deleted.
    private func startLibraryTXTSearch(_ query: String) {
        libraryTXTSearchViewModel.cancel()
        libraryTXTSearchPreparation?.cancel()
        let token = libraryTXTSearchViewModel.claimPreparationToken()
        let persistence = PersistenceActor(modelContainer: modelContext.container)
        // Snapshot on the main actor: the task must not capture `viewModel`
        // (a `@MainActor` class) across the detached-index hop — Swift 6's
        // strict concurrency rejects the transfer.
        let books = viewModel.books
        let searchViewModel = libraryTXTSearchViewModel
        libraryTXTSearchPreparation = Task { [searchViewModel, books] in
            // The in-memory fallback is an EMPTY index: every book would come
            // back "no match", which reads as "this word is not in your
            // library". Better to say the index is unavailable than to answer
            // a question nobody asked.
            let opened = try? await Task.detached(priority: .userInitiated) {
                try PersistentSearchIndex.makeStoreStrict()
            }.value
            guard let store = opened else {
                await MainActor.run {
                    guard searchViewModel.isCurrent(preparationToken: token) else { return }
                    searchViewModel.markIndexUnavailable()
                }
                return
            }
            guard !Task.isCancelled else { return }
            let backend = LibrarySearchBackendAdapter(
                library: persistence,
                index: store,
                search: SearchService(store: store)
            )
            await MainActor.run {
                guard searchViewModel.isCurrent(preparationToken: token) else { return }
                searchViewModel.beginSearch(
                    query: query,
                    books: books,
                    backend: backend
                )
            }
        }
    }

    private func openBook(_ book: LibraryBookItem, at locator: Locator) {
        ReaderPositionHandoff.shared.record(locator, forKey: book.fingerprintKey)
        openBook(book)
    }

    // MARK: - Navigation (bug #72)

    /// Hides the library chrome before pushing to the reader. Feature
    /// #47 WI-5 gate: only `.local` rows open the reader; tapping a
    /// non-`.local` row posts a notification the observer listens for.
    /// Not `private` — `LibraryView+Body.swift`'s grid/list buttons call it.
    func openBook(_ book: LibraryBookItem) {
        log.info("openBook: \(book.fingerprintKey, privacy: .public) fileState=\(book.fileState.rawValue, privacy: .public) isReadable=\(book.isReadable, privacy: .public) fileMissing=\(book.isFileMissing, privacy: .public)")
        // Empty-shell row: the record exists but its bytes are gone. Explain
        // WHY (localized) instead of pushing the reader into a FileNotFound
        // error or silently doing nothing.
        if book.isFileMissing {
            log.info("openBook: book file missing for \(book.fingerprintKey, privacy: .public)")
            viewModel.setError(L10n.text("library.file.missing.open.message"))
            return
        }
        guard book.isReadable else {
            log.info("openBook: posting libraryRowTappedWhileNotLocal for \(book.fingerprintKey, privacy: .public)")
            NotificationCenter.default.post(
                name: .libraryRowTappedWhileNotLocal,
                object: nil,
                userInfo: [
                    "fingerprintKey": book.fingerprintKey,
                    "fileState": book.fileState.rawValue
                ]
            )
            return
        }
        isPushingReader = true
        navigationPath.append(book)
    }
}
