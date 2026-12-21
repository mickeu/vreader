// Purpose: Format-specific host views that own ViewModel lifecycle via @State.
// Each host creates its ViewModel on appear and passes it to the format container.
// Extracted from ReaderContainerView (WI-004) to reduce file size.
//
// @coordinates-with ReaderContainerView.swift, TXTReaderContainerView.swift,
//   PDFReaderContainerView.swift, MDReaderContainerView.swift,
//   EPUBReaderContainerView.swift, FoliateReaderContainerView.swift

#if canImport(UIKit)
import SwiftUI
import SwiftData
import UIKit

/// Owns TXTReaderViewModel lifecycle via @State.
struct TXTReaderHost: View {
    let fileURL: URL
    let fingerprint: DocumentFingerprint
    let modelContainer: ModelContainer
    let settingsStore: ReaderSettingsStore
    let ttsService: TTSService
    var tocEntries: [TOCEntry] = []

    @State private var viewModel: TXTReaderViewModel?

    var body: some View {
        Group {
            if let viewModel {
                TXTReaderContainerView(fileURL: fileURL, viewModel: viewModel, settingsStore: settingsStore, modelContainer: modelContainer, ttsService: ttsService, tocEntries: tocEntries)
            } else {
                ProgressView()
            }
        }
        .task {
            guard viewModel == nil else { return }
            // A book already opened in this session is reused as-is: reopening
            // must show content immediately instead of re-parsing the file.
            let cacheKey = fingerprint.canonicalKey
            BookOpenCache.shared.setActiveBook(cacheKey)
            if let cached = BookOpenCache.shared.value(for: cacheKey, as: TXTReaderViewModel.self) {
                viewModel = cached
                return
            }
            // Single-flight with the prewarmer: if the library is already
            // loading this book, wait for that load instead of building a
            // second model that would then replace it.
            let loaded = await BookOpenCache.shared.loadIfNeeded(cacheKey) {
                let created = ReaderModelFactory.makeTXT(
                    fingerprint: fingerprint,
                    modelContainer: modelContainer
                )
                BookOpenCache.shared.store(created, for: cacheKey)
                return created
            }
            viewModel = loaded as? TXTReaderViewModel
        }
        .onDisappear {
            // Release the "on screen" pin so memory pressure can reclaim this
            // book once the reader is gone.
            BookOpenCache.shared.clearActiveBook(ifMatching: fingerprint.canonicalKey)
            BookOpenCache.shared.releaseDeferred(for: fingerprint.canonicalKey)
        }
    }
}

/// Owns PDFReaderViewModel lifecycle via @State.
struct PDFReaderHost: View {
    let fileURL: URL
    let fingerprint: DocumentFingerprint
    let modelContainer: ModelContainer
    let ttsService: TTSService
    /// Bug #198: settingsStore threaded so the PDF reader can theme the
    /// PDFView gutter on Light / Sepia / Dark switches. Optional to keep
    /// previews and ad-hoc test harnesses source-compatible.
    var settingsStore: ReaderSettingsStore?

    @State private var viewModel: PDFReaderViewModel?

    var body: some View {
        Group {
            if let viewModel {
                PDFReaderContainerView(fileURL: fileURL, viewModel: viewModel, modelContainer: modelContainer, ttsService: ttsService, settingsStore: settingsStore)
            } else {
                ProgressView()
            }
        }
        .task {
            guard viewModel == nil else { return }
            // Reopening a book in this session reuses the loaded model instead
            // of parsing the file again.
            let cacheKey = fingerprint.canonicalKey
            BookOpenCache.shared.setActiveBook(cacheKey)
            if let cached = BookOpenCache.shared.value(for: cacheKey, as: PDFReaderViewModel.self) {
                viewModel = cached
                return
            }
            let loaded = await BookOpenCache.shared.loadIfNeeded(cacheKey) {
                let created = ReaderModelFactory.makePDF(
                    fingerprint: fingerprint,
                    modelContainer: modelContainer
                )
                // A cached PDF holds the whole decoded document. Without this
                // the eviction only dropped the reference while the document
                // stayed alive behind it — hundreds of MB per large file.
                BookOpenCache.shared.store(
                    created,
                    for: cacheKey,
                    onEvict: { await created.dropCachedDocument() }
                )
                return created
            }
            viewModel = loaded as? PDFReaderViewModel
        }
        .onDisappear {
            // The page just left is the page to reopen on. A cached document
            // skips `close()`, and `close()` was the only writer, so a turn in
            // the last two seconds was lost. This branch used to look up a
            // Foliate session — a type that has nothing to do with PDF.
            let leaving = viewModel
            BookOpenCache.shared.clearActiveBook(ifMatching: fingerprint.canonicalKey)
            BookOpenCache.shared.releaseDeferred(for: fingerprint.canonicalKey)
            Task { await leaving?.persistPositionNow() }
        }
    }
}

