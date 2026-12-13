#if canImport(UIKit)
import SwiftUI
import UIKit
struct ThemeBackgroundView: View {
    @Environment(\.colorScheme) private var colorScheme

    let settingsStore: ReaderSettingsStore
    @State private var backgroundImage: UIImage?
    var body: some View {
        ZStack {
            Color(uiColor: settingsStore.readerBackgroundColor(for: colorScheme)).ignoresSafeArea()
            if settingsStore.textureStyle == ReaderPaperTexture.image.rawValue,
               settingsStore.useCustomBackground,
               let image = backgroundImage {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                    .opacity(settingsStore.backgroundOpacity).ignoresSafeArea()
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onAppear { loadBackground() }
        .onChange(of: settingsStore.theme) { _, _ in loadBackground() }
        .onChange(of: settingsStore.useCustomBackground) { _, v in if v { loadBackground() } }
        .onChange(of: settingsStore.textureStyle) { _, _ in loadBackground() }
        .onChange(of: settingsStore.paperColorIndex) { _, _ in loadBackground() }
        .onChange(of: settingsStore.brightness) { _, _ in loadBackground() }
        // Feature #60 WI-12 (#795): re-read after a same-theme re-pick.
        .onChange(of: settingsStore.customBackgroundRevision) { _, _ in loadBackground() }
    }
    private func loadBackground() {
        backgroundImage = ThemeBackgroundStore.loadBackground(for: settingsStore.effectiveTheme(for: colorScheme).rawValue)
    }
}
#endif
