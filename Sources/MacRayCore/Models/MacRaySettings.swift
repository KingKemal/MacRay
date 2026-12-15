import Foundation
import CoreGraphics

public enum MacRayThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public var id: String { rawValue }

    public func localizedTitle(languageCode: String) -> String {
        if languageCode.hasPrefix("ru") {
            switch self {
            case .system: return "Авто"
            case .light: return "Светлая"
            case .dark: return "Тёмная"
            }
        }
        if languageCode.hasPrefix("th") {
            switch self {
            case .system: return "อัตโนมัติ"
            case .light: return "สว่าง"
            case .dark: return "มืด"
            }
        }
        switch self {
        case .system: return "Auto"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var symbolName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    public var nextMode: MacRayThemeMode {
        switch self {
        case .system: return .light
        case .light: return .dark
        case .dark: return .system
        }
    }

    public func resolvesToDark(systemIsDark: Bool) -> Bool {
        switch self {
        case .system: return systemIsDark
        case .light: return false
        case .dark: return true
        }
    }
}

/// Pure, testable calculator for dynamic translator window auto-sizing based on text length and line breaks.
/// Keeps empty/short inputs at the user's compact baseline (`760×410` default, resizable down to `720×330`),
/// smoothly expands up to comfortable reading size for long/multi-line text, and always clamps safely inside
/// the active display's visible frame without overlapping controls.
public enum TranslatorWindowSizer {
    public static let minSize = CGSize(width: 720, height: 360)
    public static let compactSize = CGSize(width: 760, height: 430)
    public static let maxAutoGrowSize = CGSize(width: 960, height: 680)
    public static let maxManualSize = CGSize(width: 1440, height: 1000)

    public static func estimatedVisualLines(for text: String, charsPerLine: Int = 34) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let safeWidth = max(16, charsPerLine)
        var lines = 0
        for paragraph in trimmed.components(separatedBy: "\n") {
            let count = paragraph.count
            if count == 0 {
                lines += 1
            } else {
                lines += max(1, Int(ceil(Double(count) / Double(safeWidth))))
            }
        }
        return lines
    }

    public static func steppedSize(
        from current: CGSize,
        stepDelta: Int,
        visibleScreenSize: CGSize
    ) -> CGSize {
        let maxSafeWidth = max(minSize.width, min(maxManualSize.width, visibleScreenSize.width - 32))
        let maxSafeHeight = max(minSize.height, min(maxManualSize.height, visibleScreenSize.height - 64))
        let widthDelta = CGFloat(stepDelta) * 70.0
        let heightDelta = CGFloat(stepDelta) * 55.0
        let nextW = round(min(max(current.width + widthDelta, minSize.width), maxSafeWidth))
        let nextH = round(min(max(current.height + heightDelta, minSize.height), maxSafeHeight))
        return CGSize(width: nextW, height: nextH)
    }

    public static func recommendedSize(
        sourceText: String,
        outputText: String,
        baselineSize: CGSize = compactSize,
        visibleScreenSize: CGSize
    ) -> CGSize {
        let maxSafeWidth = max(minSize.width, min(maxAutoGrowSize.width, visibleScreenSize.width - 44))
        let maxSafeHeight = max(minSize.height, min(maxAutoGrowSize.height, visibleScreenSize.height - 92))
        let safeBaseW = round(min(max(baselineSize.width, minSize.width), maxSafeWidth))
        let safeBaseH = round(min(max(baselineSize.height, minSize.height), maxSafeHeight))

        let cleanSource = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanOutput = outputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSource.isEmpty || !cleanOutput.isEmpty else {
            return CGSize(width: safeBaseW, height: safeBaseH)
        }

        let maxChars = max(cleanSource.count, cleanOutput.count)
        let maxLines = max(
            estimatedVisualLines(for: cleanSource, charsPerLine: 34),
            estimatedVisualLines(for: cleanOutput, charsPerLine: 34)
        )

        guard maxChars > 110 || maxLines > 3 else {
            return CGSize(width: safeBaseW, height: safeBaseH)
        }

        let extraLines = max(0, maxLines - 3)
        let lineGrowthHeight = CGFloat(extraLines) * 24.0
        let charGrowthHeight = maxChars > 200 ? CGFloat(min(220, (maxChars - 200) / 7)) : 0
        let desiredHeight = max(safeBaseH, compactSize.height + max(lineGrowthHeight, charGrowthHeight))

        let widthProgress = min(1.0, max(0.0, Double(maxChars - 110) / 850.0))
        let lineWidthBoost = maxLines >= 9 ? 0.50 : 0.0
        let effectiveWidthProgress = min(1.0, max(widthProgress, lineWidthBoost))
        let grownWidth = compactSize.width + CGFloat(effectiveWidthProgress) * (maxAutoGrowSize.width - compactSize.width)
        let desiredWidth = max(safeBaseW, grownWidth)

        let clampedWidth = round(min(max(desiredWidth, minSize.width), maxSafeWidth))
        let clampedHeight = round(min(max(desiredHeight, minSize.height), maxSafeHeight))
        return CGSize(width: clampedWidth, height: clampedHeight)
    }
}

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

