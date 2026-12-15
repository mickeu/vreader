import Foundation
#if canImport(UIKit)
import UIKit

struct ReaderPalette: Sendable, Equatable {
    init() {}
    static let `default` = ReaderPalette()
    var backgroundColor: UIColor { .systemBackground }
    var paperColor: UIColor { .systemBackground }
    var inkColor: UIColor { .label }
    var subColor: UIColor { .secondaryLabel }
    var ruleColor: UIColor { .separator }
    var sliderTrack: UIColor { .separator }
    var controlTrack: UIColor { .separator }
    var accentColor: UIColor { .systemRed }
    var isDark: Bool { UITraitCollection.current.userInterfaceStyle == .dark }
}
#endif
