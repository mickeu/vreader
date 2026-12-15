// Purpose: Typography settings model with font size, line spacing, font family, CJK spacing.
// Provides clamped setters to enforce valid ranges and Codable for @AppStorage persistence.
//
// Key decisions:
// - Font size range 12...64 (readable on phone to tablet; upper bound
//   raised from 32 to 64 per bug #166 partial fix to give EPUB users
//   headroom against book-stylesheet base-size compounding).
// - Line spacing multiplier 1.0...2.0 (tight to very loose).
// - Font family uses system fonts only (no custom font files).
// - CJK spacing flag adds inter-character spacing for CJK text.
// - Stored properties use private backing with clamped public setters.
//
// @coordinates-with: ReaderSettingsStore.swift

import Foundation

/// Font family options for the reader.
///
/// Historical (preserved verbatim for per-book persistence compat):
///   - `.system` — platform default (`.systemFont`)
///   - `.serif` — Georgia
///   - `.monospace` — Menlo
///
/// Feature #60 WI-1 additions (extension; the existing three cases
/// are unchanged and existing persisted rawValues continue to decode):
///   - `.sourceSerif4` — bundled body face for the new visual identity
///     (resolves to Georgia when the binary isn't registered with the
///     system; WI-1b ships the `.otf` files via a separate asset PR)
///   - `.inter` — bundled chrome face for the new visual identity
///     (resolves to the platform system font when the binary isn't
///     registered; WI-1b ships the `.otf` files)
enum ReaderFontFamily: String, Codable, CaseIterable, Sendable {
    case system
    case serif
    case monospace
    case sourceSerif4
    case inter
}

/// Typography settings for reader display.
struct TypographySettings: Codable, Sendable, Equatable {

    // MARK: - Valid Ranges

    /// Allowed font size range (points).
    ///
    /// Bug #166 (partial fix): the upper bound was 32pt, which users
    /// reported as too small on EPUB — CSS `font-size` injection in
    /// `EPUBReaderContainerView` compounds with the book's own stylesheet
    /// base sizes, so 32pt often still renders smaller than the user
    /// wants. Raised to 64pt so users have headroom to dial in a
    /// comfortable size on EPUB without app-side per-renderer perceptual
    /// calibration. The cross-format-consistency half of bug #166
    /// (same numeric value rendering at different perceived sizes across
    /// TXT/EPUB/PDF/AZW3/MD) remains feature-class scope and is NOT
    /// addressed by this raise.
    static let fontSizeRange: ClosedRange<CGFloat> = 12...64

    /// Default reading body font size (points). Bug #290: lowered 18 → 16 — the
    /// #280 calibration is correct (18pt == TXT cap-height parity), but the
    /// default VALUE read uniformly too large out of the box. Single source for
    /// the init default + the Codable fallback so they can't drift.
    static let defaultFontSize: CGFloat = 16

    /// Allowed line spacing multiplier range.
    static let lineSpacingRange: ClosedRange<CGFloat> = 1.0...2.0

    /// Paragraph spacing in em (multiplied by fontSize). 0 = no extra gap.
    static let paragraphSpacingRange: ClosedRange<CGFloat> = 0...2.0
    static let defaultParagraphSpacing: CGFloat = 0

    /// Horizontal reading margin in points.
    static let pageMarginRange: ClosedRange<CGFloat> = 8...40
    static let defaultPageMargin: CGFloat = 16

    /// Extra tracking between CJK glyphs, in points. 0 = untouched.
    static let characterSpacingRange: ClosedRange<CGFloat> = 0...4
    static let defaultCharacterSpacing: CGFloat = 0

    /// First-line indent, expressed in characters so it follows the font size.
    static let firstLineIndentRange: ClosedRange<CGFloat> = 0...2
    static let defaultFirstLineIndentCharacters: CGFloat = 2

    // MARK: - Properties

    /// Font size in points. Clamped to `fontSizeRange`.
    var fontSize: CGFloat {
        get { _fontSize }
        set { _fontSize = Self.clamp(newValue, to: Self.fontSizeRange) }
    }

    /// Line spacing multiplier. Clamped to `lineSpacingRange`.
    var lineSpacing: CGFloat {
        get { _lineSpacing }
        set { _lineSpacing = Self.clamp(newValue, to: Self.lineSpacingRange) }
    }

    /// Paragraph spacing in em. Clamped to `paragraphSpacingRange`.
    var paragraphSpacing: CGFloat {
        get { _paragraphSpacing }
        set { _paragraphSpacing = Self.clamp(newValue, to: Self.paragraphSpacingRange) }
    }

    /// Horizontal reading margin in points. Clamped to `pageMarginRange`.
    var pageMargin: CGFloat {
        get { _pageMargin }
        set { _pageMargin = Self.clamp(newValue, to: Self.pageMarginRange) }
    }

    /// Extra tracking between CJK glyphs, in points. Clamped to `characterSpacingRange`.
    var characterSpacing: CGFloat {
        get { _characterSpacing }
        set { _characterSpacing = Self.clamp(newValue, to: Self.characterSpacingRange) }
    }

    /// First-line indent measured in characters, not points. Clamped to
    /// `firstLineIndentRange`; 0 disables the indent entirely.
    var firstLineIndentCharacters: CGFloat {
        get { _firstLineIndentCharacters }
        set { _firstLineIndentCharacters = Self.clamp(newValue, to: Self.firstLineIndentRange) }
    }

    /// Selected font family.
    var fontFamily: ReaderFontFamily