/// Owns MDReaderViewModel lifecycle via @State.
struct MDReaderHost: View {
    let fileURL: URL
    let fingerprint: DocumentFingerprint
    let modelContainer: ModelContainer
    let settingsStore: ReaderSettingsStore
    let ttsService: TTSService

    @State private var viewModel: MDReaderViewModel?

    var body: some View {
        Group {
            if let viewModel {
                MDReaderContainerView(fileURL: fileURL, viewModel: viewModel, settingsStore: settingsStore, modelContainer: modelContainer, ttsService: ttsService)
            } else {
                ProgressView()
            }
        }
        .task {
            guard viewModel == nil else { return }
            // Reopening a book in this session reuses the loaded model instead
            // of parsing the file again.
            let cacheKey = fingerprint.canonicalKey
            BookOpenCache.shared.setActiveBook(cacheKey)
            if let cached = BookOpenCache.shared.value(for: cacheKey, as: MDReaderViewModel.self) {
                viewModel = cached
                return
            }
            let loaded = await BookOpenCache.shared.loadIfNeeded(cacheKey) {
                let created = ReaderModelFactory.makeMD(
                    fingerprint: fingerprint,
                    modelContainer: modelContainer
                )
                BookOpenCache.shared.store(created, for: cacheKey)
                return created
            }
            viewModel = loaded as? MDReaderViewModel
        }
        .onDisappear {
            BookOpenCache.shared.clearActiveBook(ifMatching: fingerprint.canonicalKey)
            BookOpenCache.shared.releaseDeferred(for: fingerprint.canonicalKey)
        }
    }
}

/// Owns EPUBReaderViewModel lifecycle via @State.
///
/// Bug #252 / GH #1089: the close lifecycle (`viewModel.close()` ending
/// the reading session AND closing the EPUB parser) is owned by the
/// host's `.onDisappear`, NOT by the inner `EPUBReaderContainerView`.
/// The viewModel + parser are `@State` here, so they outlive transient
/// re-mounts of the inner container; closing them on the inner's
/// disappear races the inner's next mount and the new mount fails with
/// `.notOpen` against the parser. Tying the close to the resource owner
/// (this host) makes the lifecycle correct: the close fires only when
/// the host genuinely leaves the hierarchy (navigation pop).
struct EPUBReaderHost: View {
    let fileURL: URL
    let fingerprint: DocumentFingerprint
    let modelContainer: ModelContainer
    let settingsStore: ReaderSettingsStore
    let ttsService: TTSService
    /// Bug #142: per-reader instance token from `ReaderContainerView`,
    /// threaded into `EPUBReaderContainerView` → `EPUBWebViewBridge` →
    /// coordinator's `webView(_:didFinish:)` registry registration.
    var readerToken: UUID?
    /// Publication TOC entries for the in-page heading script (规格 §5.3).
    var tocEntries: [TOCEntry] = []

