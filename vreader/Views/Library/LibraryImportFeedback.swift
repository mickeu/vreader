// Purpose: Coalesces successful book imports into one lightweight, localized
// library confirmation. Keeping the queue here prevents batch imports and
// share-sheet bursts from presenting multiple alerts at once.

import Foundation

@MainActor
@Observable
final class LibraryImportFeedback {
    private(set) var message: String?
    private var pendingTitles: [String] = []
    private var dismissTask: Task<Void, Never>?

    deinit {
        dismissTask?.cancel()
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        message = nil
        presentPendingBatchIfNeeded()
    }

    func enqueue(title: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        pendingTitles.append(trimmedTitle.isEmpty ? L10n.text("book.untitled") : trimmedTitle)
        schedulePresentation()
    }

    private func schedulePresentation() {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            // A short debounce lets a picker batch / share burst settle into
            // one confirmation instead of flashing a prompt for every file.
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            self?.presentPendingBatch()
        }
    }

    private func presentPendingBatch() {
        guard message == nil, !pendingTitles.isEmpty else { return }
        let titles = pendingTitles
        pendingTitles.removeAll()
        let title = titles.count == 1
            ? titles[0]
            : String.localizedStringWithFormat(
                L10n.text("library.import.added.batch"),
                Int64(titles.count)
            )
        message = String.localizedStringWithFormat(
            L10n.text("library.import.added"),
            title
        )

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}
