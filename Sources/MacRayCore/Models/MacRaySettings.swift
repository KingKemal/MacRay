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

    /// Bypasses cloud/on-device AI cascade for empty or single-character inputs (`trimmed.count <= 1`)
    /// so single keystrokes never trigger multi-second provider fallbacks.
    public static func shouldBypassAICascade(for text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count <= 1
    }

    /// Deduplicates `Window/Resize autoSize` log emissions so identical settled sizes (< 2pt delta) never spam `macray.log`.
    public static func shouldEmitSettledAutoSizeLog(lastLogged: CGSize?, candidate: CGSize, tolerance: CGFloat = 2.0) -> Bool {
        guard let last = lastLogged else { return true }
        return abs(last.width - candidate.width) >= tolerance || abs(last.height - candidate.height) >= tolerance
    }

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

/// Pure, cross-platform window/popover focus, hold, deactivation, and Settings/Expand size policy.
/// Keeps `Sources/MacRayCore` free of AppKit while enabling deterministic unit-test verification of
/// popover hold rules, Settings auto-reset on deactivation, and mode-transition sizing invariants.
public enum TranslatorWindowFocusPolicy {
    public static let settingsMinSize = CGSize(width: 820, height: 540)

    /// Returns the 6 top Settings tab titles for `en`, `ru`, or `th` so dynamic header width can be calculated deterministically.
    public static func settingsTopTabTitles(forLanguageCode languageCode: String) -> [String] {
        let code = MacRayLocalizer.normalizeUILanguageCode(languageCode)
        switch code {
        case "ru":
            return ["Перевод и ИИ", "Раскладка", "Шорткаты", "Система", "Логи и синк", "Об авторе"]
        case "th":
            return ["แปลและ AI", "แป้นพิมพ์", "คีย์ลัด", "ระบบ", "ล็อกและซิงค์", "เกี่ยวกับ"]
        default:
            return ["Translate & AI", "Layout", "Shortcuts", "System", "Logs & Sync", "About"]
        }
    }

    /// Estimates the exact horizontal width needed by the 6-tab Settings header bar (left `<` + 6 icon/title pills + `theme` + `×`)
    /// so no tab ever clips or truncates in EN, RU, or TH.
    public static func estimatedSettingsHeaderMinWidth(forLanguageCode languageCode: String) -> CGFloat {
        let titles = settingsTopTabTitles(forLanguageCode: languageCode)
        let pillsWidth = titles.reduce(CGFloat(0)) { acc, title in
            // 12pt icon + 5pt gap + ~7.6pt per glyph at 12.5pt semibold + 20pt horizontal pill padding
            acc + 37.0 + CGFloat(title.count) * 7.6
        }
        let interPillGaps = CGFloat(max(0, titles.count - 1)) * 3.0 + 6.0 // track padding
        let headerControls: CGFloat = 30.0 + 66.0 + 24.0 + 20.0 // back (30) + theme+close (66) + margins (24) + spacers (20)
        return ceil(pillsWidth + interPillGaps + headerControls)
    }

    public static func minimumSettingsSize(forLanguageCode languageCode: String) -> CGSize {
        let requiredWidth = max(settingsMinSize.width, estimatedSettingsHeaderMinWidth(forLanguageCode: languageCode))
        return CGSize(width: requiredWidth, height: settingsMinSize.height)
    }

    public struct DeactivationDecision: Equatable, Sendable {
        public let shouldResetSettings: Bool
        public let useTransientPopoverBehavior: Bool
        public let shouldClosePopover: Bool
        public let shouldHideFloatingPanel: Bool
        public let shouldResignKeyWithoutClosing: Bool

        public init(
            shouldResetSettings: Bool,
            useTransientPopoverBehavior: Bool,
            shouldClosePopover: Bool,
            shouldHideFloatingPanel: Bool,
            shouldResignKeyWithoutClosing: Bool
        ) {
            self.shouldResetSettings = shouldResetSettings
            self.useTransientPopoverBehavior = useTransientPopoverBehavior
            self.shouldClosePopover = shouldClosePopover
            self.shouldHideFloatingPanel = shouldHideFloatingPanel
            self.shouldResignKeyWithoutClosing = shouldResignKeyWithoutClosing
        }
    }

    /// Holds the anchored popover open ONLY when explicitly pinned (`📌`) or while an in-app modal file dialog
    /// (`NSOpenPanel` / `NSSavePanel`) is presented. Never holds an unpinned popover open for Settings,
    /// Onboarding, or streaming so clicking into another app always dismisses cleanly.
    public static func shouldHoldPopoverOpen(isPinned: Bool, hasModalWindow: Bool) -> Bool {
        isPinned || hasModalWindow
    }

