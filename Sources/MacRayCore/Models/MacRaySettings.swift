import Foundation

public enum SwitcherMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Smart Auto-Switch (Default): Automatic real-time Russian <-> English layout detection on word boundaries.
    case liveAutoSwitch = "live_auto_switch"
    /// Safe Mode: Convert last typed word or selection only on demand via shortcut.
    case safeOnDemand = "safe_on_demand"

    public var id: String { rawValue }
}

public enum TranslationRoutingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "auto"
    case appleOfflineOnly = "apple_offline"
    case geminiAPI = "gemini_api"
    case openAICompatible = "openai_compatible"

    public var id: String { rawValue }
}

public enum OpenAICompatiblePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case groq = "groq"
    case openRouter = "openrouter"
    case ollama = "ollama"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .groq: return "Groq"
        case .openRouter: return "OpenRouter"
        case .ollama: return "Local Ollama"
        case .custom: return "Custom"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .groq: return "https://api.groq.com/openai/v1"
        case .openRouter: return "https://openrouter.ai/api/v1"
        case .ollama: return "http://localhost:11434/v1"
        case .custom: return "https://api.openai.com/v1"
        }
    }

    public var defaultModel: String {
        switch self {
        case .groq: return "openai/gpt-oss-120b"
        case .openRouter: return "openrouter/free"
        case .ollama: return "gemma3"
        case .custom: return "gpt-4o-mini"
        }
    }

    public var requiresAPIKey: Bool {
        self != .ollama
    }

    public var sourceBadgeTitle: String {
        switch self {
        case .groq: return "✦ Groq"
        case .openRouter: return "✦ OpenRouter"
        case .ollama: return "✦ Local AI"
        case .custom: return "✦ Custom AI"
        }
    }
}

