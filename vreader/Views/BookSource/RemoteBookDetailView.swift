import SwiftUI
import SwiftData

/// Loads a remote book's metadata and table of contents, and owns its shelf action.
struct RemoteBookDetailView: View {
    let source: BookSourceSnapshot
    let bookURL: String
    let initialTitle: String
    let initialAuthor: String?
    let initialCoverURL: String?
    /// A shelf tap requests immediate continuation after the table of contents loads.
    let opensLastReadChapter: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(\.bookImporter) private var bookImporter
    @Query private var remoteBooks: [RemoteBook]
    @State private var detail: BookDetail?
    @State private var chapters: [ChapterInfo] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadTask: Task<Void, Never>?
    @State private var downloadTask: Task<Void, Never>?
    @State private var downloadProgress: (completed: Int, total: Int)?
    @State private var downloadMessage: String?
    @State private var resumedChapter: ChapterDestination?
    @State private var isShowingResumeNotice = false
    @State private var hasAttemptedResume = false
    @State private var shelfSaveError: String?

    init(
        source: BookSourceSnapshot,
        bookURL: String,
        initialTitle: String,
        initialAuthor: String?,
        initialCoverURL: String?,
        opensLastReadChapter: Bool = false
    ) {
        self.source = source
        self.bookURL = bookURL
        self.initialTitle = initialTitle
        self.initialAuthor = initialAuthor
        self.initialCoverURL = initialCoverURL
        self.opensLastReadChapter = opensLastReadChapter
    }

    private var identityKey: String {
        RemoteBook.makeIdentityKey(sourceID: source.sourceURL, bookDetailURL: bookURL)
    }

    private var shelfBook: RemoteBook? {
        remoteBooks.first { $0.identityKey == identityKey && $0.isInShelf }
    }

    private var title: String { detail?.name?.nonEmpty ?? initialTitle }
    private var author: String? { detail?.author?.nonEmpty ?? initialAuthor }
    private var coverURL: String? { detail?.coverUrl?.nonEmpty ?? initialCoverURL }