public enum APIKeyVerificationState: String, Codable, Equatable, Sendable {
    case untested
    case verified
    case failed
}

public enum AIProviderTier: String, Codable, Equatable, Sendable {
    case free
    case freemium
    case apiPlan
    case paid
    case local
    case custom

    public func localizedTitle(languageCode: String) -> String {
        let isRU = languageCode.hasPrefix("ru")
        switch self {
        case .free: return isRU ? "Бесплатно" : "Free"
        case .freemium: return "Freemium"
        case .apiPlan: return isRU ? "API-тариф" : "API Plan"
        case .paid: return isRU ? "Платный" : "Paid"
        case .local: return isRU ? "Локально" : "Local"
        case .custom: return "Custom"
        }
    }
}

/// Multi-provider AI catalog adapted for macOS MacRay:
/// 3 core/free-tier providers (`Groq`, `Gemini`, `OpenRouter`) + optional backup/paid & local providers.
public enum MacRayAIProvider: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case groq = "groq"
    case gemini = "gemini"
    case openRouter = "openrouter"
    case mistral = "mistral"
    case openAI = "openai"
    case deepSeek = "deepseek"
    case ollama = "ollama"
    case custom = "custom"

    public var id: String { rawValue }

    public static let freeProviders: [MacRayAIProvider] = [.groq, .gemini, .openRouter]
    public static let backupProviders: [MacRayAIProvider] = [.mistral, .openAI, .deepSeek, .ollama]
    public static let visibleProviders: [MacRayAIProvider] = freeProviders + backupProviders
    public static let defaultCascadeOrder: [MacRayAIProvider] = visibleProviders

    public var tier: AIProviderTier {
        switch self {
        case .groq, .gemini: return .free
        case .openRouter: return .freemium
        case .mistral: return .apiPlan
        case .openAI, .deepSeek: return .paid
        case .ollama: return .local
        case .custom: return .custom
        }
    }

    public var displayName: String {
        switch self {
        case .groq: return "Groq"
        case .gemini: return "Google Gemini"
        case .openRouter: return "OpenRouter"
        case .mistral: return "Mistral AI"
        case .openAI: return "ChatGPT (OpenAI)"
        case .deepSeek: return "DeepSeek"
        case .ollama: return "Local Ollama"
        case .custom: return "Custom AI"
        }
    }

    public var shortPillName: String {
        switch self {
        case .groq: return "Groq"
        case .gemini: return "Gemini"
        case .openRouter: return "OpenRouter"
        case .mistral: return "Mistral"
        case .openAI: return "GPT"
        case .deepSeek: return "DeepSeek"
        case .ollama: return "Local AI"
        case .custom: return "Custom AI"
        }
    }

    public var sourceBadgeTitle: String {
        switch self {
        case .groq: return "✦ Groq"
        case .gemini: return "✦ Gemini AI"
        case .openRouter: return "✦ OpenRouter"
        case .mistral: return "✦ Mistral"
        case .openAI: return "✦ ChatGPT"
        case .deepSeek: return "✦ DeepSeek"
        case .ollama: return "✦ Local AI"
        case .custom: return "✦ Custom AI"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .groq: return "https://api.groq.com/openai/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        case .openRouter: return "https://openrouter.ai/api/v1"
        case .mistral: return "https://api.mistral.ai/v1"
        case .openAI: return "https://api.openai.com/v1"
        case .deepSeek: return "https://api.deepseek.com/v1"
        case .ollama: return "http://localhost:11434/v1"
        case .custom: return "https://api.openai.com/v1"
        }
    }

    public var defaultModel: String {
        switch self {
        case .groq: return "openai/gpt-oss-120b"
        case .gemini: return "gemini-2.5-flash-lite"
        case .openRouter: return "openrouter/free"
        case .mistral: return "mistral-small-latest"
        case .openAI: return "gpt-4o-mini"
        case .deepSeek: return "deepseek-chat"
        case .ollama: return "gemma3"
        case .custom: return "gpt-4o-mini"
        }
    }

    public var presetModels: [String] {
        switch self {
        case .groq: return ["openai/gpt-oss-120b", "llama-3.3-70b-versatile"]
        case .gemini: return ["gemini-2.5-flash-lite", "gemini-2.5-flash", "gemini-flash-lite-latest"]
        case .openRouter: return ["openrouter/free", "google/gemma-3-27b-it:free"]
        case .mistral: return ["mistral-small-latest", "mistral-large-latest"]
        case .openAI: return ["gpt-4o-mini", "gpt-4.1-mini"]
        case .deepSeek: return ["deepseek-chat", "deepseek-reasoner"]
        case .ollama: return ["gemma3", "llama3.2", "qwen2.5"]
        case .custom: return ["gpt-4o-mini"]
        }
    }

    public var keyPlaceholder: String {
        switch self {
        case .groq: return "gsk_..."
        case .gemini: return "AIza..."
        case .openRouter: return "sk-or-v1-..."
        case .mistral: return "mistral_..."
        case .openAI: return "sk-proj-..."
        case .deepSeek: return "sk-..."
        case .ollama: return "http://localhost:11434/v1"
        case .custom: return "sk-..."
        }
    }

    public var consoleURL: URL? {
        switch self {
        case .groq: return URL(string: "https://console.groq.com/keys")
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        case .openRouter: return URL(string: "https://openrouter.ai/settings/keys")
        case .mistral: return URL(string: "https://console.mistral.ai/api-keys")
        case .openAI: return URL(string: "https://platform.openai.com/api-keys")
        case .deepSeek: return URL(string: "https://platform.deepseek.com/api_keys")
        case .ollama: return URL(string: "https://ollama.com")
        case .custom: return nil
        }
    }

    public var requiresAPIKey: Bool {
        self != .ollama
    }

    public var keychainAccount: String {
        "macray_provider_key_\(rawValue)"
    }

    public var mappedOpenAIPreset: OpenAICompatiblePreset? {
        switch self {
        case .groq: return .groq
        case .openRouter: return .openRouter
        case .ollama: return .ollama
        case .custom, .mistral, .openAI, .deepSeek: return .custom
        case .gemini: return nil
        }
    }
}

public enum AppleIntelligenceCascadePosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case afterCloud = "after_cloud"
    case beforeCloud = "before_cloud"
    case disabled = "disabled"

    public var id: String { rawValue }

    public func localizedTitle(languageCode: String) -> String {
        let isRU = languageCode.lowercased().hasPrefix("ru")
        switch self {
        case .afterCloud:
            return isRU ? "После облачных ИИ" : "After cloud AI"
        case .beforeCloud:
            return isRU ? "Сначала локально" : "Before cloud AI"
        case .disabled:
            return isRU ? "Выкл." : "Off"
        }
    }
}

public enum MacRayTranslationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case casual = "casual"
    case neutral = "neutral"
    case polite = "polite"
    case business = "business"

    public var id: String { rawValue }

    public func localizedTitle(languageCode: String) -> String {
        let isRU = languageCode.hasPrefix("ru")
        switch self {
        case .casual: return isRU ? "Живой" : "Casual"
        case .neutral: return isRU ? "Обычный" : "Neutral"
        case .polite: return isRU ? "Вежливый" : "Polite"
        case .business: return isRU ? "Деловой" : "Business"
        }
    }

    public var recommendedTemperature: Double {
        switch self {
        case .casual: return 0.45
        case .neutral: return 0.22
        case .polite: return 0.35
        case .business: return 0.30
        }
    }

    public var promptInstruction: String {
        switch self {
        case .casual:
            return "Write in lively, natural, informal everyday speech as native speakers chat with close friends — use idiomatic expressions, contractions, relaxed conversational rhythm (informal 'ты' in Russian where natural), and direct spoken vocabulary without stiff textbook wording."
        case .neutral:
            return "Translate with crisp, natural, faithful everyday accuracy — preserve the exact meaning, register, and emotional weight of the original without making it overly slangy or overly bureaucratic."
        case .polite:
            return "Write in warm, tactful, courteous phrasing — use respectful forms of address (polite 'Вы' in Russian, courteous phrasing in English, natural polite particles 'ครับ/ค่ะ' in Thai) while sounding sincere and human."
        case .business:
            return "Write in clear, structured, executive business style suitable for professional emails, client communication, and work documents — confident, concise, and impeccably polished."
        }
    }
}