    /// Evaluates exact state mutations when MacRay loses active status to another application or outside click.
    public static func evaluateDeactivation(
        isPinned: Bool,
        hasModalWindow: Bool,
        isTransitioningPresentation: Bool,
        isShowingSettingsInWindow: Bool,
        isPopoverShown: Bool,
        isFloatingPanelVisible: Bool
    ) -> DeactivationDecision {
        let hold = shouldHoldPopoverOpen(isPinned: isPinned, hasModalWindow: hasModalWindow)
        guard !isTransitioningPresentation, !hasModalWindow else {
            return DeactivationDecision(
                shouldResetSettings: false,
                useTransientPopoverBehavior: !hold,
                shouldClosePopover: false,
                shouldHideFloatingPanel: false,
                shouldResignKeyWithoutClosing: false
            )
        }

        if isPinned {
            return DeactivationDecision(
                shouldResetSettings: false,
                useTransientPopoverBehavior: false,
                shouldClosePopover: false,
                shouldHideFloatingPanel: false,
                shouldResignKeyWithoutClosing: isPopoverShown || isFloatingPanelVisible
            )
        }

        return DeactivationDecision(
            shouldResetSettings: isShowingSettingsInWindow,
            useTransientPopoverBehavior: true,
            shouldClosePopover: isPopoverShown,
            shouldHideFloatingPanel: isFloatingPanelVisible,
            shouldResignKeyWithoutClosing: false
        )
    }

    /// Resolves whether `isShowingSettingsInWindow` should remain active when opening the translator window.
    public static func resolvedSettingsVisibilityOnOpen(
        currentlyShown: Bool,
        preserveSettingsView: Bool,
        currentSettingsFlag: Bool
    ) -> Bool {
        if preserveSettingsView {
            return currentSettingsFlag
        }
        if !currentlyShown {
            return false
        }
        return currentSettingsFlag
    }

    /// Computes non-conflicting size and saved compact baseline across Translator <-> Settings/Onboarding
    /// and Compact <-> Expanded (`⌘⇧F`) transitions.
    public static func resolveContentModeSize(
        isSettingsOrOnboarding: Bool,
        isExpandedReadingMode: Bool,
        currentSize: CGSize,
        baselineSize: CGSize,
        preSettingsSize: CGSize?,
        languageCode: String = "en"
    ) -> (targetSize: CGSize, updatedPreSettingsSize: CGSize?) {
        let minSettings = minimumSettingsSize(forLanguageCode: languageCode)
        if isSettingsOrOnboarding {
            if isExpandedReadingMode {
                let target = CGSize(
                    width: max(currentSize.width, minSettings.width),
                    height: max(currentSize.height, minSettings.height)
                )
                return (target, preSettingsSize)
            }
            let saved = preSettingsSize ?? baselineSize
            let target = CGSize(
                width: max(currentSize.width, minSettings.width),
                height: max(currentSize.height, minSettings.height)
            )
            return (target, saved)
        } else {
            if isExpandedReadingMode {
                return (currentSize, nil)
            }
            let restored = preSettingsSize ?? baselineSize
            return (restored, nil)
        }
    }
}

/// Pure, cross-platform dismissal rules for the non-activating inline selection popup (`⌥⇧T`)
/// so it never remains orphaned over unrelated applications, password fields, or cleared selections.
public enum InlineOverlayDismissPolicy {
    public static func shouldDismissOnApplicationActivated(
        activatedPID: Int32,
        ownPID: Int32,
        targetPID: Int32?,
        isMainTranslatorVisible: Bool
    ) -> Bool {
        if activatedPID == ownPID {
            return isMainTranslatorVisible
        }
        guard let targetPID else {
            return true
        }
        return activatedPID != targetPID
    }

    public static func shouldDismissOnApplicationTerminated(
        terminatedPID: Int32,
        targetPID: Int32?
    ) -> Bool {
        guard let targetPID else { return false }
        return terminatedPID == targetPID
    }

    public static func shouldDismissOnWatchdogTick(
        isPasswordContext: Bool,
        isPromptKeyFocused: Bool,
        frontmostPID: Int32?,
        ownPID: Int32,
        targetPID: Int32?,
        hasCapturedTarget: Bool,
        isTargetSelectionStillActive: Bool
    ) -> Bool {
        if isPasswordContext {
            return true
        }
        if isPromptKeyFocused {
            return false
        }
        if let frontmostPID, frontmostPID != ownPID {
            if let targetPID, frontmostPID != targetPID {
                return true
            }
        }
        if hasCapturedTarget && !isTargetSelectionStillActive {
            return true
        }
        return false
    }
}

