// Purpose: Builds a book's reader view model from persistence alone, without
// a view. Shared by the reader hosts (when the user opens a book) and by
// `BookPrewarmer` (when the library warms the next book), so a warmed entry is
// exactly what the reader would have built itself.
//
// Key decisions:
// - One factory per format, mirroring the host's `.task` construction. Keeping
//   them here rather than in the hosts is what makes prewarming possible at
//   all: the host code builds models inside a `View`, which cannot run in the
//   background.
// - EPUB returns the paired session (view model + parser), because the parser
//   has to stay open for the model to be reusable.
//
// @coordinates-with ReaderFormatHosts.swift, BookPrewarmer.swift

#if canImport(UIKit)
import Foundation
import SwiftData

/// Builds reader view models for one book, off the view tree.
@MainActor
enum ReaderModelFactory {
    /// The persistence stack a reader uses for position and session tracking.
    private static func makeSupport(
        modelContainer: ModelContainer
    ) -> (persistence: PersistenceActor, tracker: ReadingSessionTracker) {
        let persistence = PersistenceActor(modelContainer: modelContainer)
        let tracker = ReadingSessionTracker(
            clock: SystemClock(),
            store: SwiftDataSessionStore(modelContainer: modelContainer),
            deviceId: ReaderContainerView.deviceId
        )
        return (persistence, tracker)
    }

    static func makeTXT(
        fingerprint: DocumentFingerprint,
        modelContainer: ModelContainer
    ) -> TXTReaderViewModel {
        let support = makeSupport(modelContainer: modelContainer)
        return TXTReaderViewModel(
            bookFingerprint: fingerprint,
            txtService: TXTService(),
            positionStore: support.persistence,
            sessionTracker: support.tracker,
            deviceId: ReaderContainerView.deviceId
        )
    }

    static func makeMD(
        fingerprint: DocumentFingerprint,
        modelContainer: ModelContainer
    ) -> MDReaderViewModel {
        let support = makeSupport(modelContainer: modelContainer)
        return MDReaderViewModel(
            bookFingerprint: fingerprint,
            parser: MDParser(),
            positionStore: support.persistence,
            sessionTracker: support.tracker,
            deviceId: ReaderContainerView.deviceId
        )
    }

    static func makePDF(
        fingerprint: DocumentFingerprint,
        modelContainer: ModelContainer
    ) -> PDFReaderViewModel {
        let support = makeSupport(modelContainer: modelContainer)
        return PDFReaderViewModel(
            bookFingerprint: fingerprint,
            positionStore: support.persistence,
            sessionTracker: support.tracker,
            deviceId: ReaderContainerView.deviceId
        )
    }

    static func makeEPUB(
        fingerprint: DocumentFingerprint,
        modelContainer: ModelContainer
    ) -> EPUBReaderSession {
        let support = makeSupport(modelContainer: modelContainer)
        let parser = EPUBParser()
        let viewModel = EPUBReaderViewModel(
            bookFingerprint: fingerprint,
            parser: parser,
            positionStore: support.persistence,
            sessionTracker: support.tracker,
            deviceId: ReaderContainerView.deviceId
        )
        return EPUBReaderSession(viewModel: viewModel, parser: parser)
    }

    static func makeFoliate(
        fingerprint: DocumentFingerprint,
        modelContainer: ModelContainer,
        lastLocationCFI: String?
    ) -> FoliateReaderSession {
        let support = makeSupport(modelContainer: modelContainer)
        let viewModel = FoliateReaderViewModel(
            bookFingerprint: fingerprint,
            positionStore: support.persistence,
            sessionTracker: support.tracker,
            deviceId: ReaderContainerView.deviceId
        )
        return FoliateReaderSession(
            viewModel: viewModel,
            lastLocationCFI: lastLocationCFI
        )
    }
}
#endif