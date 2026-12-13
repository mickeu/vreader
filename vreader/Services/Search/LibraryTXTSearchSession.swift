// Purpose: Performs one cancellable, generation-isolated library TXT search.
//
// The search is deliberately book-granular: a result may be published as soon
// as its book finishes, while a stale generation is discarded before it can
// alter the visible result set.

import Foundation

struct LibraryTXTSearchBook: Sendable, Equatable, Identifiable {
    let book: LibraryBookItem
    let fingerprint: DocumentFingerprint

    var id: String { book.fingerprintKey }
}

struct LibraryTXTSearchResult: Sendable, Equatable, Identifiable {
    let book: LibraryBookItem
    let results: [SearchResult]

    var id: String { book.fingerprintKey }
}

struct LibraryTXTSearchProgress: Sendable, Equatable {
    let completed: Int
    let total: Int
    let matchedBooks: [LibraryTXTSearchResult]
    let oversizedIDs: Set<String>
    let unavailableIDs: Set<String>

    var fraction: Double {
        guard total > 0 else { return 1 }
        return Double(completed) / Double(total)
    }
}

actor LibraryTXTSearchSession {
    private struct State {
        var completedIDs: Set<String> = []
        var newResultIDs: Set<String> = []
        var displayedIDs: Set<String> = []
        var oversizedIDs: Set<String> = []
        var unavailableIDs: Set<String> = []
        var remaining: [LibraryTXTSearchBook] = []
        var resultsByID: [String: LibraryTXTSearchResult] = [:]
    }

    private let runID: UInt64
    private let query: String
    private let backend: any LibrarySearchBackend
    private let maximumFileBytes: Int64
    private var state = State()

    init(
        runID: UInt64,
        query: String,
        books: [LibraryTXTSearchBook],
        backend: any LibrarySearchBackend,
        maximumFileBytes: Int64 = 32 * 1024 * 1024
    ) {
        self.runID = runID
        self.query = query
        self.backend = backend
        self.maximumFileBytes = maximumFileBytes
        state.remaining = books
    }

    /// The stream's producer lives on this actor for its whole life.
    ///
    /// `AsyncStream`'s builder closure is not actor-isolated, so a `Task`
    /// started inside it would touch `state` from outside the actor. Building
    /// the stream with `makeStream` and starting the loop in an isolated
    /// method keeps every read of `state` on the actor, and `onTermination`
    /// ties the producer's lifetime to the consumer: a cancelled search stops
    /// mining books instead of running to the end for nobody.
    func run() -> AsyncStream<(UInt64, LibraryTXTSearchProgress)> {
        let (stream, continuation) = AsyncStream<(UInt64, LibraryTXTSearchProgress)>.makeStream()
        let producer = Task { [weak self] in
            guard let self else {
                continuation.finish()
                return
            }
            await self.produce(into: continuation)
        }
        continuation.onTermination = { @Sendable _ in producer.cancel() }
        return stream
    }

    private func produce(
        into continuation: AsyncStream<(UInt64, LibraryTXTSearchProgress)>.Continuation
    ) async {
        while !state.remaining.isEmpty, !Task.isCancelled {
            let book = state.remaining.removeFirst()
            await search(book)
            continuation.yield((runID, publish()))
        }
        continuation.finish()
    }

    private func search(_ entry: LibraryTXTSearchBook) async {
        let id = entry.id
        defer { state.completedIDs.insert(id) }

        guard entry.book.isReadable else {
            state.unavailableIDs.insert(id)
            return
        }
        guard entry.book.fileByteCount <= maximumFileBytes else {
            state.oversizedIDs.insert(id)
            return
        }

        let indexState = await backend.indexState(fingerprintKey: id)
        switch LibraryBookSearchGate.evaluate(
            format: entry.fingerprint.format.rawValue,
            state: indexState
        ) {
        case .searchable(restoreOffsets: let offsets):
            if let offsets {
                await backend.restoreSegmentOffsets(fingerprint: entry.fingerprint, offsets: offsets)
            }
            do {
                let page = try await backend.search(query: query, fingerprint: entry.fingerprint, limit: 20)
                guard !page.results.isEmpty else { return }
                state.resultsByID[id] = LibraryTXTSearchResult(book: entry.book, results: page.results)
                state.newResultIDs.insert(id)
            } catch {
                state.unavailableIDs.insert(id)
            }
        case .excluded:
            state.unavailableIDs.insert(id)
        }
    }

    private func publish() -> LibraryTXTSearchProgress {
        let newIDs = state.newResultIDs.subtracting(state.displayedIDs)
        state.displayedIDs.formUnion(newIDs)
        state.newResultIDs.removeAll()
        let books = state.displayedIDs.compactMap { state.resultsByID[$0] }
        return LibraryTXTSearchProgress(
            completed: state.completedIDs.count,
            total: state.completedIDs.count + state.remaining.count,
            matchedBooks: books,
            oversizedIDs: state.oversizedIDs,
            unavailableIDs: state.unavailableIDs
        )
    }
}