    @State private var viewModel: EPUBReaderViewModel?
    @State private var parser: EPUBParser?
    /// The cached session that owns this book's parser. Kept so the host can
    /// close it once when the book has left the cache.
    @State private var session: EPUBReaderSession?
    /// Flat page index of the native paged reader. Persistence stays on the
    /// chapter (`navigateToSpine`), which is what the position store records.
    @State private var nativePage = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let viewModel, let parser {
                // Paged is the native paged reader: one page, one view, the
                // platform's own curl — the same shape Apple Books uses, and
                // the only way the system turn can see an EPUB page.
                // Scroll keeps the existing engine: it has no page unit, so
                // there is nothing for a page controller to turn.
                if settingsStore.epubLayout == .paged {
                    // The scroll container is what used to open the book; the
                    // native paged reader never did, so a paged open jumped
                    // straight to "cannot open this page". Open here, before
                    // the reader asks the parser for its chapters.
                    if viewModel.metadata == nil {
                        ProgressView().task { await viewModel.open(url: fileURL) }
                    } else {
                    EPUBNativePagedReader(
                        parser: parser,
                        spineItems: viewModel.metadata?.spineItems ?? [],
                        settingsStore: settingsStore,
                        page: $nativePage,
                        modelContainer: modelContainer,
                        fingerprint: fingerprint,
                        startChapter: viewModel.currentSpineIndex,
                        startProgression: viewModel.currentChapterProgression,
                        // Turning a page updates the chapter the view model
                        // holds, which is what the position store records —
                        // otherwise paged reading left no trace at all.
                        onLeave: {
                            // Leaving the reader writes the position NOW. A
                            // cached book never runs `close()`, so without this
                            // the last turn (and the debounce window) was lost.
                            Task { await viewModel.persistPositionNow() }
                        },
                        onChapterChanged: { spine, pageInChapter, pageCount in
                            // Chapter AND how far into it: a store that only
                            // knows the chapter reopens every book at its top.
                            viewModel.setChapterProgress(
                                spineIndex: spine,
                                page: pageInChapter,
                                pageCount: pageCount
                            )
                            // 翻页即落盘，实时保持阅读进度（不等 2s 去抖/离开回调）。
                            Task { await viewModel.persistPositionNow() }
                        },
                        fingerprintKey: fingerprint.canonicalKey,
                        tocEntries: tocEntries
                    )
                    }
                } else {
                    EPUBReaderContainerView(
                        fileURL: fileURL,
                        viewModel: viewModel,
                        parser: parser,
                        settingsStore: settingsStore,
                        modelContainer: modelContainer,
                        ttsService: ttsService,
                        fingerprintKey: fingerprint.canonicalKey,
                        readerToken: readerToken
                    )
                }
            } else {
                ProgressView()
            }
        }
        .task {
            guard viewModel == nil else { return }
            // Reopening a book in this session reuses the loaded model instead
            // of parsing the file again.
            let cacheKey = fingerprint.canonicalKey
            BookOpenCache.shared.setActiveBook(cacheKey)
            if let cached = BookOpenCache.shared.value(
                for: cacheKey, as: EPUBReaderSession.self
            ) {
                parser = cached.parser
                viewModel = cached.viewModel
                session = cached
                return
            }
            let loaded = await BookOpenCache.shared.loadIfNeeded(cacheKey) {
                let newSession = ReaderModelFactory.makeEPUB(
                    fingerprint: fingerprint,
                    modelContainer: modelContainer
                )
                BookOpenCache.shared.store(
                    newSession,
                    for: cacheKey,
                    onEvict: { await newSession.close() }
                )
                return newSession
            }
            guard let newSession = loaded as? EPUBReaderSession else { return }
            parser = newSession.parser
            viewModel = newSession.viewModel
            session = newSession
        }
        .onDisappear {
            // Bug #252 / GH #1089: a cached book stays open so a re-entry
            // renders immediately. `EPUBReaderSession.close()` is idempotent,
            // so this is safe even when the cache already evicted the entry.
            guard let session else { return }
            let stillCached = BookOpenCache.shared.contains(fingerprint.canonicalKey)
            let bgTaskID = UIApplication.shared.beginBackgroundTask(
                expirationHandler: nil
            )
            Task {
                // Position first, unconditionally: a cached book skips
                // `close()`, and `close()` was the only thing that flushed the
                // debounced scroll position — leaving the reader within two
                // seconds of a scroll wrote nothing.
                await session.viewModel.persistPositionNow()
                if !stillCached {
                    await session.close()
                }
                if bgTaskID != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskID)
                }
            }
        }
        .onDisappear {
            BookOpenCache.shared.clearActiveBook(ifMatching: fingerprint.canonicalKey)
            BookOpenCache.shared.releaseDeferred(for: fingerprint.canonicalKey)
        }
    }
}

