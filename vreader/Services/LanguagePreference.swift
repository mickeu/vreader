import Foundation

/// User-selected in-app language. The system option deliberately does not
/// override formatting locales; it only selects which bundled strings to use.
enum LanguagePreference: String, CaseIterable, Identifiable, Sendable {
    case system
    case zhHans

    static let defaultsKey = "languagePreference"

    var id: String { rawValue }

    static var current: LanguagePreference {
        LanguagePreference(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system
    }

    /// An explicit SwiftUI locale only for a manually selected app language.
    var localeIdentifier: String? {
        switch self {
        case .system: nil
        case .zhHans: "zh-Hans"
        }
    }

    var displayKey: String {
        switch self {
        case .system: "settings.language.system"
        case .zhHans: "settings.language.zh.hans"
        }
    }
}

/// Centralized lookup for every eagerly-resolved localized string.
///
/// `String(localized:)` and `NSLocalizedString` resolve against the main
/// bundle's process language, which does not change when SwiftUI's locale
/// environment changes. This helper instead resolves every key in the bundle
/// selected by `LanguagePreference`, while preserving system fallback for the
/// Follow System option. Keep visible strings on this API rather than mixing
/// bundle-based and environment-only localization paths. The optional `comment`
/// parameter preserves call-site compatibility with Foundation's legacy API.
enum L10n {
    private static let englishBundle: Bundle = {
        guard let path = Bundle.main.path(forResource: "en", ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return .main
        }
        return bundle
    }()

    private static let simplifiedChineseBundle: Bundle = {
        guard let path = Bundle.main.path(forResource: "zh-Hans", ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return englishBundle
        }
        return bundle
    }()

    static func text(_ key: String, comment: String = "") -> String {
        let bundle: Bundle = switch LanguagePreference.current {
        case .system: .main
        case .zhHans: simplifiedChineseBundle
        }

        let value = bundle.localizedString(forKey: key, value: nil, table: nil)
        if value != key { return value }
        return englishBundle.localizedString(forKey: key, value: key, table: nil)
    }
}
