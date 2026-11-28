import Foundation

public struct SupportedLanguage: Identifiable, Hashable, Sendable {
    public let code: String
    public let nativeName: String
    public let englishName: String

    public var id: String { code }

    public static let systemOption = SupportedLanguage(code: "system", nativeName: "System Default", englishName: "System Default")

    public static let all: [SupportedLanguage] = [
        systemOption,
        SupportedLanguage(code: "en", nativeName: "English", englishName: "English"),
        SupportedLanguage(code: "ru", nativeName: "Русский", englishName: "Russian"),
        SupportedLanguage(code: "th", nativeName: "ไทย", englishName: "Thai"),
        SupportedLanguage(code: "de", nativeName: "Deutsch", englishName: "German"),
        SupportedLanguage(code: "fr", nativeName: "Français", englishName: "French"),
        SupportedLanguage(code: "es", nativeName: "Español", englishName: "Spanish"),
        SupportedLanguage(code: "zh-Hans", nativeName: "简体中文", englishName: "Chinese (Simplified)"),
        SupportedLanguage(code: "ja", nativeName: "日本語", englishName: "Japanese"),
        SupportedLanguage(code: "kk", nativeName: "Қазақша", englishName: "Kazakh"),
        SupportedLanguage(code: "uk", nativeName: "Українська", englishName: "Ukrainian"),
        SupportedLanguage(code: "tr", nativeName: "Türkçe", englishName: "Turkish"),
        SupportedLanguage(code: "pt", nativeName: "Português", englishName: "Portuguese"),
        SupportedLanguage(code: "it", nativeName: "Italiano", englishName: "Italian"),
        SupportedLanguage(code: "ko", nativeName: "한국어", englishName: "Korean"),
        SupportedLanguage(code: "pl", nativeName: "Polski", englishName: "Polish"),
        SupportedLanguage(code: "ar", nativeName: "العربية", englishName: "Arabic"),
    ]
}

/// Resolves localized strings from the app bundle (`Localizable.xcstrings`) with instant
/// in-app language switching and automatic system language fallback.
public struct MacRayLocalizer: Sendable {
    public let languageCode: String

    public init(selectedLanguageCode: String) {
        if selectedLanguageCode == "system" {
            let preferred = Locale.preferredLanguages.first ?? "en"
            self.languageCode = Self.normalizeLanguageCode(preferred)
        } else {
            self.languageCode = Self.normalizeLanguageCode(selectedLanguageCode)
        }
    }

    public static func normalizeLanguageCode(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.hasPrefix("zh") { return "zh-Hans" }
        let base = String(lower.split(separator: "-").first ?? Substring(lower))
        let supported = Set(SupportedLanguage.all.map(\.code))
        if supported.contains(base) { return base }
        return "en"
    }

    public var isRightToLeft: Bool {
        languageCode == "ar"
    }

    public func string(_ key: String, fallback: String? = nil, bundle: Bundle = .main) -> String {
        if let path = bundle.path(forResource: languageCode, ofType: "lproj"),
           let langBundle = Bundle(path: path) {
            let localized = langBundle.localizedString(forKey: key, value: "\u{FFFF}", table: nil)
            if localized != "\u{FFFF}" && localized != key {
                return localized
            }
        }
        // Check embedded fallback catalog (works in both app bundle and unit tests)
        if let value = LocalizedStringCatalog.lookup(key: key, languageCode: languageCode) {
            return value
        }
        let mainLookup = bundle.localizedString(forKey: key, value: "\u{FFFF}", table: nil)
        if mainLookup != "\u{FFFF}" && mainLookup != key {
            return mainLookup
        }
        return fallback ?? LocalizedStringCatalog.lookup(key: key, languageCode: "en") ?? key
    }
}
