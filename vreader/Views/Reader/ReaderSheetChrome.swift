// Purpose: Feature #60 visual-identity v2 (WI-10) — the reusable sheet
// chrome shared by the 5 re-skinned app sheets (Display / TOC /
// Annotations / AI / App Settings). Mirrors the design bundle's `Sheet`
// wrapper component.
//
// Layout pinned to `dev-docs/designs/vreader-fidelity-v1/project/
// vreader-panels.jsx` (`Sheet`):
//   - 22pt rounded top corners.
//   - theme-aware surface — `#222020` for dark-family themes, `#fcf8f0`
//     for light-family themes (design's `t.isDark ? '#222020' :
//     '#fcf8f0'`).
//   - an optional title bar with a centred 17pt Source Serif 4 title
//     and `leading` / `trailing` 50pt slots, divided from the body by
//     a 0.5pt hairline.
//   - a scrollable body region.
//
// Key decisions:
// - **The slide-up + drag grabber come from SwiftUI's own `.sheet` +
//   `.presentationDragIndicator(.visible)`.** The design's `Sheet`
//   re-implements the platform sheet for the web; on iOS the platform
//   already provides the slide-up animation, the dimmed backdrop, and
//   the drag grabber. This component supplies only what the platform
//   sheet does NOT: the design's title bar and theme-tinted surface.
//   Re-drawing a grabber would double it against the system one.
// - **Theme is an input.** Reader sheets pass the book's
//   `ReaderThemeV2`; the App Settings sheet (presented from the
//   non-theme-switchable Library) passes `.paper`, matching the
//   design's `SettingsSheet` default (`theme || THEMES.paper`).
// - **`titleBar` is optional** — the AI sheet draws its own custom
//   header (sparkle avatar) so it omits the standard title bar, exactly
//   as the design's `AISheet` does.
//
// @coordinates-with: ReaderSettingsPanel.swift, TOCSheet.swift,
//   HighlightsSheet.swift, AIReaderPanel.swift, SettingsView.swift,
//   ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

import SwiftUI

/// Shared sheet chrome — a theme-tinted surface with an optional
/// design title bar and a scrollable body. Wraps the content of the
/// 5 feature-#60 re-skinned sheets.
struct ReaderSheetChrome<Body: View, Leading: View, Trailing: View>: View {
    /// Visual-identity-v2 theme tokens for the sheet surface + ink.
    let theme: ReaderThemeV2
    /// Centred title — when nil, the title bar is omitted entirely
    /// (the AI sheet draws its own header).
    let title: String?
    /// Leading title-bar slot — a 50pt-wide region (e.g. an action
    /// button). Defaults to empty.
    let leading: Leading
    /// Trailing title-bar slot — a 50pt-wide region (e.g. a Done or
    /// Share button). Defaults to empty — and when empty, if `onClose`
    /// is provided, the design's default circular close button fills
    /// the slot (`vreader-panels.jsx` `Sheet`'s `trailing || <button>`).
    let trailing: Trailing
    /// Optional explicit-close action. When set and `trailing` is the
    /// empty default, the title bar shows the design's circular close
    /// button — matching the design `Sheet`'s fallback affordance.
    let onClose: (() -> Void)?
    /// Accessibility identifier for the default close button. Callers that
    /// had their own identifier before switching to this shared button pass
    /// it here so existing UI tests keep resolving.
    let closeAccessibilityIdentifier: String
    /// The scrollable sheet body.
    @ViewBuilder let content: () -> Body

