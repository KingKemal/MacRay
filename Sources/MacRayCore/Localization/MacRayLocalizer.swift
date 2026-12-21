import Foundation

public struct SupportedLanguage: Identifiable, Hashable, Sendable {
    public let code: String
    public let nativeName: String
    public let englishName: String

    public var id: String { code }

    public static let systemOption = SupportedLanguage(code: "system", nativeName: "System Default", englishName: "System Default")

    /// Primary fully localized UI languages (System + English + Russian + Thai).
    public static let uiOptions: [SupportedLanguage] = [
        systemOption,
        SupportedLanguage(code: "en", nativeName: "English", englishName: "English"),
        SupportedLanguage(code: "ru", nativeName: "Русский", englishName: "Russian"),
        SupportedLanguage(code: "th", nativeName: "ไทย", englishName: "Thai"),
    ]

    public static func localizedDisplayTitle(for option: SupportedLanguage, uiLanguageCode: String) -> String {
        if option.code == "system" {
            return MacRayLocalizer.tr(
                languageCode: uiLanguageCode,
                en: "System (macOS)",
                ru: "Системный (macOS)",
                th: "ตามระบบ (macOS)"
            )
        }
        return option.nativeName
    }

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
            self.languageCode = Self.resolveSystemUILanguageCode()
        } else {
            self.languageCode = Self.normalizeUILanguageCode(selectedLanguageCode)
        }
    }

    public static func resolveSystemUILanguageCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        for candidate in preferredLanguages {
            let lower = candidate.lowercased()
            if lower.hasPrefix("ru") { return "ru" }
            if lower.hasPrefix("th") { return "th" }
            if lower.hasPrefix("en") { return "en" }
        }
        return "en"
    }

    public static func normalizeUILanguageCode(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower == "system" { return resolveSystemUILanguageCode() }
        if lower.hasPrefix("ru") { return "ru" }
        if lower.hasPrefix("th") { return "th" }
        return "en"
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

    public static func tr(languageCode: String, en: String, ru: String, th: String) -> String {
        if languageCode.hasPrefix("ru") { return ru }
        if languageCode.hasPrefix("th") { return th }
        return en
    }

    public func tr(en: String, ru: String, th: String) -> String {
        Self.tr(languageCode: languageCode, en: en, ru: ru, th: th)
    }

    public func string(_ key: String, fallback: String? = nil, bundle: Bundle = .main) -> String {
        // 1. Authoritative compiled catalog first for instant, zero-restart EN/RU/TH switching
        // without stale `needs_review` `.xcstrings` entries shadowing translations.
        if let value = LocalizedStringCatalog.lookup(key: key, languageCode: languageCode) {
            return value
        }
        if let path = bundle.path(forResource: languageCode, ofType: "lproj"),
           let langBundle = Bundle(path: path) {
            let localized = langBundle.localizedString(forKey: key, value: "\u{FFFF}", table: nil)
            if localized != "\u{FFFF}" && localized != key {
                return localized
            }
        }
        let mainLookup = bundle.localizedString(forKey: key, value: "\u{FFFF}", table: nil)
        if mainLookup != "\u{FFFF}" && mainLookup != key {
            return mainLookup
        }
        return fallback ?? LocalizedStringCatalog.lookup(key: key, languageCode: "en") ?? key
    }
}
