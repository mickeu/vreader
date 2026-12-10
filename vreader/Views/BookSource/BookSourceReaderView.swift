// Purpose: Text reader for BookSource chapter content with throttled persisted progress.

import SwiftUI
import SwiftData
import UIKit

struct BookSourceReaderView: View {
    let source: BookSourceSnapshot
    let bookURL: String
    let chapterUrl: String
    let chapterName: String
    let chapterIndex: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var remoteBooks: [RemoteBook]
    @State private var content: String?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadTask: Task<Void, Never>?
    @State private var visibleParagraphIndex = 0
    @State private var visibleParagraphProgress = 0.0
    @State private var lastSave = Date.distantPast
    @State private var saveErrorMessage: String?
    @State private var backgroundSaveTaskID: UIBackgroundTaskIdentifier = .invalid

    private var identityKey: String { RemoteBook.makeIdentityKey(sourceID: source.sourceURL, bookDetailURL: bookURL) }
    private var remoteBook: RemoteBook? { remoteBooks.first { $0.identityKey == identityKey } }

    var body: some View {
        Group {
            if isLoading {
                ProgressView(L10n.text("booksource.loading.chapter"))
            } else if let errorMessage {
                VStack {
                    Text(errorMessage).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button(L10n.text("backup.retry")) { loadContent() }
                }
            } else if let content {
                let paragraphs = Self.paragraphs(from: content)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(paragraphs.indices, id: \.self) { index in
                                Text(paragraphs[index])
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(index)
                                    .background(
                                        GeometryReader { geometry in
                                            Color.clear.preference(
                                                key: RemoteReaderParagraphPositionKey.self,
                                                value: [index: geometry.frame(in: .named("remoteReader")).minY]
                                            )
                                        }
                                    )
                            }
                        }
                        .padding()
                    }
                    .coordinateSpace(name: "remoteReader")
                    .onPreferenceChange(RemoteReaderParagraphPositionKey.self) { positions in
                        updateVisibleParagraph(from: positions, paragraphCount: paragraphs.count)
                    }
                    .onAppear {
                        restoreProgress(with: proxy, paragraphCount: paragraphs.count)
                    }
                }
            }
        }
        .navigationTitle(chapterName)
        .alert(L10n.text("ui.import.result"), isPresented: .init(
            get: { saveErrorMessage != nil },
            set: { if !$0 { saveErrorMessage = nil } }
        )) {
            Button(L10n.text("ui.ok")) { saveErrorMessage = nil }
        } message: {
            Text(saveErrorMessage ?? "")
        }
        .task { loadContent() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                saveProgressInBackground()
            } else if phase == .inactive {
                saveProgress(force: true)
            }
        }
        .onDisappear {
            saveProgress(force: true)
            endBackgroundSaveTask()
            loadTask?.cancel()
        }
    }

    private func restoreProgress(with proxy: ScrollViewProxy, paragraphCount: Int) {
        guard let remoteBook, remoteBook.lastChapterURL == chapterUrl, paragraphCount > 0 else { return }
        let savedIndex: Int
        if remoteBook.readingParagraphIndex >= 0 {
            savedIndex = min(max(0, remoteBook.readingParagraphIndex), paragraphCount - 1)
        } else if remoteBook.readingOffset > 0 {
            savedIndex = 0
            remoteBook.readingParagraphIndex = 0
            remoteBook.readingParagraphProgress = 0
        } else {
            return
        }
        visibleParagraphIndex = savedIndex
        visibleParagraphProgress = min(max(0, remoteBook.readingParagraphProgress), 1)
        DispatchQueue.main.async {
            proxy.scrollTo(savedIndex, anchor: .top)
        }
    }

    private func updateVisibleParagraph(from positions: [Int: CGFloat], paragraphCount: Int) {
        guard paragraphCount > 0 else { return }
        let candidates = positions.filter { $0.value >= 0 }
        let selected = candidates.min { $0.value < $1.value } ?? positions.min { abs($0.value) < abs($1.value) }
        guard let selected else { return }
        visibleParagraphIndex = selected.key
        visibleParagraphProgress = 0
        if Date().timeIntervalSince(lastSave) >= 1.5 { saveProgress() }
    }

    /// Holds the app alive only while the synchronous SwiftData save is being
    /// flushed after the scene enters background. The expiration handler ends
    /// the task; the next foreground/scroll event will retry if necessary.
    private func saveProgressInBackground() {
        guard backgroundSaveTaskID == .invalid else { return }
        backgroundSaveTaskID = UIApplication.shared.beginBackgroundTask(withName: "RemoteBookProgressSave") {
            endBackgroundSaveTask()
        }
        saveProgress(force: true)
        endBackgroundSaveTask()
    }

    private func endBackgroundSaveTask() {
        guard backgroundSaveTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundSaveTaskID)
        backgroundSaveTaskID = .invalid
    }

    private func saveProgress(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastSave) >= 1.5 else { return }
        guard let remoteBook else { return }
        remoteBook.lastChapterURL = chapterUrl
        remoteBook.lastChapterIndex = chapterIndex
        remoteBook.readingParagraphIndex = visibleParagraphIndex
        remoteBook.readingParagraphProgress = visibleParagraphProgress
        remoteBook.updatedAt = .now
        do {
            try modelContext.save()
            lastSave = .now
        } catch {
            modelContext.rollback()
            saveErrorMessage = ErrorMessageAuditor.sanitize(error)
        }
    }

    private func loadContent() {
        loadTask?.cancel()
        isLoading = true
        errorMessage = nil
        loadTask = Task {
            do {
                let client = BookSourceHTTPClient()
                let cache = ChapterCache(directory: Self.cacheDirectory)
                let pipeline = BookSourcePipeline(fetchHTML: { url, headers in
                    try await client.fetchPage(url: url, headers: headers)
                }, chapterCache: cache)
                let text = try await pipeline.chapterContent(source: source, chapterUrl: chapterUrl)
                try Task.checkCancellation()
                await MainActor.run {
                    content = text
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

    private static func paragraphs(from content: String) -> [String] {
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
        let blocks = normalized.components(separatedBy: "\n\n").flatMap { block in
            block.components(separatedBy: .newlines)
        }
        let paragraphs = blocks.compactMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return paragraphs.isEmpty ? [content] : paragraphs
    }

    private static var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("BookSourceChapterCache", isDirectory: true)
    }
}

private struct RemoteReaderParagraphPositionKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value = nextValue()
    }
}