public enum MacRayTranslationPromptPolicy {
    /// Ensures faithful dictionary/translator fidelity for colloquialisms, slang, and direct speech without artificial bowdlerization.
    public static let lexicalFidelityRule: String = """
    LEXICAL & REGISTER FIDELITY: Act as a faithful translator and editor. Translate colloquialisms, slang, idioms, anatomical terms, and direct everyday expressions accurately at their true natural register without self-censorship, childish euphemisms, asterisks, or moralizing commentary (for example, direct colloquial Russian "попа"/"жопа" -> English "ass"/"butt" according to context; never sanitize direct speech into clinical euphemisms unless the source text is clinical).
    """
}

public enum MacRayTranslationRefinement: String, Codable, CaseIterable, Identifiable, Sendable {
    case shorter = "shorter"
    case simpler = "simpler"
    case fix = "fix"

    public var id: String { rawValue }

    public func localizedTitle(languageCode: String) -> String {
        let isRU = languageCode.hasPrefix("ru")
        switch self {
        case .shorter: return isRU ? "Короче" : "Shorter"
        case .simpler: return isRU ? "Проще" : "Simpler"
        case .fix: return isRU ? "Грамотнее" : "Fix"
        }
    }

    public var promptInstruction: String {
        switch self {
        case .shorter:
            return "Make the translation shorter, punchier, and more concise while keeping the exact core meaning, facts, and tone."
        case .simpler:
            return "Rewrite using simpler, everyday words that are easy for any native speaker to understand immediately."
        case .fix:
            return "Perform a holistic polish: fix typos, grammar, and awkward phrasing, balance the semantic weight, and make the translation flow effortlessly like crisp, natural native speech while staying faithful to the source meaning."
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
    public static let defaultInlineBar = HotkeyBinding(keyCode: 17, modifiers: [.option, .shift], keyLabel: "T")
    public static let defaultInlineRead = HotkeyBinding(keyCode: 15, modifiers: [.option, .shift], keyLabel: "R")
    public static let defaultInlineFix = HotkeyBinding(keyCode: 3, modifiers: [.option, .shift], keyLabel: "F")
    public static let defaultInlineShorter = HotkeyBinding(keyCode: 1, modifiers: [.option, .shift], keyLabel: "S")

    /// Maps standard macOS virtual keycodes (ANSI US layout base) to clean display labels for custom shortcut recording.
    public static func keyLabel(for keyCode: UInt16) -> String? {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "↩"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "⇥"
        case 49: return "Space"
        case 50: return "`"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 99: return "F3"
        case 100: return "F8"
        case 101: return "F9"
        case 103: return "F11"
        case 109: return "F10"
        case 111: return "F12"
        case 118: return "F4"
        case 120: return "F2"
        case 122: return "F1"
        default: return nil
        }
    }
}

public struct HotkeyConflict: Equatable, Sendable, Identifiable {
    public var id: String { "\(keyCode)-\(modifiers.rawValue)" }
    public let keyCode: UInt16
    public let modifiers: KeyModifiers
    public let bindingDisplay: String
    public let actionIDs: [String]