    /// Whether to apply CJK inter-character spacing.
    var cjkSpacing: Bool

    // MARK: - Private Backing

    private var _fontSize: CGFloat
    private var _lineSpacing: CGFloat
    private var _paragraphSpacing: CGFloat
    private var _pageMargin: CGFloat
    private var _characterSpacing: CGFloat
    private var _firstLineIndentCharacters: CGFloat

    // MARK: - Init

    init(
        fontSize: CGFloat = TypographySettings.defaultFontSize,
        lineSpacing: CGFloat = 1.4,
        paragraphSpacing: CGFloat = TypographySettings.defaultParagraphSpacing,
        pageMargin: CGFloat = TypographySettings.defaultPageMargin,
        characterSpacing: CGFloat = TypographySettings.defaultCharacterSpacing,
        firstLineIndentCharacters: CGFloat = TypographySettings.defaultFirstLineIndentCharacters,
        fontFamily: ReaderFontFamily = .system,
        cjkSpacing: Bool = false
    ) {
        self._fontSize = Self.clamp(fontSize, to: Self.fontSizeRange)
        self._lineSpacing = Self.clamp(lineSpacing, to: Self.lineSpacingRange)
        self._paragraphSpacing = Self.clamp(paragraphSpacing, to: Self.paragraphSpacingRange)
        self._pageMargin = Self.clamp(pageMargin, to: Self.pageMarginRange)
        self._characterSpacing = Self.clamp(characterSpacing, to: Self.characterSpacingRange)
        self._firstLineIndentCharacters = Self.clamp(firstLineIndentCharacters, to: Self.firstLineIndentRange)
        self.fontFamily = fontFamily
        self.cjkSpacing = cjkSpacing
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case fontSize
        case lineSpacing
        case paragraphSpacing
        case pageMargin
        case characterSpacing
        case firstLineIndentCharacters
        case fontFamily
        case cjkSpacing
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawFontSize = (try? container.decodeIfPresent(CGFloat.self, forKey: .fontSize)) ?? Self.defaultFontSize
        let rawLineSpacing = (try? container.decodeIfPresent(CGFloat.self, forKey: .lineSpacing)) ?? 1.4
        let rawParagraphSpacing = (try? container.decodeIfPresent(CGFloat.self, forKey: .paragraphSpacing)) ?? Self.defaultParagraphSpacing
        let rawPageMargin = (try? container.decodeIfPresent(CGFloat.self, forKey: .pageMargin)) ?? Self.defaultPageMargin
        let rawCharacterSpacing = (try? container.decodeIfPresent(CGFloat.self, forKey: .characterSpacing)) ?? Self.defaultCharacterSpacing
        // A book read before this control existed must keep the typography it
        // was read with. Only a payload that carries the key can express an
        // intent; a missing key is an older settings blob, not a request for
        // the new default.
        // Stored data written before the indent existed must not mean "no
        // indent": a reader upgrading keeps the 2 字符 default rather than
        // silently losing CJK paragraph indentation.
        let rawIndent = (try? container.decodeIfPresent(CGFloat.self, forKey: .firstLineIndentCharacters))
            ?? Self.defaultFirstLineIndentCharacters
        self._fontSize = Self.clamp(rawFontSize, to: Self.fontSizeRange)
        self._lineSpacing = Self.clamp(rawLineSpacing, to: Self.lineSpacingRange)
        self._paragraphSpacing = Self.clamp(rawParagraphSpacing, to: Self.paragraphSpacingRange)
        self._pageMargin = Self.clamp(rawPageMargin, to: Self.pageMarginRange)
        self._characterSpacing = Self.clamp(rawCharacterSpacing, to: Self.characterSpacingRange)
        self._firstLineIndentCharacters = Self.clamp(rawIndent, to: Self.firstLineIndentRange)
        // Decode fontFamily with fallback to .system for unknown raw values
        if let rawFamily = try? container.decodeIfPresent(String.self, forKey: .fontFamily),
           let family = ReaderFontFamily(rawValue: rawFamily) {
            self.fontFamily = family
        } else {
            self.fontFamily = .system
        }
        self.cjkSpacing = (try? container.decodeIfPresent(Bool.self, forKey: .cjkSpacing)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(_fontSize, forKey: .fontSize)
        try container.encode(_lineSpacing, forKey: .lineSpacing)
        try container.encode(_paragraphSpacing, forKey: .paragraphSpacing)
        try container.encode(_pageMargin, forKey: .pageMargin)
        try container.encode(_characterSpacing, forKey: .characterSpacing)
        try container.encode(_firstLineIndentCharacters, forKey: .firstLineIndentCharacters)
        try container.encode(fontFamily, forKey: .fontFamily)
        try container.encode(cjkSpacing, forKey: .cjkSpacing)
    }

    // MARK: - Equatable

    static func == (lhs: TypographySettings, rhs: TypographySettings) -> Bool {
        lhs._fontSize == rhs._fontSize
            && lhs._lineSpacing == rhs._lineSpacing
            && lhs._paragraphSpacing == rhs._paragraphSpacing
            && lhs._pageMargin == rhs._pageMargin
            && lhs._characterSpacing == rhs._characterSpacing
            && lhs._firstLineIndentCharacters == rhs._firstLineIndentCharacters
            && lhs.fontFamily == rhs.fontFamily
            && lhs.cjkSpacing == rhs.cjkSpacing
    }

    // MARK: - Private

    private static func clamp(_ value: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
