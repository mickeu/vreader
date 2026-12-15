// Purpose: Feature #42 Phase 1 WI-6 — the pure, nonisolated Readium `Locator` ↔
// `VReaderLocator` envelope mapping pair for the Readium EPUB reader. Extracted
// from `ReadiumEPUBReaderViewModel.swift` to keep that file focused on the open
// lifecycle + debounced save/restore wiring; the mapping is a side-effect-free
// translation that unit-tests without a render.
//
// Key decisions:
// - Authoritative leg is `readiumLocatorJSON` — Readium's own deterministic
//   `jsonString()` (sorted keys, preserves href/type/locations). Decode back via
//   the symmetric `Locator(jsonString:)`.
// - The legacy `Locator` leg is intentionally lossy (href + progression only):
//   it exists so a flag-OFF reopen via the legacy engine's `loadPosition` can
//   resume at an approximate position. Full fidelity lives in the Readium leg.
// - `try?` everywhere — a serialization/decode failure degrades to nil, never
//   throws (the SwiftData-safe posture documented on `VReaderLocator`).
//
// WI-7 (preferences): adds the FULL `EPUBPreferences` mapping that translates
// vreader's existing reader settings — `ReaderPalette` + `TypographySettings` +
// `EPUBLayoutPreference` — into the preferences the Readium navigator applies
// live. Key decisions:
// - Theme: vreader's 5 themes collapse onto Readium's 3 bases (`paper → .light`,
//   system appearance, using semantic colors. Readium's
//   `EPUBSettings.effectiveBackgroundColor` is `backgroundColor ?? theme.bg`, so
//   the explicit color WINS over the base swatch — the base theme only seeds the
//   CSS class (selection/link tinting, image filter) while vreader's warm paper /
//   pure-black oled / photo overlay render faithfully. (`Color(uiColor:)` drops
//   alpha; bg/ink tokens are all alpha 1.0 so no loss.)
// - fontSize: Readium's `fontSize` is a MULTIPLIER (1.0 = 100% of the publisher
//   base), not an absolute pt. vreader's `TypographySettings.fontSize` default is
//   18pt, so we map `pt / 18 → multiplier` (18 → 1.0, 36 → 2.0, 12 → 0.66, 64 →
//   3.55). This is independent of the legacy engine's calibrated-px CSS injection
//   (a different model); a Phase-1 approximation refined by device verification.
// - lineHeight = `lineSpacing` (both are multipliers in compatible ranges).
// - fontFamily: `.system → nil` (publisher default), `.serif → .serif`,
//   `.monospace → .monospace`. Bundled custom faces map to the closest Readium
//   generic (`.sourceSerif4 → .serif`, `.inter → .sansSerif`) — registering the
//   .otf with the navigator's `fontFamilyDeclarations` (a file-serving
//   `CSSFontFamilyDeclaration`) is a documented Phase-1 follow-up.
// - publisherStyles = false so vreader's font/theme overrides actually apply over
//   the book's own CSS (Readium ignores most overrides when publisherStyles on).
// - pageMargins = 0 (the host owns the column width): the reader's own margins
//   and the navigator's safe-area insets keep content off the Dynamic Island /
//   home indicator (#163).
//
// @coordinates-with ReadiumEPUBReaderViewModel.swift, VReaderLocator.swift,
//   Locator.swift, ReaderPalette.swift, TypographySettings.swift

import Foundation
import ReadiumShared
import ReadiumNavigator
import UIKit

extension ReadiumEPUBReaderViewModel {

    // MARK: - Full preferences mapping (WI-7)

    /// The font-size pt that anchors the Readium multiplier at 1.0 (= 100% of
    /// the publisher base). vreader's unified `TypographySettings.fontSize`
    /// default is 18pt, so a CALIBRATED `.epub` size equal to this base maps to
    /// 1.0. (Gate-4 round-1: the multiplier is computed from the calibrated
    /// `.epub` size, not the raw unified pt — see `epubPreferences`.)
    nonisolated static var fontSizeBasePt: CGFloat { 18.0 }

    /// Horizontal page-margin factor handed to Readium.
    ///
    /// Zero, not the publisher default: the reading column is sized by the
    /// host, and any horizontal margin Readium adds is subtracted from the
    /// column width on top of the app's own margin — the two never agreed, so
    /// the column was narrower than the page and the last line of every page
    /// wrapped differently from the first (the "the page shrinks" report).
    nonisolated static var defaultPageMargins: Double { 0 }

