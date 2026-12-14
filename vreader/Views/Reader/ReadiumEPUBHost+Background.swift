#if canImport(UIKit)
import SwiftUI

extension ReadiumEPUBHost {
    @ViewBuilder
    func backgroundComposited(_ content: some View) -> some View {
        ZStack {
            Color(uiColor: .systemBackground)
            content
        }
    }
}

#endif