    init(
        theme: ReaderThemeV2,
        title: String?,
        onClose: (() -> Void)? = nil,
        closeAccessibilityIdentifier: String = "sheetCloseButton",
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Body
    ) {
        self.theme = theme
        self.title = title
        self.onClose = onClose
        self.closeAccessibilityIdentifier = closeAccessibilityIdentifier
        self.leading = leading()
        self.trailing = trailing()
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            if let title {
                titleBar(title)
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Native Liquid Glass: no painted chrome. The system sheet draws its
        // own glass + rounded top, and the scrolled List/Form inside keeps its
        // native grouped glass — nothing here overrides either.
    }

    // MARK: - Title bar

    /// The design's title bar: a 50pt leading slot, a centred 17pt
    /// Source Serif 4 title, a 50pt trailing slot, and a 0.5pt
    /// hairline beneath.
    private func titleBar(_ title: String) -> some View {
        HStack(spacing: 0) {
            leading
                .frame(width: 50, alignment: .leading)
            Text(title)
                .font(Font(ReaderTypography.body(for: .sourceSerif4, size: 17)))
                .fontWeight(.semibold)
                .foregroundStyle(Color(theme.inkColor))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
            trailingSlot
                .frame(width: 50, alignment: .trailing)
                // Sheets below draw cards at a 16pt edge; the bar's own inset is
                // 18. Pull the trailing slot out by the difference so the close
                // button's right edge sits on the same line as the cards.
                .padding(.trailing, -2)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 12)
        // Native Liquid Glass: no paint — the system sheet's own glass shows
        // through, and the title sits directly on it.
    }

    /// The trailing title-bar slot. A caller-supplied `trailing` view
    /// takes precedence; otherwise, when `onClose` is set, the design's
    /// default circular close button fills the slot (the design
    /// `Sheet`'s `trailing || <close button>` fallback).
    @ViewBuilder
    private var trailingSlot: some View {
        if Trailing.self == EmptyView.self, let onClose {
            closeButton(onClose, identifier: closeAccessibilityIdentifier)
        } else {
            trailing
        }
    }

    /// The design's default sheet close button — a 28pt circular
    /// faint-wash disc with an `xmark` glyph (`vreader-panels.jsx`
    /// `Sheet`).
    private func closeButton(_ action: @escaping () -> Void, identifier: String) -> some View {
        Button(action: action) {
            // 44pt is the button; 30pt is the glass disc drawn inside it.
            // A `contentShape` on the image itself cannot grow the button's
            // own layout, so the extra target has to be an outer frame.
            ZStack {
                Color.clear
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(closeGlyphColor)
                    .frame(width: 30, height: 30)
                    .background(
                        // A clear glass disc over the sheet's near-white
                        // surface has nothing to refract and read as an empty
                        // ring. A faint wash gives the disc an edge; the glass
                        // on top supplies the highlight and the press effect.
                        Circle().fill(closeDiscWash)
                    )
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.text("reader.close")))
        .accessibilityIdentifier(identifier)
    }

    /// The glyph keeps the design's red but loses a step of chroma: pure
    /// `Color.red` on a white glass disc reads as an alert rather than a
    /// close affordance.
    private var closeGlyphColor: Color {
        theme.isDark ? Color(red: 1.0, green: 0.42, blue: 0.40) : Color(red: 0.82, green: 0.26, blue: 0.24)
    }

    private var closeDiscWash: Color {
        theme.isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }
}

// MARK: - Sheet surface token

extension ReaderThemeV2 {
    /// Sheet surface fill — the design's `Sheet` uses a hardcoded
    /// `#222020` for the dark-family themes and `#fcf8f0` for the
    /// light-family themes (`vreader-panels.jsx`: `t.isDark ?
    /// '#222020' : '#fcf8f0'`). Distinct from `paperColor` /
    /// `chromeColor` because a sheet floats above everything and the
    /// design gives it its own elevation tint.
    var sheetSurfaceColor: UIColor {
        isDark
            ? UIColor(red: 0x22 / 255, green: 0x20 / 255, blue: 0x20 / 255, alpha: 1)
            : UIColor(red: 0xfc / 255, green: 0xf8 / 255, blue: 0xf0 / 255, alpha: 1)
    }

    /// Grouped-section card fill — the surface the design's `SettingsSheet`
    /// draws BEHIND each group of rows, elevated above `sheetSurfaceColor`
    /// (`vreader-panels.jsx`: card `background: t.isDark ?
    /// 'rgba(255,255,255,0.04)' : '#fff'`). App Settings pins the light
    /// `.paper` theme, so without this the grouped `Section` rows fall
    /// through to the appearance-aware system
    /// `secondarySystemGroupedBackground` — charcoal in Dark Mode, which
    /// renders the near-black `.paper` row labels nearly invisible
    /// (Bug #297 / GH #1328). Set as each Section's `.listRowBackground`.
    var sheetCardSurfaceColor: UIColor {
        isDark
            ? UIColor(white: 1, alpha: 0.04)
            : UIColor(red: 1, green: 1, blue: 1, alpha: 1)
    }

    /// The neutral wash a designed card is filled with.
    ///
    /// Cards in the reader sheets had each picked their own surface — a Liquid
    /// Glass plate here, an accent tint there — so four panels above the same
    /// sheet glass looked like four different apps. Rows get a hairline
    /// (`ruleColor`); a card that genuinely raises itself above the rows (the
    /// AI summary's result block) fills with this. One token, so a panel added
    /// later cannot invent a fifth surface.
    var cardWashColor: Color {
        isDark
            ? Color.white.opacity(0.07)
            : Color.black.opacity(0.05)
    }
}