    /// Translates vreader's reader settings into a full Readium `EPUBPreferences`
    /// the navigator applies live. Pure + `nonisolated static` so the mapping is
    /// unit-testable without a render. See the file header for every decision.
    ///
    /// `calibratedFontSizePt` is the per-format-calibrated EPUB point size the
    /// host computes via `ReaderSettingsStore.calibrator.calibratedSize(
    /// forUnified: typography.fontSize, target: .epub)` (Gate-4 round-1 Medium):
    /// the legacy EPUB engine renders through that same `.epub` calibration band,
    /// so feeding the calibrated value (not the raw unified pt) keeps perceived
    /// size consistent across the legacy and Readium engines. The Readium
    /// `fontSize` is a MULTIPLIER of the publisher base, so we divide by
    /// `fontSizeBasePt`.
    ///
    /// `transparentBackground` (WI-7 refinement): when a custom decorative
    /// background should show THROUGH the rendered text (the former custom
    /// path with an image stored for the theme), `backgroundColor` is set to NIL.
    /// Readium's `ReadiumCSS` injects the `--USER__backgroundColor` HTML body
    /// rule ONLY when `backgroundColor` is non-nil (see `ReadiumCSS.swift`), so a
    /// nil leaves the body transparent over the already-`.clear` spine WebViews —
    /// the SwiftUI `system background` composed behind the navigator then shows
    /// through. (Readium's `Color` is RGB-only with no alpha, so an explicit
    /// "clear" color is impossible — nil is the correct lever.) Paired with the
    /// representable forcing the navigator container view `.clear` (Readium
    /// otherwise paints it `effectiveBackgroundColor` = the theme swatch when the
    /// pref is nil). The text color stays the theme ink for legibility over the
    /// image. Default `false` → the unchanged opaque theme-color path.
    /// Bug #336 (reopen): `true` when the publication's primary language is
    /// CJK — only then is body text flush-justified. Latin justification
    /// stretches inter-word spaces on short non-final lines (hyphenation can't
    /// absorb a 5-word subtitle), so Latin/`en` renders natural ragged-right —
    /// the Western norm and the user's repeated ask. Derive via
    /// `isCJKLanguage(_:)` from the publication metadata.
    nonisolated static func epubPreferences(
        theme: ReaderPalette,
        typography: TypographySettings,
        layout: EPUBLayoutPreference,
        calibratedFontSizePt: CGFloat,
        transparentBackground: Bool = false,
        isCJKContent: Bool = false,
        /// The paper the reader draws behind the text, resolved from the
        /// theme AND the paper-color / texture / brightness controls. Readium's
        /// own `theme.backgroundColor` is only the five theme defaults, so
        /// without this the paper swatches did nothing in EPUB while they
        /// worked everywhere else. Nil keeps the theme default.
        paperColor: UIColor? = nil,
        /// The ink, resolved the same way (`readerTextColor`). Nil derives it
        /// from `paperColor` and, failing that, from the theme.
        inkColor: UIColor? = nil
    ) -> EPUBPreferences {
        let bg: ReadiumNavigator.Color? = transparentBackground
            ? nil
            : Color(uiColor: paperColor ?? theme.paperColor)
        // The natural theme→base collapse is kept even when transparent: the
        // OPAQUE `:root { background: --RS__backgroundColor !important }` that the
        // night/sepia appearances inject (and which occludes the composited
        // `system background` even when `body` is clear — device-verified) is
        // overridden by the coordinator's `setupUserScripts` transparent-`:root`
        // injection, not by swapping the base. This preserves the appearance's
        // selection/link tinting + image handling and the explicit theme ink.
        return EPUBPreferences(
            backgroundColor: bg,
            fontFamily: readiumFontFamily(for: typography.fontFamily),
            fontSize: Double(calibratedFontSizePt / fontSizeBasePt),
            // Bug #336: enable hyphenation explicitly. Feature #95 assumed
            // Readium auto-enables hyphenation when justify is on, but justified
            // Latin still stretched inter-word spaces ("body's␣␣␣␣chemistry").
            // Setting `hyphens: true` makes ReadiumCSS break long lines at
            // hyphenation points instead of gapping. CJK is unaffected (it
            // doesn't hyphenate; justify stays clean). Declared before
            // `lineHeight` per the `EPUBPreferences` init parameter order.
            hyphens: true,
            lineHeight: Double(typography.lineSpacing),
            pageMargins: defaultPageMargins,
            publisherStyles: false,
            scroll: layout == .scroll,
            // Feature #95 + Bug #336 reopen: flush-justify ONLY for CJK
            // content (no inter-word spaces → no gaps). Latin gets nil = the
            // ReadiumCSS natural default (ragged-right), which the hyphenation
            // above still tidies. Headings are exempted separately via the
            // coordinator's heading-alignment user script (facet 2).
            textAlign: isCJKContent ? .justify : nil,
            // The ink follows the paper the same way `readerTextColor` does in
            // TXT/MD: a paper swatch paired with a fixed theme ink is unreadable
            // (dark ink on the dark swatches, light ink on the pale ones).
            textColor: Color(uiColor: inkColor ?? theme.inkColor),
            theme: readiumTheme(for: theme)
        )
    }