    var body: some View {
        content
            .navigationTitle(title)
        .navigationDestination(item: $resumedChapter) { destination in
            BookSourceReaderView(source: source, bookURL: bookURL, chapterUrl: destination.url,
                                 chapterName: destination.name, chapterIndex: destination.index)
        }
        .toolbar { topBar }
        .alert(L10n.text("booksource.resume.chapter.unavailable"), isPresented: $isShowingResumeNotice) {
            Button(L10n.text("booksource.resume.notice.ok")) { isShowingResumeNotice = false }
        } message: {
            Text(L10n.text("booksource.resume.chapter.unavailable.message"))
        }
        .task { load() }
        .onDisappear {
            loadTask?.cancel()
            downloadTask?.cancel()
        }
        .alert(L10n.text("ui.import.result"), isPresented: .init(
            get: { downloadMessage != nil },
            set: { if !$0 { downloadMessage = nil } }
        )) {
            Button(L10n.text("ui.ok")) { downloadMessage = nil }
        } message: {
            Text(downloadMessage ?? "")
        }
        .alert(L10n.text("ui.import.result"), isPresented: .init(
            get: { shelfSaveError != nil },
            set: { if !$0 { shelfSaveError = nil } }
        )) {
            Button(L10n.text("ui.ok")) { shelfSaveError = nil }
        } message: {
            Text(shelfSaveError ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView(L10n.text("booksource.loading.chapters"))
        } else if let errorMessage {
            VStack {
                Text(errorMessage).foregroundStyle(.secondary)
                Button(L10n.text("backup.retry")) { load() }
            }
        } else if chapters.isEmpty {
            ContentUnavailableView(L10n.text("booksource.no.chapters.found"), systemImage: "list.bullet")
        } else {
            chapterList
        }
    }

    private var chapterList: some View {
        List {
            ForEach(Array(chapters.enumerated()), id: \.offset) { index, chapter in
                NavigationLink {
                    BookSourceReaderView(
                        source: source,
                        bookURL: bookURL,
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

    private var downloadButtonLabel: some View {
        Group {
            if let downloadProgress {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.small)
                    Label(
                        String(
                            format: L10n.text("booksource.download.progress"),
                            downloadProgress.completed,
                            downloadProgress.total
                        ),
                        systemImage: "xmark.circle"
                    )
                }
            } else {
                Label(L10n.text("booksource.download"), systemImage: "arrow.down.circle")
            }
        }
    }

    @ToolbarContentBuilder
    private var topBar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { startDownload() } label: { downloadButtonLabel }
                .disabled(chapters.isEmpty)
                .accessibilityIdentifier("remoteBookDownloadButton")

            Button { toggleShelf() } label: {
                Label(
                    L10n.text(shelfBook == nil ? "booksource.add.to.shelf" : "booksource.remove.from.shelf"),
                    systemImage: shelfBook == nil ? "books.vertical.badge.plus" : "books.vertical.fill"
                )
            }
            .accessibilityIdentifier("remoteBookShelfButton")
        }
    }

    private func toggleShelf() {
        // `identityKey` is uniquely constrained. Querying the complete identity
        // (rather than only `isInShelf`) also reactivates a previously removed
        // shelf row instead of inserting a duplicate.
        if let existing = remoteBooks.first(where: { $0.identityKey == identityKey }) {
            existing.isInShelf.toggle()
            existing.updatedAt = .now
        } else {
            modelContext.insert(RemoteBook(sourceID: source.sourceURL, sourceName: source.sourceName,
                                           bookDetailURL: bookURL, title: title, author: author, coverURL: coverURL))
        }
        do {
            try modelContext.save()
        } catch {
            // Roll back pending mutations so a later unrelated save cannot
            // unexpectedly persist this failed shelf operation.
            modelContext.rollback()
            shelfSaveError = ErrorMessageAuditor.sanitize(error)
        }
    }

    private func startDownload() {
        if downloadTask != nil {
            downloadTask?.cancel()
            return
        }

        guard let bookImporter else {
            downloadMessage = L10n.text("booksource.download.failed")
            return
        }

        let source = source
        let title = title
        let chapters = chapters
        downloadProgress = (0, chapters.count)
        downloadMessage = nil
        downloadTask = Task {
            do {
                let result = try await BookSourceDownloadService().download(
                    source: source,
                    title: title,
                    chapters: chapters
                ) { completed, total in
                    Task { @MainActor in
                        downloadProgress = (completed, total)
                    }
                }
                defer { try? FileManager.default.removeItem(at: result.fileURL) }
                _ = try await bookImporter.importFile(
                    at: result.fileURL,
                    source: .filesApp,
                    titleOverride: title
                )
                await MainActor.run {
                    downloadProgress = nil
                    downloadTask = nil
                    downloadMessage = result.failedChapterCount == 0
                        ? L10n.text("booksource.download.saved")
                        : String(format: L10n.text("booksource.download.saved.with.failures"), result.failedChapterCount)
                }
            } catch is CancellationError {
                await MainActor.run {
                    downloadProgress = nil
                    downloadTask = nil
                    downloadMessage = L10n.text("booksource.download.cancelled")
                }
            } catch {
                await MainActor.run {
                    downloadProgress = nil
                    downloadTask = nil
                    downloadMessage = L10n.text("booksource.download.failed")
                }
            }
        }
    }

    private func resumeIfNeeded() {
        guard opensLastReadChapter, !hasAttemptedResume, let shelfBook, !chapters.isEmpty else { return }
        hasAttemptedResume = true
        if let url = shelfBook.lastChapterURL,
           let index = chapters.firstIndex(where: { $0.url == url }) {
            let chapter = chapters[index]
            resumedChapter = ChapterDestination(index: index, url: chapter.url, name: chapter.name)
        } else if shelfBook.lastChapterURL != nil || shelfBook.lastChapterIndex > 0 {
            // Do not navigate on a stale table-of-contents reference; leave the
            // usable catalog visible and give the user a concise explanation.
            isShowingResumeNotice = true
        }
    }

    private func load() {
        loadTask?.cancel()
        isLoading = true
        errorMessage = nil
        loadTask = Task {
            do {
                let client = BookSourceHTTPClient()
                let pipeline = BookSourcePipeline(fetchHTML: { url, headers in
                    try await client.fetchPage(url: url, headers: headers)
                })
                let fetchedDetail = try await pipeline.bookInfo(source: source, bookUrl: bookURL)
                let fetchedChapters = try await pipeline.chapters(source: source, tocUrl: fetchedDetail.tocUrl ?? bookURL)
                try Task.checkCancellation()
                await MainActor.run {
                    detail = fetchedDetail
                    chapters = fetchedChapters
                    isLoading = false
                    loadTask = nil
                    resumeIfNeeded()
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

private struct ChapterDestination: Identifiable, Hashable {
    let index: Int
    let url: String
    let name: String
    var id: String { url }
}

private extension String { var nonEmpty: String? { isEmpty ? nil : self } }