/// Keeps an EPUB book's parser and view model paired for `BookOpenCache`.
/// The parser has to stay open for the cached model to be reusable, so both
/// are cached (and closed) as one unit.
@MainActor
final class EPUBReaderSession {
    let viewModel: EPUBReaderViewModel
    let parser: EPUBParser
    private var closed = false

    init(viewModel: EPUBReaderViewModel, parser: EPUBParser) {
        self.viewModel = viewModel
        self.parser = parser
    }

    /// Ends the reading session and closes the parser, at most once. Both the
    /// cache eviction and the host's `onDisappear` call this, so it has to be
    /// idempotent: closing a parser twice throws `.notOpen`.
    func close() async {
        guard !closed else { return }
        closed = true
        await viewModel.close()
    }

    /// Whether this session has already been closed.
    var isClosed: Bool { closed }
}

/// Owns FoliateReaderViewModel lifecycle for AZW3/MOBI books.
/// Creates persistence dependencies and loads saved position before presenting the container.
struct FoliateReaderHost: View {
    let fileURL: URL
    let fingerprint: DocumentFingerprint
    let modelContainer: ModelContainer
    let settingsStore: ReaderSettingsStore
    let ttsService: TTSService

    @State private var viewModel: FoliateReaderViewModel?
    /// Saved CFI from the last reading session, loaded from persistence.
    @State private var lastLocationCFI: String?

    var body: some View {
        Group {
            if let viewModel {
                FoliateReaderContainerView(
                    fileURL: fileURL,
                    viewModel: viewModel,
                    settingsStore: settingsStore,
                    modelContainer: modelContainer,
                    ttsService: ttsService,
                    lastLocationCFI: lastLocationCFI
                )
            } else {
                ProgressView(L10n.text("reader.opening.book"))
            }
        }
        .task {
            guard viewModel == nil else { return }
            // Reopening a book in this session reuses the loaded model instead
            // of parsing the file again.
            let cacheKey = fingerprint.canonicalKey
            BookOpenCache.shared.setActiveBook(cacheKey)
            if let cached = BookOpenCache.shared.value(
                for: cacheKey, as: FoliateReaderSession.self
            ) {
                viewModel = cached.viewModel
                // A fresh WebView is created on every mount and needs a CFI to
                // position itself. The model's live CFI is the authority — the
                // session field is only a fallback for the moment before the
                // first relocate arrives.
                lastLocationCFI = cached.viewModel.currentCFI ?? cached.lastLocationCFI
                return
            }
            let persistence = PersistenceActor(modelContainer: modelContainer)

            // Load saved position before creating ViewModel.
            if let savedPosition = try? await persistence.loadPosition(
                bookFingerprintKey: fingerprint.canonicalKey
            ) {
                lastLocationCFI = savedPosition.cfi
            }

            let loaded = await BookOpenCache.shared.loadIfNeeded(cacheKey) {
                let session = ReaderModelFactory.makeFoliate(
                    fingerprint: fingerprint,
                    modelContainer: modelContainer,
                    lastLocationCFI: lastLocationCFI
                )
                BookOpenCache.shared.store(session, for: cacheKey)
                return session
            }
            guard let cached = loaded as? FoliateReaderSession else { return }
            viewModel = cached.viewModel
        }
        .onDisappear {
            BookOpenCache.shared.clearActiveBook(ifMatching: fingerprint.canonicalKey)
            BookOpenCache.shared.releaseDeferred(for: fingerprint.canonicalKey)
        }
    }
}
/// Keeps an AZW3/MOBI book's model and last known position together for
/// `BookOpenCache`. A fresh WebView needs a CFI to position itself, so the
/// position has to survive alongside the model.
@MainActor
final class FoliateReaderSession {
    let viewModel: FoliateReaderViewModel
    var lastLocationCFI: String?

    init(viewModel: FoliateReaderViewModel, lastLocationCFI: String?) {
        self.viewModel = viewModel
        self.lastLocationCFI = lastLocationCFI
    }
}
#endif
