// Purpose: Search UI for BookSource — allows users to search for books
// using a configured BookSource and view results.

import SwiftUI

/// Search view for discovering books from a BookSource.
struct BookSourceSearchView: View {
    let source: BookSourceSnapshot

    @State private var keyword = ""
    @State private var results: [BookSearchResult] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var currentStage: PipelineStage?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            if isSearching { ProgressView(L10n.text("booksource.searching")).padding(); Spacer() }
            else if let errorMessage { Text(errorMessage).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(); Spacer() }
            else if results.isEmpty && !keyword.isEmpty { Text(L10n.text("booksource.no.results.found")).foregroundStyle(.secondary).padding(); Spacer() }
            else { resultsList }
        }
        .navigationTitle(Text(L10n.text("booksource.search")))
        .onDisappear { searchTask?.cancel() }
    }

    private var searchBar: some View {
        HStack {
            TextField(L10n.text("booksource.search.books.75dd7"), text: $keyword).textFieldStyle(.roundedBorder).onSubmit { performSearch() }
            Button(L10n.text("booksource.search")) { performSearch() }.disabled(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
        }.padding()
    }

    private var resultsList: some View {
        List(Array(results.enumerated()), id: \.element.stableID) { _, result in
            if let bookURL = result.bookUrl, !bookURL.isEmpty {
                NavigationLink {
                    RemoteBookDetailView(source: source, bookURL: bookURL,
                                         initialTitle: result.name ?? L10n.text("booksource.unknown.title"),
                                         initialAuthor: result.author, initialCoverURL: result.coverUrl)
                } label: { resultRow(result) }
            } else { resultRow(result) }
        }
    }

    private func resultRow(_ result: BookSearchResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(result.name ?? L10n.text("booksource.unknown.title")).font(.headline)
            if let author = result.author, !author.isEmpty {
                Text(author)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    private func performSearch() {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines); guard !trimmed.isEmpty else { return }
        searchTask?.cancel(); isSearching = true; errorMessage = nil; results = []
        searchTask = Task {
            do {
                let client = BookSourceHTTPClient()
                let pipeline = BookSourcePipeline(fetchHTML: { url, headers in try await client.fetchPage(url: url, headers: headers) })
                let searchResults = try await pipeline.search(source: source, keyword: trimmed) { stage in Task { @MainActor in currentStage = stage } }
                try Task.checkCancellation()
                await MainActor.run { results = searchResults; isSearching = false; searchTask = nil }
            } catch is CancellationError { await MainActor.run { isSearching = false; searchTask = nil } }
            catch { await MainActor.run { errorMessage = ErrorMessageAuditor.sanitize(error); isSearching = false; searchTask = nil } }
        }
    }
}