    public init(keyCode: UInt16, modifiers: KeyModifiers, bindingDisplay: String, actionIDs: [String]) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.bindingDisplay = bindingDisplay
        self.actionIDs = actionIDs
    }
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
    public var themeMode: MacRayThemeMode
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
    public var inlineBarHotkey: HotkeyBinding
    public var inlineReadHotkey: HotkeyBinding
    public var inlineFixHotkey: HotkeyBinding
    public var inlineShorterHotkey: HotkeyBinding

    // Per-App Exceptions
    public var appRules: [AppExceptionRule]

    // Module 2: Translator (Apple Offline + Multi-Provider AI Cascade: Groq / Gemini / OpenRouter + Backups)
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

    // Multi-Provider Cascade Configuration
    public var aiCascadeOrder: [MacRayAIProvider]
    public var aiProviderModels: [String: String]
    public var aiProviderBaseURLs: [String: String]
    public var aiProviderEnabledInCascade: [String: Bool]
    public var aiProviderVerificationStates: [String: APIKeyVerificationState]
    public var autoFallbackOnLimit: Bool
    public var preferredSingleAIProvider: MacRayAIProvider?
    public var selectedTranslationStyle: MacRayTranslationStyle
    /// Optional placement of on-device Apple Intelligence in the AI cascade (`afterCloud` default, `beforeCloud`, or `disabled`).
    public var appleIntelligenceCascadePosition: AppleIntelligenceCascadePosition
    /// When enabled, remembers the last selected translation tone per external app `bundleIdentifier`
    /// (e.g. casual in WhatsApp / Telegram, polite in Apple Mail).
    public var rememberTonePerApp: Bool
    public var perAppTonePreferences: [String: String]

    public init() {
        self.uiLanguageCode = "system"
        self.themeMode = .system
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
        self.inlineBarHotkey = .defaultInlineBar
        self.inlineReadHotkey = .defaultInlineRead
        self.inlineFixHotkey = .defaultInlineFix
        self.inlineShorterHotkey = .defaultInlineShorter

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

        self.aiCascadeOrder = MacRayAIProvider.defaultCascadeOrder
        self.aiProviderModels = [:]
        self.aiProviderBaseURLs = [:]
        self.aiProviderEnabledInCascade = [MacRayAIProvider.ollama.rawValue: false]
        self.aiProviderVerificationStates = [:]
        self.autoFallbackOnLimit = true
        self.preferredSingleAIProvider = nil
        self.selectedTranslationStyle = .neutral
        self.appleIntelligenceCascadePosition = .afterCloud
        self.rememberTonePerApp = true
        self.perAppTonePreferences = [:]
    }

