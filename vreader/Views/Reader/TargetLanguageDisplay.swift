// Purpose: the display name of a translation target language.
//
// The canonical language keys ("Chinese", "Japanese", …) are what the
// translation service receives and what `PerBookSettings` persists, so they
// stay English on the wire. The reader, however, is a Chinese-language UI:
// a rail of "Spanish / Japanese / Korean" reads as a bug next to 简体中文
// chrome. This maps the key to a localized label at the display edge only.

#if canImport(UIKit)
import Foundation

/// Maps canonical target-language keys to their localized display names.
enum TargetLanguageDisplay {

    /// Localization key for a canonical language key. Every key in the
    /// registry (`BilingualLanguage.all` and `AITranslationViewModel`'s
    /// `supportedLanguages`) has an entry; an unknown key is shown verbatim
    /// so a future language never renders blank.
    static func localizationKey(for language: String) -> String? {
        switch language {
        case "Chinese": return "reader.language.chinese"
        case "Japanese": return "reader.language.japanese"
        case "Korean": return "reader.language.korean"
        case "Spanish": return "reader.language.spanish"
        case "French": return "reader.language.french"
        case "German": return "reader.language.german"
        case "Italian": return "reader.language.italian"
        case "Portuguese": return "reader.language.portuguese"
        case "Russian": return "reader.language.russian"
        case "Arabic": return "reader.language.arabic"
        default: return nil
        }
    }

    /// Localized label for display + VoiceOver.
    static func name(for language: String) -> String {
        guard let key = localizationKey(for: language) else { return language }
        return L10n.text(key)
    }
}
#endif