/// Pure geometry & anti-truncation metrics for the 50% / 50% Tone and Refinement Liquid Glass pill strips
/// across compact popover (`720–760 pt`) and expanded window (`⌘⇧F`) widths on EN, RU, and TH locales.
public enum ToneStripLayoutPolicy {
    public static let segmentHeight: CGFloat = 28
    public static let trackHorizontalPadding: CGFloat = 4
    public static let trackVerticalPadding: CGFloat = 3
    public static let trackHeight: CGFloat = segmentHeight + trackVerticalPadding * 2 // 34 pt
    public static let segmentSpacing: CGFloat = 4
    public static let segmentHorizontalPadding: CGFloat = 7
    public static let horizontalMargin: CGFloat = 12
    public static let columnGutter: CGFloat = 12

    public static func columnWidth(forWindowWidth windowWidth: CGFloat) -> CGFloat {
        max(0, (windowWidth - horizontalMargin * 2 - columnGutter) * 0.5)
    }

    public static func segmentWidth(forWindowWidth windowWidth: CGFloat, segmentCount: Int) -> CGFloat {
        guard segmentCount > 0 else { return 0 }
        let col = columnWidth(forWindowWidth: windowWidth)
        let inner = col - trackHorizontalPadding * 2 - CGFloat(max(0, segmentCount - 1)) * segmentSpacing
        return max(0, floor(inner / CGFloat(segmentCount)))
    }

    /// Conservatively estimates required single-line label width (at 12pt medium/semibold) including horizontal padding
    /// to verify zero `...` truncation across EN, RU, and TH in compact and expanded layouts.
    public static func estimatedRequiredLabelWidth(for title: String) -> CGFloat {
        let count = CGFloat(title.count)
        return ceil(count * 7.4) + segmentHorizontalPadding * 2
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
        switch self {
        case .free: return MacRayLocalizer.tr(languageCode: languageCode, en: "Free", ru: "Бесплатно", th: "ฟรี")
        case .freemium: return "Freemium"
        case .apiPlan: return MacRayLocalizer.tr(languageCode: languageCode, en: "API Plan", ru: "API-тариф", th: "แผน API")
        case .paid: return MacRayLocalizer.tr(languageCode: languageCode, en: "Paid", ru: "Платный", th: "แบบชำระเงิน")
        case .local: return MacRayLocalizer.tr(languageCode: languageCode, en: "Local", ru: "Локально", th: "ในเครื่อง")
        case .custom: return MacRayLocalizer.tr(languageCode: languageCode, en: "Custom", ru: "Свой", th: "กำหนดเอง")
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
        switch self {
        case .afterCloud:
            return MacRayLocalizer.tr(languageCode: languageCode, en: "After cloud AI", ru: "После облачных ИИ", th: "หลัง AI บนคลาวด์")
        case .beforeCloud:
            return MacRayLocalizer.tr(languageCode: languageCode, en: "Before cloud AI", ru: "Сначала локально", th: "เริ่มในเครื่องก่อน")
        case .disabled:
            return MacRayLocalizer.tr(languageCode: languageCode, en: "Off", ru: "Выкл.", th: "ปิด")
        }
    }
}

public enum MacRayTranslationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case casual = "casual"
    case neutral = "neutral"
    case polite = "polite"

    public var id: String { rawValue }

