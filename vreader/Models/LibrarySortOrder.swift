// Purpose: Sort options for the library view.

/// Available sort orders for the library book list.
enum LibrarySortOrder: String, Sendable, CaseIterable, Identifiable {
    case title
    case addedAt
    case lastReadAt
    case totalReadingTime

    var id: String { rawValue }

    /// Human-readable label for display in sort picker.
    var label: String {
        switch self {
        case .title: return L10n.text("librarysortorder.swift.title")
        case .addedAt: return L10n.text("librarysortorder.swift.date.added")
        case .lastReadAt: return L10n.text("librarysortorder.swift.last.read")
        case .totalReadingTime: return L10n.text("librarysortorder.swift.reading.time")
        }
    }
}
