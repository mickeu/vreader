import SwiftUI
import SwiftData

/// Rehydrates a persisted remote shelf row into the book-source detail/reader flow.
struct RemoteShelfReaderEntryView: View {
    let remoteBook: RemoteBook
    @Environment(\.modelContext) private var modelContext
    @Query private var sources: [BookSource]

    var body: some View {
        Group {
            if let source = sources.first(where: { $0.sourceURL == remoteBook.sourceID }) {
                RemoteBookDetailView(source: BookSourceSnapshot(from: source), bookURL: remoteBook.bookDetailURL,
                                     initialTitle: remoteBook.title, initialAuthor: remoteBook.author,
                                     initialCoverURL: remoteBook.coverURL,
                                     opensLastReadChapter: true)
            } else {
                ContentUnavailableView(L10n.text("booksource.source.unavailable"), systemImage: "exclamationmark.triangle")
            }
        }
    }
}
