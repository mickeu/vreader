// Purpose: Feature #60 WI-6b — re-skinned bottom reader chrome. A
// shared overlay carrying the progress scrubber, the two end-aligned
// position labels, and the 4-button toolbar (Contents / Notes /
// Display / AI). Replaces the legacy `ReadingProgressBar` +
// `ReaderBottomOverlay` pair inside each paginated format container
// (TXT / MD / EPUB / PDF). Foliate (AZW3/MOBI) keeps its own bottom
// overlay — plan #60 Risk (f).
//
// Layout mirrors `dev-docs/designs/vreader-fidelity-v1/project/vreader-reader.jsx`
// `ReaderBottomChrome`. The toolbar buttons post the WI-6b reader
// notifications (`.readerOpenContents` / `.readerOpenNotes` /
// `.readerOpenDisplay` / `.readerOpenAI`) rather than taking handler
// closures, so the chrome composes inside any container with no
// closure plumbing through the per-format host views.
//
// @coordinates-with: ReaderTopChrome.swift, ReaderChromeButton.swift,
//   ReaderPalette.swift, ReadingProgressBar.swift (reused clamp/snap
//   statics), ReaderNotifications.swift, ReaderContainerView.swift
//   (observes the toolbar notifications)

import SwiftUI

/// Re-skinned bottom reader chrome (Feature #60 WI-6b). Composed inside
/// each paginated format container with that format's own `progress`
/// binding + `onSeek` closure.
/// The chapter strip under the metrics: where the reader is, and the two
/// actions that move a whole chapter at a time.
struct ChapterLine: Equatable {
    /// "5%" — position through the whole book.
    let percent: String
    /// "第 3 页 / 共 30 页" — position inside the chapter.
    let pages: String
    /// The chapter's own title, e.g. "第 26 章 肖师弟好久不见！".
    let title: String
    let onPrevious: () -> Void
    let onNext: () -> Void
    /// False on the first page of the first chapter: the chevron dims and
    /// does nothing rather than pretending there is a chapter before it.
    let canGoPrevious: Bool
    let canGoNext: Bool

    static func == (lhs: ChapterLine, rhs: ChapterLine) -> Bool {
        lhs.percent == rhs.percent
            && lhs.pages == rhs.pages
            && lhs.title == rhs.title
            && lhs.canGoPrevious == rhs.canGoPrevious
            && lhs.canGoNext == rhs.canGoNext
    }
}

struct ReaderBottomChrome: View {
    /// Visual-identity-v2 theme tokens for the active book.
    let theme: ReaderPalette
    /// Reading progress, 0...1. Two-way so the scrubber thumb tracks
    /// programmatic position changes (page turns) as well as drags.
    /// Kept for the call sites that still pass it; the scrubber is gone.
    @Binding var progress: Double
    /// Called with the resolved (clamped + step-snapped) fraction when
    /// the user scrubs.
    /// Kept for API compatibility (scrubber removed).
    let onSeek: (Double) -> Void
    /// Discrete seek granularity — e.g. PDF page count so the scrubber
    /// snaps to page boundaries. `nil` for continuous (TXT / MD / EPUB).
    var discreteSteps: Int? = nil
    /// Leading position label under the scrubber (e.g. "Page 3" or
    /// "45%"). Format-supplied — the design's "Page N" is one instance.
    let leadingLabel: String
    /// Trailing PAGES readout (e.g. "414 pages left in book",
    /// "Chapter 8 of 54", a percent) — the default readout. Feature #101:
    /// session time no longer lives here; it moved inside the time readout.
    let trailingLabel: String

    /// Feature #101: the combined time readout
    /// ("12m read · 6h 40m total"). nil until session time accrues and the
    /// book totals attach — the trailing label pins the pages readout and
    /// the tap is inert.
    var timeTrailingLabel: String? = nil

    /// The chapter line: book percentage + page position above, a chapter
    /// title flanked by the previous/next chapter actions below. `nil` where
    /// the format has no chapters (PDF); the plain readout is used instead.
    var chapterLine: ChapterLine? = nil

    /// Feature #101: the book key + per-book settings base URL for the
    /// persisted readout choice. nil (previews / non-book surfaces)
    /// disables persistence — the choice is session-local.
    var bookFingerprintKey: String? = nil
    var perBookBaseURL: URL? = nil