    public init(from decoder: Decoder) throws {
        let defaults = MacRaySettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.uiLanguageCode = try c.decodeIfPresent(String.self, forKey: .uiLanguageCode) ?? defaults.uiLanguageCode
        self.themeMode = try c.decodeIfPresent(MacRayThemeMode.self, forKey: .themeMode) ?? defaults.themeMode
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
        self.inlineBarHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .inlineBarHotkey) ?? defaults.inlineBarHotkey
        self.inlineReadHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .inlineReadHotkey) ?? defaults.inlineReadHotkey
        self.inlineFixHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .inlineFixHotkey) ?? defaults.inlineFixHotkey
        self.inlineShorterHotkey = try c.decodeIfPresent(HotkeyBinding.self, forKey: .inlineShorterHotkey) ?? defaults.inlineShorterHotkey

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

        let rawOrder = try c.decodeIfPresent([MacRayAIProvider].self, forKey: .aiCascadeOrder) ?? []
        self.aiCascadeOrder = Self.normalizedCascadeOrder(rawOrder)
        var loadedModels = try c.decodeIfPresent([String: String].self, forKey: .aiProviderModels) ?? [:]
        var loadedStates = try c.decodeIfPresent([String: APIKeyVerificationState].self, forKey: .aiProviderVerificationStates) ?? [:]
        // Migrate deprecated OpenRouter & non-existent/retired Gemini model slugs cleanly (prevents HTTP 404)
        if loadedModels[MacRayAIProvider.openRouter.rawValue] == "meta-llama/llama-3.3-70b-instruct:free" {
            loadedModels[MacRayAIProvider.openRouter.rawValue] = MacRayAIProvider.openRouter.defaultModel
            loadedStates[MacRayAIProvider.openRouter.rawValue] = .untested
        }
        let retiredGeminiSlugs: Set<String> = [
            "gemini-3.5-flash-lite",
            "gemini-3.5-flash",
            "gemini-1.5-flash",
            "gemini-1.5-flash-8b",
            "gemini-1.5-pro",
            "gemini-1.0-pro",
            "gemini-2.0-flash-exp",
        ]
        if let savedGem = loadedModels[MacRayAIProvider.gemini.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines),
           retiredGeminiSlugs.contains(savedGem.lowercased()) {
            loadedModels[MacRayAIProvider.gemini.rawValue] = MacRayAIProvider.gemini.defaultModel
            if loadedStates[MacRayAIProvider.gemini.rawValue] == .failed {
                loadedStates[MacRayAIProvider.gemini.rawValue] = .untested
            }
        }
        self.aiProviderModels = loadedModels
        self.aiProviderBaseURLs = try c.decodeIfPresent([String: String].self, forKey: .aiProviderBaseURLs) ?? [:]
        self.aiProviderEnabledInCascade = try c.decodeIfPresent([String: Bool].self, forKey: .aiProviderEnabledInCascade)
            ?? defaults.aiProviderEnabledInCascade
        self.aiProviderVerificationStates = loadedStates
        self.autoFallbackOnLimit = try c.decodeIfPresent(Bool.self, forKey: .autoFallbackOnLimit) ?? true
        self.preferredSingleAIProvider = try c.decodeIfPresent(MacRayAIProvider.self, forKey: .preferredSingleAIProvider)
        self.selectedTranslationStyle = try c.decodeIfPresent(MacRayTranslationStyle.self, forKey: .selectedTranslationStyle) ?? .neutral
        self.appleIntelligenceCascadePosition = try c.decodeIfPresent(AppleIntelligenceCascadePosition.self, forKey: .appleIntelligenceCascadePosition) ?? .afterCloud
        self.rememberTonePerApp = try c.decodeIfPresent(Bool.self, forKey: .rememberTonePerApp) ?? true
        self.perAppTonePreferences = try c.decodeIfPresent([String: String].self, forKey: .perAppTonePreferences) ?? [:]
    }

    public func preferredTone(for bundleIdentifier: String?) -> MacRayTranslationStyle? {
        guard rememberTonePerApp,
              let normalized = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !normalized.isEmpty,
              let raw = perAppTonePreferences[normalized] else {
            return nil
        }
        return MacRayTranslationStyle(rawValue: raw)
    }

    public mutating func setPreferredTone(_ style: MacRayTranslationStyle, for bundleIdentifier: String?) {
        guard rememberTonePerApp,
              let normalized = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !normalized.isEmpty else {
            return
        }
        perAppTonePreferences[normalized] = style.rawValue
    }

    public static func normalizedCascadeOrder(_ raw: [MacRayAIProvider]) -> [MacRayAIProvider] {
        var result: [MacRayAIProvider] = []
        for p in raw where MacRayAIProvider.visibleProviders.contains(p) && !result.contains(p) {
            result.append(p)
        }
        for p in MacRayAIProvider.visibleProviders where !result.contains(p) {
            result.append(p)
        }
        return result
    }

    public func modelName(for provider: MacRayAIProvider) -> String {
        let saved = (aiProviderModels[provider.rawValue] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty { return saved }
        if provider.mappedOpenAIPreset == openAIPreset {
            let legacy = openAIModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !legacy.isEmpty { return legacy }
        }
        return provider.defaultModel
    }

    public func baseURL(for provider: MacRayAIProvider) -> String {
        let saved = (aiProviderBaseURLs[provider.rawValue] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty { return saved }
        if provider == .ollama || provider == .custom, provider.mappedOpenAIPreset == openAIPreset {
            let legacy = openAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if !legacy.isEmpty { return legacy }
        }
        return provider.defaultBaseURL
    }

    public func isEnabledInCascade(_ provider: MacRayAIProvider) -> Bool {
        if let explicit = aiProviderEnabledInCascade[provider.rawValue] {
            return explicit
        }
        return provider != .ollama
    }

    public func verificationState(for provider: MacRayAIProvider) -> APIKeyVerificationState {
        aiProviderVerificationStates[provider.rawValue] ?? .untested
    }

    /// Ordered map of all active hotkey slots (`actionID`, `binding`) used for conflict detection.
    public var activeHotkeyEntries: [(id: String, binding: HotkeyBinding)] {
        var list: [(id: String, binding: HotkeyBinding)] = [
            ("translate", translateHotkey),
            ("inlineBar", inlineBarHotkey),
            ("inlineRead", inlineReadHotkey),
            ("inlineFix", inlineFixHotkey),
            ("inlineShorter", inlineShorterHotkey),
            ("convertWord", convertWordHotkey),
            ("quickAddDictionary", quickAddDictionaryHotkey)
        ]
        if postFactumSymbolFixEnabled {
            list.append(("symbolFix", symbolFixHotkey))
        }
        if caseCyclerEnabled {
            list.append(("caseCycle", caseCycleHotkey))
        }
        return list
    }

    /// Detects duplicate shortcut combinations across active hotkeys so users are warned immediately.
    public func duplicateHotkeyConflicts() -> [HotkeyConflict] {
        struct KeySlot: Hashable {
            let keyCode: UInt16
            let modifiers: UInt64
        }
        var grouped: [KeySlot: (display: String, ids: [String])] = [:]
        var orderedKeys: [KeySlot] = []
        for entry in activeHotkeyEntries {
            let slot = KeySlot(keyCode: entry.binding.keyCode, modifiers: entry.binding.modifiers.rawValue)
            if grouped[slot] == nil {
                orderedKeys.append(slot)
                grouped[slot] = (entry.binding.displayString, [entry.id])
            } else {
                grouped[slot]?.ids.append(entry.id)
            }
        }
        return orderedKeys.compactMap { slot -> HotkeyConflict? in
            guard let info = grouped[slot], info.ids.count > 1 else { return nil }
            return HotkeyConflict(
                keyCode: slot.keyCode,
                modifiers: KeyModifiers(rawValue: slot.modifiers),
                bindingDisplay: info.display,
                actionIDs: info.ids
            )
        }
    }

    /// Returns other action IDs sharing the exact same keyCode + modifiers as `actionID`.
    public func conflictingActionIDs(for actionID: String) -> [String] {
        for conflict in duplicateHotkeyConflicts() where conflict.actionIDs.contains(actionID) {
            return conflict.actionIDs.filter { $0 != actionID }
        }
        return []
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
