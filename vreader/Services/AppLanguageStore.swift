// Purpose: 静页阅读 1.2.10 的语言选择与双语本地化助手（清单项 37–39）。
//
// 依据：A 栏〈TOC目录跳转专项·补证32〉——AppLanguage 36 cases（tag 0..35 =
// system, simplifiedChinese, english, traditionalChinese, spanish,
// brazilianPortuguese, hindi, indonesian, japanese, korean, french, german,
// russian, vietnamese, thai, italian, dutch, swedish, danish, norwegianBokmal,
// finnish, polish, arabic, hebrew, czech, greek, hungarian, romanian, slovak,
// croatian, slovenian, turkish, malay, ukrainian, estonian, latvian）；
// 语言码表 system/zh-Hans/en/zh-Hant/es/pt-BR/hi/id/ja/ko/fr/de/ru/vi/th/it/nl/
// sv/da/nb/fi/pl/ar/he/cs/el/hu/ro/sk/hr/sl/tr/ms/uk/et/lv；
// `0x10018aafc` = selection != system 直接用自身语言码，否则遍历
// preferredLanguages 归一化 (0x10019b728) 取首个有效，空则 "en"。
// 0x10019b728：Locale 解析，zh 看 script(Hans→zh-Hans/Hant→zh-Hant) 缺省
// region(TW/HK/MO→zh-Hant 否则 zh-Hans)；en→english；其余两字母码逐一比，
// 别名 in→id、no→nb、iw→he；未命中 nil。
// 0x10019c810 = L(zh, en, key)：生效语言 == zh-Hans 直返 zh；否则在
// `[String: Bundle]`（key = 语言码，value = <main>/<key>.lproj，唯一填充者
// 0x10018bd98）里查 key 非空 ? key : en 的 Localizable，未命中返回 en。

import Foundation

enum AppLanguage: Int, CaseIterable, Sendable, Codable {
    case system = 0
    case simplifiedChinese = 1
    case english = 2
    case traditionalChinese = 3
    case spanish = 4
    case brazilianPortuguese = 5
    case hindi = 6
    case indonesian = 7
    case japanese = 8
    case korean = 9
    case french = 10
    case german = 11
    case russian = 12
    case vietnamese = 13
    case thai = 14
    case italian = 15
    case dutch = 16
    case swedish = 17
    case danish = 18
    case norwegianBokmal = 19
    case finnish = 20
    case polish = 21
    case arabic = 22
    case hebrew = 23
    case czech = 24
    case greek = 25
    case hungarian = 26
    case romanian = 27
    case slovak = 28
    case croatian = 29
    case slovenian = 30
    case turkish = 31
    case malay = 32
    case ukrainian = 33
    case estonian = 34
    case latvian = 35

    /// 0x10018a4b0 的 36 项语言码跳转表。
    var languageCode: String {
        switch self {
        case .system: return "system"
        case .simplifiedChinese: return "zh-Hans"
        case .english: return "en"
        case .traditionalChinese: return "zh-Hant"
        case .spanish: return "es"
        case .brazilianPortuguese: return "pt-BR"
        case .hindi: return "hi"
        case .indonesian: return "id"
        case .japanese: return "ja"
        case .korean: return "ko"
        case .french: return "fr"
        case .german: return "de"
        case .russian: return "ru"
        case .vietnamese: return "vi"
        case .thai: return "th"
        case .italian: return "it"
        case .dutch: return "nl"
        case .swedish: return "sv"
        case .danish: return "da"
        case .norwegianBokmal: return "nb"
        case .finnish: return "fi"
        case .polish: return "pl"
        case .arabic: return "ar"
        case .hebrew: return "he"
        case .czech: return "cs"
        case .greek: return "el"
        case .hungarian: return "hu"
        case .romanian: return "ro"
        case .slovak: return "sk"
        case .croatian: return "hr"
        case .slovenian: return "sl"
        case .turkish: return "tr"
        case .malay: return "ms"
        case .ukrainian: return "uk"
        case .estonian: return "et"
        case .latvian: return "lv"
        }
    }