    /// Feature #101: the current readout. Seeded from the persisted
    /// per-book choice on appear; toggled by tapping the trailing label.
    @State private var metricsReadout: ReaderMetricsReadout = .pages

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            // A floating card, not a full-bleed band: 16pt in from both edges is
            // the system's own margin for grouped content, and the inset shape
            // is what makes it read as glass over the page rather than a bar
            // glued to the bottom.
            VStack(spacing: 10) {
                // Progress scrubber removed: the bottom bar carries the page
                // readout only (e.g. "12 / 240") plus the toolbar.
                if let chapterLine {
                    chapterStrip(chapterLine)
                } else {
                    metricsLine
                }
                toolbar
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            // Native Liquid Glass: the page shows through the chrome band
            // instead of a painted theme colour plus a drawn hairline. A
            // photo background still needs a dark scrim for contrast.
            .glassEffect(
                .regular,
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .padding(.horizontal, 16)
            // The card floats above the home indicator, not on it.
            .padding(.bottom, Self.bottomInset)
        }
    }

    // MARK: - Background

    // MARK: - Scrubber + labels

    /// Page readout only — the scrubber is gone by request.
    private var metricsLine: some View {
        HStack {
                Text(leadingLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                // Feature #101: the trailing label is a tap target cycling
                // page ↔ time readouts (design RTMetricsLine). It never
                // wraps; the leading label truncates instead.
                Button {
                    let next = metricsReadout.toggled(
                        hasTimeReadout: timeTrailingLabel != nil)
                    guard next != metricsReadout else { return }
                    metricsReadout = next
                    persistReadoutChoice(next)
                } label: {
                    Text(metricsReadout.displayLabel(
                        pages: trailingLabel, time: timeTrailingLabel))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                // Gate-4 r1 Medium: with no time readout the tap is inert —
                // suppress the pressed flash too, not just the cycle.
                .buttonStyle(MetricsReadoutButtonStyle(
                    theme: theme, showsPressedFill: timeTrailingLabel != nil))
                .layoutPriority(1)
                .accessibilityIdentifier("readerMetricsReadout")
            }
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(Color(theme.subColor))
            .onAppear { resolvePersistedReadout() }
            // Gate-4 r1 Medium: the chrome instance can be reused for a
            // different book (host swap under the same container) — re-resolve
            // the persisted choice when the book identity changes.
            .onChange(of: bookFingerprintKey) { resolvePersistedReadout() }
            .padding(.horizontal, 22)
    }

    /// Feature #101: seeds `metricsReadout` from the book's persisted choice
    /// (pages when absent / unknown / non-book surface).
    private func resolvePersistedReadout() {
        guard let bookFingerprintKey, let perBookBaseURL else {
            metricsReadout = .pages
            return
        }
        metricsReadout = ReaderMetricsReadout.resolve(
            persisted: PerBookSettingsStore.settings(
                for: bookFingerprintKey, baseURL: perBookBaseURL
            )?.metricsReadout)
    }

    /// Feature #101: persists the readout choice per book through the shared
    /// read-modify-write helper (Gate-2 M2 — never hand-merge the JSON).
    private func persistReadoutChoice(_ readout: ReaderMetricsReadout) {
        guard let bookFingerprintKey, let perBookBaseURL else { return }
        try? PerBookSettingsStore.update(
            for: bookFingerprintKey, baseURL: perBookBaseURL
        ) { $0.metricsReadout = readout.rawValue }
    }

    /// Position over the chapter, and a chapter title flanked by the actions
    /// that move a whole chapter at a time. The strip replaces the plain
    /// metrics line wherever the book has chapters.
    private func chapterStrip(_ line: ChapterLine) -> some View {
        VStack(spacing: 6) {
            // Numbers only — the separator is a layout concern, and a
            // hard-coded glyph between them is not translatable copy.
            (Text(verbatim: "\(line.percent)")
                + Text(verbatim: " · ")
                + Text(verbatim: "\(line.pages)"))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(Color(theme.subColor))
                .lineLimit(1)

            HStack(spacing: 8) {
                chapterStep(
                    systemImage: "chevron.left",
                    identifier: "readerPreviousChapter",
                    enabled: line.canGoPrevious,
                    action: line.onPrevious
                )
                Text(line.title)
                    .font(.system(size: 13))
                    .foregroundStyle(Color(theme.inkColor))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity)
                chapterStep(
                    systemImage: "chevron.right",
                    identifier: "readerNextChapter",
                    enabled: line.canGoNext,
                    action: line.onNext
                )
            }
        }
        .padding(.horizontal, 8)
    }

    private func chapterStep(
        systemImage: String,
        identifier: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(theme.subColor).opacity(enabled ? 1 : 0.3))
                .frame(width: 44, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 0) {
            ForEach(ReaderBottomChromeButton.allCases, id: \.self) { button in
                toolbarButton(button)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 4)
    }

    private func toolbarButton(_ button: ReaderBottomChromeButton) -> some View {
        // Per the design, a non-accent button draws its icon in `ink`
        // but its label in the dimmer `sub` token; the accent button
        // (AI) draws both in `accent`.
        let iconColor = button.isAccent ? Color(theme.accentColor) : Color(theme.inkColor)
        let labelColor = button.isAccent ? Color(theme.accentColor) : Color(theme.subColor)
        return Button {
            NotificationCenter.default.post(name: Self.notification(for: button), object: nil)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: Self.symbol(for: button))
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(iconColor)
                Text(Self.label(for: button))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(labelColor)
                    // Accessibility sizes must not wrap a 3-letter label into
                    // two lines and grow the card: shrink, never reflow.
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 4)
            // Touch target floor: the visible stack is ~43pt, just under the
            // 44pt minimum, and dynamic type could shrink the slack further.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(button.accessibilityIdentifier)
    }

