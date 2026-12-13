// Purpose: Renders incremental library TXT full-text matches without changing
// the library grid's title and author filtering behavior.

import SwiftUI

struct LibraryTXTSearchResultsView: View {
    let query: String
    let viewModel: LibraryTXTSearchViewModel
    let onSelect: (LibraryBookItem, Locator) -> Void

    private var matchCount: Int {
        viewModel.results.reduce(0) { $0 + $1.results.count }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if viewModel.results.isEmpty {
                emptyState
            } else {
                resultList
            }
        }
        .padding(.horizontal, LibraryCardTokens.shellContentPadding)
        .padding(.bottom, 16)
        .accessibilityIdentifier("libraryTXTSearchResults")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("内容匹配")
                .font(.headline)
            if let progress = viewModel.progress {
                ProgressView(value: progress.fraction)
                Text(String(format: L10n.text("library.search.progress"), progress.completed, progress.total))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if viewModel.isSearching {
                ProgressView()
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.isSearching {
            HStack(spacing: 10) {
                ProgressView()
                Text(L10n.text("search.searching"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
        } else if viewModel.isIndexUnavailable {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                Text(L10n.text("library.search.index.unavailable"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        } else if viewModel.hasCompleted {
            VStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                Text("未找到内容匹配")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
    }

    private var resultList: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(format: L10n.text("library.search.match.count"), matchCount))
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(viewModel.results) { bookResult in
                VStack(alignment: .leading, spacing: 0) {
                    Text(bookResult.book.title)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 4)
                        .padding(.bottom, 7)
                    VStack(spacing: 0) {
                        ForEach(Array(bookResult.results.enumerated()), id: \.element.id) { index, result in
                            if index > 0 { Divider() }
                            Button {
                                onSelect(bookResult.book, result.locator)
                            } label: {
                                LibraryTXTSearchResultRow(result: result, query: query)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.04)))
                }
            }
        }
    }
}

private struct LibraryTXTSearchResultRow: View {
    let result: SearchResult
    let query: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !result.sourceContext.isEmpty {
                Text(result.sourceContext)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(result.snippet)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .accessibilityIdentifier("libraryTXTSearchResult_\(result.id)")
    }
}
