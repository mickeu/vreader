// Purpose: Chapter list UI for BookSource — shows the table of contents
// for a selected book with navigation to individual chapters.

import SwiftUI

/// Chapter list view for a book from a BookSource.
struct BookSourceChapterListView: View {
    let source: BookSourceSnapshot
    let bookUrl: String
    let bookName: String

    @State private var bookDetail: BookDetail?
    @State private var chapters: [ChapterInfo] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadTask: Task<Void, Never>?

    var body: some View {
        Group {
            if isLoading {
                ProgressView(L10n.text("booksource.loading.chapters"))
            } else if let error = errorMessage {
                VStack {
                    Text(error)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button(L10n.text("backup.retry")) { loadChapters() }
                }
            } else if chapters.isEmpty {
                ContentUnavailableView(L10n.text("booksource.no.chapters.found"), systemImage: "list.bullet")
            } else {
                List(Array(chapters.enumerated()), id: \.element.url) { index, chapter in
                    NavigationLink {
                        BookSourceReaderView(
                            source: source,
                            bookURL: bookUrl,
                            chapterUrl: chapter.url,
                            chapterName: chapter.name,
                            chapterIndex: index
                        )
                    } label: {
                        Text(chapter.name)
                            .lineLimit(2)
                            .truncationMode(.tail)
                    }
                }
            }
        }
        .navigationTitle(bookName)
        .task { loadChapters() }
        .onDisappear { loadTask?.cancel() }
    }

    private func loadChapters() {
        loadTask?.cancel()
        isLoading = true
        errorMessage = nil

        loadTask = Task {
            do {
                let httpClient = BookSourceHTTPClient()
                let pipeline = BookSourcePipeline(
                    fetchHTML: { url, headers in
                        try await httpClient.fetchPage(url: url, headers: headers)
                    }
                )
                let detail = try await pipeline.bookInfo(source: source, bookUrl: bookUrl)
                try Task.checkCancellation()
                let tocUrl = detail.tocUrl ?? bookUrl
                let chapterList = try await pipeline.chapters(source: source, tocUrl: tocUrl)
                try Task.checkCancellation()
                await MainActor.run {
                    bookDetail = detail
                    chapters = chapterList
                    isLoading = false
                    loadTask = nil
                }
            } catch is CancellationError {
                await MainActor.run {
                    isLoading = false
                    loadTask = nil
                }
            } catch {
                await MainActor.run {
                    errorMessage = ErrorMessageAuditor.sanitize(error)
                    isLoading = false
                    loadTask = nil
                }
            }
        }
    }
}