    /// Measured height of the bar's own content: the metrics line, the 14pt
    /// gap, and a toolbar button (22pt glyph + 3pt gap + 10pt label + 4pt
    /// padding each side). The safe-area padding is added by callers, because
    /// only they know whether the bar floats over the home indicator.
    /// Room under the toolbar: the home-indicator inset plus a fixed gap, so
    /// the labels never touch the screen edge on a zero-inset layout.
    /// The bar keeps the home-indicator inset so its buttons stay above the
    /// system gesture area — text reaching the edge must not cost tappability.
    @MainActor static var bottomInset: CGFloat {
        // Space under the floating card: just clear of the home indicator.
        max(ReaderSafeAreaResolver.windowSafeAreaBottom, 8) + 6
    }

    /// What the PAGINATOR reserves under the last line when the bar is hidden.
    /// Deliberately no safe-area pad: the reader wants the text to run to the
    /// edge, which is what the empty band was.
    @MainActor static var textBottomReserve: CGFloat { 12 }

    @MainActor static var contentHeight: CGFloat {
        let metrics = UIFontMetrics(forTextStyle: .footnote)
            .scaledValue(for: UIFont.preferredFont(forTextStyle: .footnote).lineHeight)
        // CGFloat throughout: `metrics` is scaled and already fractional.
        let button: CGFloat = 22 + 3 + 10 + 8
        return 14 + metrics + 14 + button
    }

    /// 当前卡片实际高度：上下 10pt 内边距 + 章节条（11pt 文字 + 6pt 间距 +
    /// 30pt 步进按钮）+ 10pt 间距 + 44pt 工具栏。
    @MainActor static var cardHeight: CGFloat {
        let label = UIFontMetrics(forTextStyle: .footnote)
            .scaledValue(for: UIFont.preferredFont(forTextStyle: .footnote).lineHeight)
        return 10 + (max(label, 30) + 6 + 30) + 10 + 44 + 10
    }

    /// 卡片 + 卡片底部安全区（底栏显示时从屏幕底边向上占用的总高度）。
    @MainActor static var chromeHeight: CGFloat { cardHeight + bottomInset }

    // MARK: - Per-button mapping

    /// Toolbar notification posted on tap. `ReaderContainerView`
    /// observes all four and presents the matching sheet/panel.
    static func notification(for button: ReaderBottomChromeButton) -> Notification.Name {
        switch button {
        case .contents: return .readerOpenContents
        case .notes:    return .readerOpenNotes
        case .display:  return .readerOpenDisplay
        case .ai:       return .readerOpenAI
        }
    }

    private static func symbol(for button: ReaderBottomChromeButton) -> String {
        switch button {
        case .contents: return "list.bullet"
        case .notes:    return "highlighter"
        case .display:  return "textformat.size"
        case .ai:       return "sparkles"
        }
    }

    private static func label(for button: ReaderBottomChromeButton) -> String {
        switch button {
        case .contents: return L10n.text("reader.contents")
        case .notes:    return L10n.text("stats.notes")
        case .display:  return L10n.text("reader.settings")
        case .ai:       return "AI"
        }
    }
}

// (Feature #60 WI-6b `ReaderScrubber` and `ReaderToolbarActionObservers`
// moved to their own files for the ~300-line budget — see
// ReaderScrubber.swift / ReaderToolbarActionObservers.swift.)

/// Feature #101: the design's pressed state — a subtle rounded fill behind
/// the trailing label while the finger is down (RTMetricsLine `pressed`).
/// `showsPressedFill` is false while the tap is inert (no time readout) so
/// the pinned-pages state gives no pressed flash (Gate-4 r1 Medium).
private struct MetricsReadoutButtonStyle: ButtonStyle {
    let theme: ReaderPalette
    let showsPressedFill: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 7).fill(
                    configuration.isPressed && showsPressedFill
                        ? (theme.isDark
                            ? Color.white.opacity(0.08)
                            : Color.black.opacity(0.06))
                        : Color.clear
                )
            )
            .padding(.horizontal, -6)
            .padding(.vertical, -1)
    }
}