public struct KeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt64

    public init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let control = KeyModifiers(rawValue: 1 << 2)
    public static let shift = KeyModifiers(rawValue: 1 << 3)
    public static let rightOptionOnly = KeyModifiers(rawValue: 1 << 4)

    public var displaySymbols: String {
        if contains(.rightOptionOnly) { return "Right ⌥" }
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

public struct HotkeyBinding: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiers: KeyModifiers
    public var keyLabel: String

    public init(keyCode: UInt16, modifiers: KeyModifiers, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    public var displayString: String {
        if modifiers.contains(.rightOptionOnly) && keyLabel.isEmpty {
            return "Right ⌥"
        }
        return "\(modifiers.displaySymbols)\(keyLabel)"
    }

    /// Safe defaults — never single or double Shift so IDEs stay uninterrupted.
    public static let defaultConvertWord = HotkeyBinding(keyCode: 49, modifiers: [.option], keyLabel: "Space")
    public static let defaultSymbolFix = HotkeyBinding(keyCode: 35, modifiers: [.control, .option], keyLabel: "P")
    public static let defaultCaseCycle = HotkeyBinding(keyCode: 8, modifiers: [.control, .option], keyLabel: "C")
    public static let defaultQuickAddDictionary = HotkeyBinding(keyCode: 2, modifiers: [.control, .option], keyLabel: "D")
    public static let defaultTranslate = HotkeyBinding(keyCode: 17, modifiers: [.option], keyLabel: "T")
}

public struct AppExceptionRule: Codable, Identifiable, Hashable, Sendable {
    public var id: String { bundleIdentifier }
    public var bundleIdentifier: String
    public var appName: String
    public var disableAutoSwitch: Bool
    public var rememberedLayoutID: String?

    public init(
        bundleIdentifier: String,
        appName: String,
        disableAutoSwitch: Bool = true,
        rememberedLayoutID: String? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.disableAutoSwitch = disableAutoSwitch
        self.rememberedLayoutID = rememberedLayoutID
    }

    public static let defaultRules: [AppExceptionRule] = [
        AppExceptionRule(bundleIdentifier: "com.apple.Terminal", appName: "Terminal", disableAutoSwitch: true),
        AppExceptionRule(bundleIdentifier: "com.googlecode.iterm2", appName: "iTerm2", disableAutoSwitch: true),
        AppExceptionRule(bundleIdentifier: "com.apple.dt.Xcode", appName: "Xcode", disableAutoSwitch: true),
        AppExceptionRule(bundleIdentifier: "com.microsoft.VSCode", appName: "Visual Studio Code", disableAutoSwitch: true),
    ]
}

public struct MacRaySettings: Codable, Equatable, Sendable {
    // General & Updates
    public var uiLanguageCode: String
    public var launchAtLogin: Bool
    public var showLayoutBadgeInMenuBar: Bool
    public var hapticFeedbackEnabled: Bool
    public var hasCompletedOnboarding: Bool
    public var autoCheckForUpdates: Bool
    public var lastUpdateCheckDate: Date?
    public var lastNotifiedUpdateVersion: String?

    // Module 1: Keyboard Layout Switcher & Micro-Fixes
    public var isMasterEnabled: Bool
    public var switcherMode: SwitcherMode
    public var stickyShiftCorrectionEnabled: Bool
    public var postFactumSymbolFixEnabled: Bool
    public var caseCyclerEnabled: Bool
    public var listAutoContinuationEnabled: Bool
    public var perAppLayoutMemoryEnabled: Bool
    public var protectCodeIdentifiers: Bool
    public var primaryLanguageCode: String
    public var secondaryLanguageCode: String

    // Hotkeys
    public var convertWordHotkey: HotkeyBinding
    public var symbolFixHotkey: HotkeyBinding
    public var caseCycleHotkey: HotkeyBinding
    public var quickAddDictionaryHotkey: HotkeyBinding
    public var translateHotkey: HotkeyBinding

    // Per-App Exceptions
    public var appRules: [AppExceptionRule]

    // Module 2: Translator (Apple Offline + Optional Gemini + Optional OpenAI-Compatible AI)
    public var translationSourceLanguage: String
    public var translationTargetLanguage: String
    public var translatorAutoGrabSelection: Bool
    public var translatorSpellCheckEnabled: Bool
    public var translatorAutoCorrectEnabled: Bool
    public var translationHistoryEnabled: Bool
    public var translationRoutingMode: TranslationRoutingMode
    public var openAIPreset: OpenAICompatiblePreset
    public var openAIBaseURL: String
    public var openAIModel: String

    public init() {
        self.uiLanguageCode = "system"
        self.launchAtLogin = false
        self.showLayoutBadgeInMenuBar = true
        self.hapticFeedbackEnabled = true
        self.hasCompletedOnboarding = false
        self.autoCheckForUpdates = true
        self.lastUpdateCheckDate = nil
        self.lastNotifiedUpdateVersion = nil

        self.isMasterEnabled = true
        self.switcherMode = .liveAutoSwitch
        self.stickyShiftCorrectionEnabled = true
        self.postFactumSymbolFixEnabled = true
        self.caseCyclerEnabled = true
        self.listAutoContinuationEnabled = true
        self.perAppLayoutMemoryEnabled = true
        self.protectCodeIdentifiers = true
        self.primaryLanguageCode = "en"
        self.secondaryLanguageCode = "ru"

        self.convertWordHotkey = .defaultConvertWord
        self.symbolFixHotkey = .defaultSymbolFix
        self.caseCycleHotkey = .defaultCaseCycle
        self.quickAddDictionaryHotkey = .defaultQuickAddDictionary
        self.translateHotkey = .defaultTranslate

        self.appRules = AppExceptionRule.defaultRules

        self.translationSourceLanguage = "auto"
        self.translationTargetLanguage = "th"
        self.translatorAutoGrabSelection = true
        self.translatorSpellCheckEnabled = true
        self.translatorAutoCorrectEnabled = true
        self.translationHistoryEnabled = false
        self.translationRoutingMode = .auto
        self.openAIPreset = .groq
        self.openAIBaseURL = OpenAICompatiblePreset.groq.defaultBaseURL
        self.openAIModel = OpenAICompatiblePreset.groq.defaultModel
    }

    public init(from decoder: Decoder) throws {
        let defaults = MacRaySettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.uiLanguageCode = try c.decodeIfPresent(String.self, forKey: .uiLanguageCode) ?? defaults.uiLanguageCode
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin
        self.showLayoutBadgeInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showLayoutBadgeInMenuBar) ?? defaults.showLayoutBadgeInMenuBar
        self.hapticFeedbackEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticFeedbackEnabled) ?? defaults.hapticFeedbackEnabled
        self.hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? defaults.hasCompletedOnboarding
        self.autoCheckForUpdates = try c.decodeIfPresent(Bool.self, forKey: .autoCheckForUpdates) ?? defaults.autoCheckForUpdates
        self.lastUpdateCheckDate = try c.decodeIfPresent(Date.self, forKey: .lastUpdateCheckDate)
        self.lastNotifiedUpdateVersion = try c.decodeIfPresent(String.self, forKey: .lastNotifiedUpdateVersion)

        self.isMasterEnabled = try c.decodeIfPresent(Bool.self, forKey: .isMasterEnabled) ?? defaults.isMasterEnabled
        self.switcherMode = try c.decodeIfPresent(SwitcherMode.self, forKey: .switcherMode) ?? defaults.switcherMode
        self.stickyShiftCorrectionEnabled = try c.decodeIfPresent(Bool.self, forKey: .stickyShiftCorrectionEnabled) ?? defaults.stickyShiftCorrectionEnabled
        self.postFactumSymbolFixEnabled = try c.decodeIfPresent(Bool.self, forKey: .postFactumSymbolFixEnabled) ?? defaults.postFactumSymbolFixEnabled
        self.caseCyclerEnabled = try c.decodeIfPresent(Bool.self, forKey: .caseCyclerEnabled) ?? defaults.caseCyclerEnabled
        self.listAutoContinuationEnabled = try c.decodeIfPresent(Bool.self, forKey: .listAutoContinuationEnabled) ?? defaults.listAutoContinuationEnabled
        self.perAppLayoutMemoryEnabled = try c.decodeIfPresent(Bool.self, forKey: .perAppLayoutMemoryEnabled) ?? defaults.perAppLayoutMemoryEnabled
        self.protectCodeIdentifiers = try c.decodeIfPresent(Bool.self, forKey: .protectCodeIdentifiers) ?? defaults.protectCodeIdentifiers
        self.primaryLanguageCode = try c.decodeIfPresent(String.self, forKey: .primaryLanguageCode) ?? defaults.primaryLanguageCode
        self.secondaryLanguageCode = try c.decodeIfPresent(String.self, forKey: .secondaryLanguageCode) ?? defaults.secondaryLanguageCode

        self.convertWordHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .convertWordHotkey) ?? defaults.convertWordHotkey
        self.symbolFixHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .symbolFixHotkey) ?? defaults.symbolFixHotkey
        self.caseCycleHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .caseCycleHotkey) ?? defaults.caseCycleHotkey
        self.quickAddDictionaryHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .quickAddDictionaryHotkey) ?? defaults.quickAddDictionaryHotkey
        self.translateHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .translateHotkey) ?? defaults.translateHotkey

        self.appRules = try c.decodeIfPresent([AppExceptionRule].self, forKey: .appRules) ?? defaults.appRules

        self.translationSourceLanguage = try c.decodeIfPresent(String.self, forKey: .translationSourceLanguage) ?? defaults.translationSourceLanguage
        self.translationTargetLanguage = try c.decodeIfPresent(String.self, forKey: .translationTargetLanguage) ?? defaults.translationTargetLanguage
        self.translatorAutoGrabSelection = try c.decodeIfPresent(Bool.self, forKey: .translatorAutoGrabSelection) ?? defaults.translatorAutoGrabSelection
        self.translatorSpellCheckEnabled = try c.decodeIfPresent(Bool.self, forKey: .translatorSpellCheckEnabled) ?? defaults.translatorSpellCheckEnabled
        self.translatorAutoCorrectEnabled = try c.decodeIfPresent(Bool.self, forKey: .translatorAutoCorrectEnabled) ?? defaults.translatorAutoCorrectEnabled
        self.translationHistoryEnabled = try c.decodeIfPresent(Bool.self, forKey: .translationHistoryEnabled) ?? defaults.translationHistoryEnabled
        self.translationRoutingMode = try c.decodeIfPresent(TranslationRoutingMode.self, forKey: .translationRoutingMode) ?? defaults.translationRoutingMode
        let decodedPreset = try c.decodeIfPresent(OpenAICompatiblePreset.self, forKey: .openAIPreset) ?? defaults.openAIPreset
        self.openAIPreset = decodedPreset
        self.openAIBaseURL = try c.decodeIfPresent(String.self, forKey: .openAIBaseURL) ?? decodedPreset.defaultBaseURL
        let decodedModel = try c.decodeIfPresent(String.self, forKey: .openAIModel) ?? decodedPreset.defaultModel
        // Automatically migrate deprecated free-tier defaults from v1.3.0
        if decodedPreset == .groq && decodedModel == "llama-3.3-70b-versatile" {
            self.openAIModel = OpenAICompatiblePreset.groq.defaultModel
        } else if decodedPreset == .openRouter && decodedModel == "meta-llama/llama-3.3-70b-instruct:free" {
            self.openAIModel = OpenAICompatiblePreset.openRouter.defaultModel
        } else {
            self.openAIModel = decodedModel
        }
    }
}

public struct MacRayBackupBundle: Codable, Sendable {
    public var schemaVersion: Int
    public var exportedAt: Date
    public var settings: MacRaySettings
    public var customDictionaryWords: [String]

    public init(
        schemaVersion: Int = 3,
        exportedAt: Date = Date(),
        settings: MacRaySettings,
        customDictionaryWords: [String]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.settings = settings
        self.customDictionaryWords = customDictionaryWords
    }
}