    /// 0x10018a4b0(tag) → 语言码；tag 超界按 system。
    static func from(tag: UInt8) -> AppLanguage {
        AppLanguage(rawValue: Int(tag)) ?? .system
    }

    /// 0x10019b728(identifier) → AppLanguage?（未知返回 nil）。
    static func normalize(identifier: String) -> AppLanguage? {
        guard !identifier.isEmpty else { return nil }
        let locale = Locale(identifier: identifier)
        guard let code = locale.languageCode else { return nil }
        switch code.lowercased() {
        case "zh":
            let script = locale.scriptCode?.lowercased()
            if script == "hans" { return .simplifiedChinese }
            if script == "hant" { return .traditionalChinese }
            let region = locale.regionCode?.uppercased()
            if let region, ["TW", "HK", "MO"].contains(region) { return .traditionalChinese }
            return .simplifiedChinese
        case "en":
            return .english
        case "pt":
            return .brazilianPortuguese
        case "in":
            return .indonesian
        case "no":
            return .norwegianBokmal
        case "iw":
            return .hebrew
        default:
            let lowered = code.lowercased()
            return AppLanguage.allCases.first {
                $0 != .system && $0.languageCode.lowercased() == lowered
            }
        }
    }
}

/// 参考的可观察语言存储（这里用线程安全的普通类，字段/行为与 A 栏一致）。
final class AppLanguageStore: @unchecked Sendable {
    static let shared = AppLanguageStore()

    private let lock = NSLock()
    private var _selection: AppLanguage = .system
    private var _preferredLanguages: [String] = Locale.preferredLanguages

    var selection: AppLanguage {
        get { lock.lock(); defer { lock.unlock() }; return _selection }
        set { lock.lock(); defer { lock.unlock() }; _selection = newValue }
    }

    var preferredLanguages: [String] {
        get { lock.lock(); defer { lock.unlock() }; return _preferredLanguages }
        set { lock.lock(); defer { lock.unlock() }; _preferredLanguages = newValue }
    }

    /// 0x10018aafc(preferredLanguages, selection) 的三段判定。
    func effectiveLanguage() -> String {
        lock.lock()
        let currentSelection = _selection
        let languages = _preferredLanguages
        lock.unlock()
        if currentSelection != .system {
            return currentSelection.languageCode
        }
        for identifier in languages {
            if let language = AppLanguage.normalize(identifier: identifier) {
                return language.languageCode
            }
        }
        return "en"
    }
}

/// 35 个语言码 → `<main>.lproj` 的 Bundle 表（对应 0x10018bd98 的
/// `[String: Bundle]`；system 不入表）。只含真正存在的 lproj。
enum JingyeLocalizationBundles {
    nonisolated(unsafe) private static let table: [String: Bundle] = {
        var result: [String: Bundle] = [:]
        for language in AppLanguage.allCases where language != .system {
            let code = language.languageCode
            guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
                  let bundle = Bundle(path: path) else { continue }
            result[code] = bundle
        }
        return result
    }()

    static func bundle(for code: String) -> Bundle? { table[code] }
}

/// 0x10019c810 = `L(zh, en, key) -> String` 双语本地化助手。
/// - 生效语言 == `zh-Hans` ⇒ 直接返回 zh；
/// - 否则在 Bundle 表按生效语言查 `Localizable`，key 为空时用 en 当 key，value 用 en；
/// - 表未命中 ⇒ 返回 en。
func L(_ zh: String, _ en: String, _ key: String) -> String {
    let code = AppLanguageStore.shared.effectiveLanguage()
    if code == "zh-Hans" { return zh }
    guard let bundle = JingyeLocalizationBundles.bundle(for: code) else { return en }
    return bundle.localizedString(
        forKey: key.isEmpty ? en : key,
        value: en,
        table: "Localizable"
    )
}