    /// Backward-compatible migration initializer mapping retired 4th-tone `"business"` / `"formal"` values cleanly to `.polite`.
    public init?(migratingRawValue raw: String) {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "casual", "lively":
            self = .casual
        case "neutral", "normal", "standard":
            self = .neutral
        case "polite", "business", "formal":
            self = .polite
        default:
            return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "neutral"
        self = Self(migratingRawValue: raw) ?? .neutral
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public func localizedTitle(languageCode: String) -> String {
        if languageCode.hasPrefix("ru") {
            switch self {
            case .casual: return "Живой"
            case .neutral: return "Обычный"
            case .polite: return "Вежливый"
            }
        }
        if languageCode.hasPrefix("th") {
            switch self {
            case .casual: return "กันเอง"
            case .neutral: return "ทั่วไป"
            case .polite: return "สุภาพ"
            }
        }
        switch self {
        case .casual: return "Casual"
        case .neutral: return "Neutral"
        case .polite: return "Polite"
        }
    }

    public var recommendedTemperature: Double {
        switch self {
        case .casual: return 0.45
        case .neutral: return 0.22
        case .polite: return 0.32
        }
    }

    public var promptInstruction: String {
        switch self {
        case .casual:
            return "Write in lively, natural, informal everyday speech as native speakers chat with close friends — use idiomatic expressions, contractions, relaxed conversational rhythm (informal 'ты' in Russian where natural), and direct spoken vocabulary without stiff textbook wording."
        case .neutral:
            return "Translate with crisp, natural, faithful everyday accuracy — preserve the exact meaning, register, and emotional weight of the original without making it overly slangy or overly bureaucratic."
        case .polite:
            return "Write in courteous, tactful, and polished phrasing suitable for respectful everyday or professional/business communication — use polite forms of address ('Вы' in Russian, courteous phrasing in English, natural polite particles 'ครับ/ค่ะ' in Thai) while sounding sincere and natural."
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
        if languageCode.hasPrefix("ru") {
            switch self {
            case .shorter: return "Короче"
            case .simpler: return "Проще"
            case .fix: return "Грамотнее"
            }
        }
        if languageCode.hasPrefix("th") {
            switch self {
            case .shorter: return "สั้นลง"
            case .simpler: return "ง่ายขึ้น"
            case .fix: return "สละสลวย"
            }
        }
        switch self {
        case .shorter: return "Shorter"
        case .simpler: return "Simpler"
        case .fix: return "Fix"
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

    /// Detects collisions with reserved macOS system shortcuts (Spotlight, Input Source switch, App Switcher, Quit, Hide, Close).
    public func systemConflictWarning(languageCode: String) -> String? {
        if keyCode == 49 && modifiers == [.command] {
            return MacRayLocalizer.tr(languageCode: languageCode, en: "Conflicts with macOS Spotlight (⌘Space)", ru: "Конфликтует с macOS Spotlight (⌘Space)", th: "ซ้ำกับ macOS Spotlight (⌘Space)")
        }
        if keyCode == 49 && modifiers == [.control] {
            return MacRayLocalizer.tr(languageCode: languageCode, en: "Conflicts with macOS Input Source switch (⌃Space)", ru: "Конфликтует со сменой раскладки macOS (⌃Space)", th: "ซ้ำกับการเปลี่ยนภาษาของ macOS (⌃Space)")
        }
        if keyCode == 2 && modifiers == [.command, .control] {
            return MacRayLocalizer.tr(languageCode: languageCode, en: "Conflicts with macOS Look Up Dictionary (⌃⌘D)", ru: "Конфликтует с системным словарём macOS (⌃⌘D)", th: "ซ้ำกับพจนานุกรมระบบ macOS (⌃⌘D)")
        }
        if modifiers == [.command] && [0, 1, 4, 6, 7, 8, 9, 12, 13, 46, 48].contains(keyCode) {
            return MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "Conflicts with standard macOS shortcut (\(displayString))",
                ru: "Конфликтует со стандартной командой macOS (\(displayString))",
                th: "ซ้ำกับปุ่มลัดมาตรฐานของ macOS (\(displayString))"
            )
        }
        return nil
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
        self.postFactumSymbolFixEnabled = false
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
        let rawTonePrefs = try c.decodeIfPresent([String: String].self, forKey: .perAppTonePreferences) ?? [:]
        var migratedTonePrefs: [String: String] = [:]
        for (bundleID, rawStyle) in rawTonePrefs {
            if let migrated = MacRayTranslationStyle(migratingRawValue: rawStyle) {
                migratedTonePrefs[bundleID.lowercased()] = migrated.rawValue
            }
        }
        self.perAppTonePreferences = migratedTonePrefs
    }

    public func preferredTone(for bundleIdentifier: String?) -> MacRayTranslationStyle? {
        guard rememberTonePerApp,
              let normalized = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !normalized.isEmpty,
              let raw = perAppTonePreferences[normalized] else {
            return nil
        }
        return MacRayTranslationStyle(migratingRawValue: raw)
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

    /// Ordered map of the 5 clean, non-overlapping active global hotkey slots used for conflict detection.
    /// Retired narrow/redundant global bindings (`inlineRead`, `inlineFix`, `inlineShorter`, `symbolFix`)
    /// are excluded from global hotkey interception to prevent shortcut clutter and OS collisions.
    public var activeHotkeyEntries: [(id: String, binding: HotkeyBinding)] {
        var list: [(id: String, binding: HotkeyBinding)] = [
            ("translate", translateHotkey),
            ("inlineBar", inlineBarHotkey),
            ("convertWord", convertWordHotkey)
        ]
        if caseCyclerEnabled {
            list.append(("caseCycle", caseCycleHotkey))
        }
        list.append(("quickAddDictionary", quickAddDictionaryHotkey))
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
