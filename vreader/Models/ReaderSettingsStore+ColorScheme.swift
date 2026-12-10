// Purpose: resolve the reader theme for a *given* SwiftUI color scheme.
// `ReaderSettingsStore.effectiveTheme(for: colorScheme)` used to read `UITraitCollection.current`,
// which SwiftUI never re-evaluates during a Light/Dark switch — the reader then
// stayed on the old palette until a re-layout, which read as a freeze.
//
// @coordinates-with: ReaderSettingsStore.swift, ReaderThemeV2.swift

#if canImport(UIKit)
import SwiftUI

extension ReaderSettingsStore {
    /// Theme for render call sites. Follow-system resolves from the caller's
    /// `@Environment(\.colorScheme)` (always current); manual mode keeps the
    /// user's picked theme.
    func effectiveTheme(for scheme: ColorScheme) -> ReaderThemeV2 {
        guard followSystemAppearance else { return theme }
        return scheme == .dark ? .dark : .paper
    }

    /// Same resolution for UIKit call sites (renderer colours): the palette has
    /// to follow the trait collection *dynamically*, otherwise the text layer
    /// keeps the paper palette it was built with in a dark session.
    func effectiveTheme(for style: UIUserInterfaceStyle) -> ReaderThemeV2 {
        guard followSystemAppearance else { return theme }
        return style == .dark ? .dark : .paper
    }
}
#endif
