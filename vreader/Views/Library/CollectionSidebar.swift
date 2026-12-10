// Purpose: Sidebar view for filtering library by collection, tag, or series.
// Provides a compact sidebar that can be toggled from the library toolbar.
//
// Key decisions:
// - Uses a sheet presentation rather than a split view for simplicity on iPhone.
// - Fetches collections/tags/series lazily on appear.
// - Selection communicates back via a binding or callback.
// - Supports "All Books" as the default (nil filter).
//
// @coordinates-with: LibraryView.swift, PersistenceActor+Collections.swift

import SwiftUI

/// Represents the active filter for the library.
enum LibraryFilter: Equatable, Hashable, Sendable {
    case allBooks
    case collection(String)
    case tag(String)
    case series(String)

    var displayName: String {
        switch self {
        case .allBooks: return L10n.text("library.all.books")
        case .collection(let name): return name
        case .tag(let name): return name
        case .series(let name): return name
        }
    }

    /// Bug #155: returns whether `book` should be visible under this filter.
    /// `.allBooks` matches everything; `.collection(name)` is exact-string
    /// membership against the book's `collectionNames` (case- and
    /// Unicode-sensitive — duplicate-rejection at create time is what enforces
    /// case-insensitivity, see CollectionPersistenceTests). `.tag` and
    /// `.series` are not yet wired to the row DTO and pass through for now.
    func matches(_ book: LibraryBookItem) -> Bool {
        switch self {
        case .allBooks:
            return true
        case .collection(let name):
            return book.collectionNames.contains(name)
        case .tag, .series:
            return true
        }
    }
}

/// Sidebar for filtering library by collection, tag, or series.
struct CollectionSidebar: View {
    @Binding var activeFilter: LibraryFilter
    let collections: [CollectionRecord]
    let allTags: [String]
    let allSeries: [String]
    let onCreateCollection: (String) async -> Void
    let onDeleteCollection: (String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var newCollectionName = ""
    @State private var isAddingCollection = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                // MARK: - All Books
                Section {
                    Button {
                        activeFilter = .allBooks
                        dismiss()
                    } label: {
                        Label(L10n.text("library.all.books"), systemImage: "books.vertical")
                    }
                    .foregroundStyle(
                        activeFilter == .allBooks
                            ? .primary : .secondary
                    )
                    .accessibilityIdentifier("filterAllBooks")
                }

                // MARK: - Collections
                Section(L10n.text("library.collections")) {
                    ForEach(collections, id: \.name) { collection in
                        Button {
                            activeFilter = .collection(collection.name)
                            dismiss()
                        } label: {
                            HStack {
                                Label(
                                    collection.name,
                                    systemImage: "folder"
                                )
                                Spacer()
                                Text(String(format: L10n.text("library.collection.bookcount", comment: ""), collection.bookCount))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(
                            activeFilter == .collection(collection.name)
                                ? .primary : .secondary
                        )
                        // Bug #210 / GH #809: stable identifier so the
                        // Verification XCUITest can target this sidebar
                        // filter row precisely. Feature #60's new
                        // `LibraryFilterChips` row also renders a chip per
                        // collection (`libraryFilterChip_<name>`) whose
                        // label collides with this row's name under a
                        // `label CONTAINS` query — the test now matches on
                        // this identifier instead.
                        .accessibilityIdentifier(
                            "collectionFilterRow_\(collection.name)"
                        )
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task {
                                    do {
                                        try await onDeleteCollection(collection.name)
                                    } catch {
                                        // Bug #129: surface the failure rather
                                        // than silently swallowing via `try?`.
                                        // The alert is already wired below.
                                        errorMessage = String(format: L10n.text("error.collection.delete", comment: ""), collection.name)
                                    }
                                }
                            } label: {
                                Label(L10n.text("ai.delete"), systemImage: "trash")
                            }
                        }
                    }

                    if isAddingCollection {
                        HStack {
                            TextField(L10n.text("library.collection.name"),
                                text: $newCollectionName
                            )
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                Task { await createCollection() }
                            }
                            .accessibilityIdentifier(
                                "newCollectionTextField"
                            )
                            Button(L10n.text("library.add")) {
                                Task { await createCollection() }
                            }
                            .disabled(newCollectionName
                                .trimmingCharacters(
                                    in: .whitespacesAndNewlines
                                ).isEmpty)
                            .accessibilityIdentifier("addCollectionButton")
                        }
                    } else {
                        Button {
                            isAddingCollection = true
                        } label: {
                            Label(L10n.text("library.new.collection"), systemImage: "plus.circle"
                            )
                        }
                        .accessibilityIdentifier("newCollectionButton")
                    }
                }

                // MARK: - Tags
                if !allTags.isEmpty {
                    Section(L10n.text("library.tags")) {
                        ForEach(allTags, id: \.self) { tag in
                            Button {
                                activeFilter = .tag(tag)
                                dismiss()
                            } label: {
                                Label(tag, systemImage: "tag")
                            }
                            .foregroundStyle(
                                activeFilter == .tag(tag)
                                    ? .primary : .secondary
                            )
                        }
                    }
                }

                // MARK: - Series
                if !allSeries.isEmpty {
                    Section(L10n.text("library.series")) {
                        ForEach(allSeries, id: \.self) { series in
                            Button {
                                activeFilter = .series(series)
                                dismiss()
                            } label: {
                                Label(
                                    series,
                                    systemImage: "books.vertical"
                                )
                            }
                            .foregroundStyle(
                                activeFilter == .series(series)
                                    ? .primary : .secondary
                            )
                        }
                    }
                }
            }
            .navigationTitle(Text(L10n.text("library.filter")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.text("ai.done")) { dismiss() }
                        .accessibilityIdentifier("filterDoneButton")
                }
            }
            .alert(L10n.text("ui.error"),
                isPresented: .init(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button(L10n.text("ui.ok")) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - Actions

    private func createCollection() async {
        let name = newCollectionName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !name.isEmpty else { return }
        await onCreateCollection(name)
        newCollectionName = ""
        isAddingCollection = false
    }
}
