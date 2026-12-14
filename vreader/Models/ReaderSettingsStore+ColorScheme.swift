#if canImport(UIKit)
import SwiftUI

extension ReaderSettingsStore {
    func effectiveTheme(for scheme: ColorScheme) -> ReaderPalette { .default }
    func effectiveTheme(for style: UIUserInterfaceStyle) -> ReaderPalette { .default }
}
#endif
