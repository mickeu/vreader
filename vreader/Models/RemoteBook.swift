// Purpose: Persisted shelf and reading-position state for a web BookSource title.

import Foundation
import SwiftData

/// A remotely hosted book discovered through a `BookSource`.
/// Kept independent from `Book` so imported-file schema and relationships remain unchanged.
@Model
final class RemoteBook {
    @Attribute(.unique) var identityKey: String
    var sourceID: String
    var sourceName: String
    var bookDetailURL: String
    var title: String
    var author: String?
    var coverURL: String?
    var lastChapterURL: String?
    var lastChapterIndex: Int
    /// Paragraph-based reading anchor. `-1` means the legacy pixel offset has not yet been migrated.
    var readingParagraphIndex: Int
    /// Normalized 0...1 position inside `readingParagraphIndex`.
    var readingParagraphProgress: Double
    /// Legacy pixel offset retained for existing stores; new writes use the paragraph anchor.
    var readingOffset: Double
    var updatedAt: Date
    var isInShelf: Bool

    init(
        sourceID: String,
        sourceName: String,
        bookDetailURL: String,
        title: String,
        author: String? = nil,
        coverURL: String? = nil,
        lastChapterURL: String? = nil,
        lastChapterIndex: Int = 0,
        readingParagraphIndex: Int = -1,
        readingParagraphProgress: Double = 0,
        readingOffset: Double = 0,
        updatedAt: Date = .now,
        isInShelf: Bool = true
    ) {
        self.identityKey = Self.makeIdentityKey(sourceID: sourceID, bookDetailURL: bookDetailURL)
        self.sourceID = sourceID
        self.sourceName = sourceName
        self.bookDetailURL = bookDetailURL
        self.title = title
        self.author = author
        self.coverURL = coverURL
        self.lastChapterURL = lastChapterURL
        self.lastChapterIndex = lastChapterIndex
        self.readingParagraphIndex = readingParagraphIndex
        self.readingParagraphProgress = readingParagraphProgress
        self.readingOffset = readingOffset
        self.updatedAt = updatedAt
        self.isInShelf = isInShelf
    }

    static func makeIdentityKey(sourceID: String, bookDetailURL: String) -> String {
        "\(sourceID)|\(bookDetailURL)"
    }
}
