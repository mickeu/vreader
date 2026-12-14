// Purpose: Bottom chrome, progress-bar helpers, and seek handling for
// EPUBReaderContainerView. Feature #60 WI-6b swapped the legacy
// ReadingProgressBar + chapter-nav row for the shared `ReaderBottomChrome`.
//
// @coordinates-with: EPUBReaderContainerView.swift, EPUBProgressCalculator.swift,
//   ReaderBottomChrome.swift, EPUBReaderViewModel.swift

#if canImport(UIKit)
import SwiftUI

extension EPUBReaderContainerView {

    /// Feature #60 WI-6b: shared bottom chrome (scrubber + labels +
    /// Contents/Notes/Display/AI toolbar) replaces the legacy
    /// ReadingProgressBar + chapter-navigation row. Chapter prev/next
    /// relocates to the Contents (TOC) toolbar button per the v2
    /// design; the "Chapter X of Y" position shows in the leading
    /// label. The offset-based `navigateChapter` / `currentChapterTitle`
    /// helpers were removed with the prev/next buttons — they had no
    /// other caller (scrubber seeks go through `handleProgressSeek`).
    @ViewBuilder
    var bottomOverlay: some View {
        // Bug #214 / GH #834: do NOT apply a container `.accessibilityIdentifier`
        // here. A container identifier on `ReaderBottomChrome` propagates
        // onto every descendant accessibility element, overriding the
        // toolbar buttons' own identifiers (`readerDisplayButton` /
        // `readerNotesButton` — set inside `ReaderBottomChrome`) so XCUITest
        // cannot resolve them. TXT/MDReaderContainerView mount the same
        // chrome with no wrapping identifier; EPUB/PDF now match. The
        // former `epubBottomOverlay` identifier had no test consumer.
        ReaderBottomChrome(
            // Resolve against the live colour scheme, exactly as the Readium
            // (paged) host does: `effectiveTheme` alone returns the stored
            // theme, so in a dark system with a light theme picked the card's
            // icons (ink) and labels (sub) rendered dark-on-dark and vanished.
            theme: settingsStore?.effectiveTheme(for: colorScheme) ?? ReaderPalette.default,
            progress: $readingProgress,
            onSeek: { handleProgressSeek($0) },
            discreteSteps: epubDiscreteSteps,
            leadingLabel: epubProgressLabel ?? "",
            // Feature #101: the trailing slot is the pages readout ("Chapter
            // N of M" — the legacy-EPUB plan contract); session time lives
            // inside the time readout.
            trailingLabel: epubProgressLabel ?? "",
            timeTrailingLabel: viewModel.timeReadoutDisplay,
            chapterLine: epubChapterLine,
            bookFingerprintKey: viewModel.bookFingerprintKey,
            perBookBaseURL: PerBookSettingsStore.baseURL,
        )
    }

    private var epubChapterLine: ChapterLine? {
        guard let meta = viewModel.metadata, meta.spineCount > 0 else { return nil }
        let index = viewModel.currentSpineIndex
        guard meta.spineItems.indices.contains(index) else { return nil }
        return ChapterLine(
            percent: ScrollProgressHelper.percentageLabel(readingProgress),
            pages: epubProgressLabel ?? (meta.spineCount > 0 ? "\(min(index + 1, meta.spineCount)) / \(meta.spineCount)" : ""),
            // The parser already resolved a nav title per spine item and falls
            // back to "Section N"; the href is a file name and belongs nowhere
            // a reader can see. An untitled section still needs a label, so the
            // number stands in — never the file name.
            title: meta.spineItems[index].title
                ?? "Section \(index + 1)",
            onPrevious: { navigateToEPUBChapter(at: index - 1) },
            onNext: { navigateToEPUBChapter(at: index + 1) },
            canGoPrevious: index > 0,
            canGoNext: index + 1 < meta.spineCount
        )
    }

    private func navigateToEPUBChapter(at index: Int) {
        guard let meta = viewModel.metadata, meta.spineItems.indices.contains(index) else { return }
        handleProgressSeek(Double(index) / Double(meta.spineCount))
    }

    // MARK: - Progress Bar

    /// Discrete steps for the progress bar: spine count for multi-chapter, nil for single/empty.
    var epubDiscreteSteps: Int? {
        guard let meta = viewModel.metadata else { return nil }
        return EPUBProgressCalculator.discreteSteps(totalSpineItems: meta.spineCount)
    }

    /// "Chapter X of Y" label for the progress bar, or nil if no metadata.
    var epubProgressLabel: String? {
        guard let meta = viewModel.metadata else { return nil }
        return EPUBProgressCalculator.label(
            spineIndex: viewModel.currentSpineIndex,
            totalSpineItems: meta.spineCount
        )
    }

    // MARK: - Seek

    /// Handles seeking from the progress bar scrubber.
    /// Maps the seek value to a spine index and scroll fraction, then navigates there.
    func handleProgressSeek(_ seekValue: Double) {
        guard let meta = viewModel.metadata,
              let base = resourceBase,
              meta.spineCount > 0 else { return }
        let target = EPUBProgressCalculator.seekTarget(
            seekValue: seekValue,
            totalSpineItems: meta.spineCount
        )
        let targetIndex = target.spineIndex
        guard targetIndex >= 0, targetIndex < meta.spineItems.count else { return }

        viewModel.navigateToSpine(index: targetIndex)
        webViewError = nil
        // Bug #165 / GH #489 (audit round-1 finding [1] High): a pending
        // backward-chapter-wrap intent must NOT bleed into an unrelated
        // scrubber seek. The dedicated entry point names the call-site
        // intent for grep-precision in future audits.
        chapterWrapPendingTarget.cancelBecauseUnrelatedNavigationStarted()

        let href = meta.spineItems[targetIndex].href
        Task { await ensureChapterExtracted(href: href) } // bug #102
        // Apply scrollFraction so EPUBWebViewBridge scrolls within the chapter
        seekScrollFraction = target.scrollFraction
        contentURL = base.appendingPathComponent(href)
        readingProgress = seekValue
    }
}
#endif