    /// Bug #336: is `tag` (a BCP-47-ish `dc:language` value) a CJK language?
    /// Drives the justify gate — shared, pure, table-tested. Matches on the
    /// primary subtag so `zh`, `zh-Hans`, `ja-JP`, `ko` all qualify.
    nonisolated static func isCJKLanguage(_ tag: String?) -> Bool {
        guard let tag, !tag.isEmpty else { return false }
        let primary = tag.lowercased()
            .split(separator: "-").first.map(String.init) ?? tag.lowercased()
        return ["zh", "ja", "ko"].contains(primary)
    }

    /// Readium's base theme, pinned to `.light`. The reader follows the device
    /// appearance now, so the real surface is the explicit `backgroundColor` /
    /// `textColor` this mapping passes alongside it — `EPUBSettings` resolves
    /// `backgroundColor ?? theme.bg`, so the explicit colour always wins and the
    /// base only seeds what we do not set.
    nonisolated static func readiumTheme(for theme: ReaderPalette) -> ReadiumNavigator.Theme { .light }

    /// Maps vreader's `ReaderFontFamily` to a Readium `FontFamily`.
    ///
    /// Gate-4 round-1 Medium: `.system` maps to `.sansSerif`, NOT nil. Because
    /// these preferences set `publisherStyles = false`, a nil `fontFamily` makes
    /// Readium fall back to its OWN base stack (an old-style serif), not the
    /// platform/system sans-serif vreader's `.system` means everywhere else
    /// (`UIFont.systemFont` → San Francisco). `.sansSerif` is the closest Readium
    /// generic to SF (Readium has no SF face). Bundled custom faces map to the
    /// closest generic class — registering the .otf via the navigator's
    /// `fontFamilyDeclarations` (a file-serving `CSSFontFamilyDeclaration`) is a
    /// documented Phase-1 follow-up.
    nonisolated static func readiumFontFamily(
        for family: ReaderFontFamily
    ) -> ReadiumNavigator.FontFamily? {
        switch family {
        case .system: return .sansSerif
        case .serif, .sourceSerif4: return .serif
        case .monospace: return .monospace
        case .inter: return .sansSerif
        }
    }

    /// Wraps a Readium `Locator` in a durable `VReaderLocator` envelope tagged
    /// `engine: .readium`. The authoritative leg is `readiumLocatorJSON` —
    /// Readium's own deterministic `jsonString()` serialization (sorted keys,
    /// preserves `href`/`type`/`locations`). A best-effort, intentionally lossy
    /// legacy `Locator` (just `href` + `progression`) is also carried so a
    /// flag-OFF reopen can resume at an approximate position. Returns nil only
    /// if Readium fails to serialize the locator (it never should — logged by
    /// the caller).
    nonisolated static func makeVReaderLocator(
        from readiumLocator: ReadiumShared.Locator,
        fingerprintKey: String,
        fingerprint: DocumentFingerprint,
        originalFormat: BookFormat
    ) -> VReaderLocator? {
        guard let json = try? readiumLocator.jsonString() else { return nil }
        // #109 WI-2: Readium can hand back a non-finite progression on some
        // resources — repair the legacy fallback so the persisted envelope's
        // lossy leg is always a valid locator.
        let legacy = Locator(
            bookFingerprint: fingerprint,
            href: readiumLocator.href.string,
            progression: readiumLocator.locations.progression,
            totalProgression: readiumLocator.locations.totalProgression,
            cfi: nil, page: nil,
            charOffsetUTF16: nil, charRangeStartUTF16: nil, charRangeEndUTF16: nil,
            textQuote: nil, textContextBefore: nil, textContextAfter: nil
        ).repairedForCanonicalization()
        return VReaderLocator(
            fingerprintKey: fingerprintKey,
            originalFormat: originalFormat,
            engine: .readium,
            readiumLocatorJSON: json,
            legacyLocator: legacy
        )
    }

    /// Decodes the Readium `Locator` back out of a `.readium` envelope. Returns
    /// nil for a non-Readium envelope, a nil/malformed `readiumLocatorJSON`, or
    /// any decode failure — `try?`, never throws (SwiftData-safe posture).
    nonisolated static func readiumLocator(
        from envelope: VReaderLocator
    ) -> ReadiumShared.Locator? {
        guard envelope.engine == .readium, let json = envelope.readiumLocatorJSON else {
            return nil
        }
        return try? ReadiumShared.Locator(jsonString: json)
    }
}
