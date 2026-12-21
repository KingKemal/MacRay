import Foundation
import NaturalLanguage
import Translation

public enum TranslationEngineSource: Equatable, Sendable {
    case appleOffline
    case appleIntelligence
    case geminiAI
    case openAICompatible(OpenAICompatiblePreset)
    case aiProvider(MacRayAIProvider)

    public static func from(provider: MacRayAIProvider) -> TranslationEngineSource {
        switch provider {
        case .gemini:
            return .geminiAI
        case .groq:
            return .openAICompatible(.groq)
        case .openRouter:
            return .openAICompatible(.openRouter)
        case .ollama:
            return .openAICompatible(.ollama)
        case .custom:
            return .openAICompatible(.custom)
        case .mistral, .openAI, .deepSeek:
            return .aiProvider(provider)
        }
    }

    public var badgeTitle: String {
        switch self {
        case .appleOffline:
            return "Apple Offline"
        case .appleIntelligence:
            return "✦ Apple Intelligence"
        case .geminiAI:
            return "✦ Gemini AI"
        case .openAICompatible(let preset):
            return preset.sourceBadgeTitle
        case .aiProvider(let provider):
            return provider.sourceBadgeTitle
        }
    }

    public var isAIProvider: Bool {
        self != .appleOffline
    }
}

public struct CascadeProviderConfig: Equatable, Sendable {
    public let provider: MacRayAIProvider
    public let apiKey: String?
    public let model: String
    public let baseURL: String
    public let enabledInCascade: Bool
    public let verificationState: APIKeyVerificationState

    public init(
        provider: MacRayAIProvider,
        apiKey: String?,
        model: String? = nil,
        baseURL: String? = nil,
        enabledInCascade: Bool = true,
        verificationState: APIKeyVerificationState = .untested
    ) {
        self.provider = provider
        let cleanKey = apiKey.map(KeychainStore.sanitizeKey)
        self.apiKey = (cleanKey?.isEmpty == true) ? nil : cleanKey
        let cleanModel = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.model = cleanModel.isEmpty ? provider.defaultModel : cleanModel
        let cleanBase = baseURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.baseURL = cleanBase.isEmpty ? provider.defaultBaseURL : cleanBase
        self.enabledInCascade = enabledInCascade
        self.verificationState = verificationState
    }

    public var isConfigured: Bool {
        if provider == .gemini {
            return !(apiKey?.isEmpty ?? true)
        }
        guard !baseURL.isEmpty, !model.isEmpty else { return false }
        return provider.requiresAPIKey ? !(apiKey?.isEmpty ?? true) : true
    }

    public var isOpenRouterFreeModel: Bool {
        guard provider == .openRouter else { return false }
        let lower = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.isEmpty || lower == "openrouter/free"
    }
}

public struct CascadeRequestConfig: Equatable, Sendable {
    public let routingMode: TranslationRoutingMode
    public let preferredSingleProvider: MacRayAIProvider?
    public let autoFallbackOnLimit: Bool
    public let orderedProviders: [CascadeProviderConfig]

    public init(
        routingMode: TranslationRoutingMode = .auto,
        preferredSingleProvider: MacRayAIProvider? = nil,
        autoFallbackOnLimit: Bool = true,
        orderedProviders: [CascadeProviderConfig] = []
    ) {
        self.routingMode = routingMode
        self.preferredSingleProvider = preferredSingleProvider
        self.autoFallbackOnLimit = autoFallbackOnLimit
        self.orderedProviders = orderedProviders
    }

    public var configuredProviders: [CascadeProviderConfig] {
        orderedProviders.filter(\.isConfigured)
    }

    public var cascadeEnabledProviders: [CascadeProviderConfig] {
        orderedProviders.filter { $0.isConfigured && $0.enabledInCascade }
    }
}

public struct ProviderRuntimeSnapshot: Equatable, Sendable {
    public let cooldownUntil: [MacRayAIProvider: Date]
    public let authErrorProviders: Set<MacRayAIProvider>

    public init(
        cooldownUntil: [MacRayAIProvider: Date] = [:],
        authErrorProviders: Set<MacRayAIProvider> = []
    ) {
        self.cooldownUntil = cooldownUntil
        self.authErrorProviders = authErrorProviders
    }
}

public struct CascadeExecutionOutcome: Equatable, Sendable {
    public let translatedText: String?
    public let usedProvider: MacRayAIProvider?
    public let engineSource: TranslationEngineSource
    public let fallbackShortHint: String?
    public let fallbackDetail: String?
    public let didFallbackBetweenAIProviders: Bool
    public let updatedVerificationStates: [MacRayAIProvider: APIKeyVerificationState]
    public let isOfflineNetwork: Bool

    public init(
        translatedText: String? = nil,
        usedProvider: MacRayAIProvider? = nil,
        engineSource: TranslationEngineSource = .appleOffline,
        fallbackShortHint: String? = nil,
        fallbackDetail: String? = nil,
        didFallbackBetweenAIProviders: Bool = false,
        updatedVerificationStates: [MacRayAIProvider: APIKeyVerificationState] = [:],
        isOfflineNetwork: Bool = false
    ) {
        self.translatedText = translatedText
        self.usedProvider = usedProvider
        self.engineSource = engineSource
        self.fallbackShortHint = fallbackShortHint
        self.fallbackDetail = fallbackDetail
        self.didFallbackBetweenAIProviders = didFallbackBetweenAIProviders
        self.updatedVerificationStates = updatedVerificationStates
        self.isOfflineNetwork = isOfflineNetwork
    }
}

public struct ProviderKeyVerificationResult: Equatable, Sendable {
    public let isValid: Bool
    public let verificationState: APIKeyVerificationState
    public let message: String
    public let cooldownSeconds: Int?
    public let modelUsed: String?

    public init(
        isValid: Bool,
        verificationState: APIKeyVerificationState,
        message: String,
        cooldownSeconds: Int? = nil,
        modelUsed: String? = nil
    ) {
        self.isValid = isValid
        self.verificationState = verificationState
        self.message = message
        self.cooldownSeconds = cooldownSeconds
        self.modelUsed = modelUsed
    }
}

public struct TranslationRequestConfig: Equatable, Sendable {
    public let routingMode: TranslationRoutingMode
    public let geminiAPIKey: String?
    public let openAIPreset: OpenAICompatiblePreset
    public let openAIBaseURL: String
    public let openAIModel: String
    public let openAIAPIKey: String?

    public init(
        routingMode: TranslationRoutingMode = .auto,
        geminiAPIKey: String? = nil,
        openAIPreset: OpenAICompatiblePreset = .groq,
        openAIBaseURL: String = OpenAICompatiblePreset.groq.defaultBaseURL,
        openAIModel: String = OpenAICompatiblePreset.groq.defaultModel,
        openAIAPIKey: String? = nil
    ) {
        self.routingMode = routingMode
        self.geminiAPIKey = geminiAPIKey.map(KeychainStore.sanitizeKey)
        self.openAIPreset = openAIPreset
        self.openAIBaseURL = openAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.openAIModel = openAIModel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.openAIAPIKey = openAIAPIKey.map(KeychainStore.sanitizeKey)
    }

    public var hasGeminiKey: Bool {
        !(geminiAPIKey?.isEmpty ?? true)
    }

    public var hasOpenAIKey: Bool {
        !(openAIAPIKey?.isEmpty ?? true)
    }

    public var canAttemptOpenAIProvider: Bool {
        guard !openAIBaseURL.isEmpty && !openAIModel.isEmpty else { return false }
        return openAIPreset.requiresAPIKey ? hasOpenAIKey : true
    }
}

public struct TranslationRouteResult: Equatable, Sendable {
    public let translatedText: String
    public let sourceLanguageCode: String
    public let targetLanguageCode: String
    public let source: TranslationEngineSource
    public let fellBackToAppleOffline: Bool
    public let fallbackReason: String?
    public let fallbackShortHint: String?
    public let statusMessage: String?

    public init(
        translatedText: String,
        sourceLanguageCode: String,
        targetLanguageCode: String,
        source: TranslationEngineSource,
        fellBackToAppleOffline: Bool = false,
        fallbackReason: String? = nil,
        fallbackShortHint: String? = nil,
        statusMessage: String? = nil
    ) {
        self.translatedText = translatedText
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguageCode = targetLanguageCode
        self.source = source
        self.fellBackToAppleOffline = fellBackToAppleOffline
        self.fallbackReason = fallbackReason
        self.fallbackShortHint = fallbackShortHint
        self.statusMessage = statusMessage
    }
}

public enum OfflineTranslationPackStatus: Equatable, Sendable {
    case installed
    case supportedNeedsSystemDownload
    case unsupported
}

public protocol NativeTranslationBackend: Sendable {
    func languagePairStatus(sourceCode: String, targetCode: String) async -> OfflineTranslationPackStatus
    func translateInstalled(text: String, sourceCode: String, targetCode: String) async throws -> String
}

public struct SystemNativeTranslationBackend: NativeTranslationBackend {
    public init() {}

    public func languagePairStatus(sourceCode: String, targetCode: String) async -> OfflineTranslationPackStatus {
        let availability = LanguageAvailability()
        let source = Locale.Language(identifier: sourceCode)
        let target = Locale.Language(identifier: targetCode)
        let status = await availability.status(from: source, to: target)
        switch status {
        case .installed:
            return .installed
        case .supported:
            return .supportedNeedsSystemDownload
        case .unsupported:
            return .unsupported
        @unknown default:
            return .unsupported
        }
    }

    public func translateInstalled(text: String, sourceCode: String, targetCode: String) async throws -> String {
        let session = TranslationSession(
            installedSource: Locale.Language(identifier: sourceCode),
            target: Locale.Language(identifier: targetCode)
        )
        guard text.contains("\n") else {
            let response = try await session.translate(text)
            return response.targetText
        }
        let rawLines = text.components(separatedBy: "\n")
        let nonEmptyIndices = rawLines.indices.filter {
            !rawLines[$0].trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard !nonEmptyIndices.isEmpty else { return text }
        var outputLines = rawLines
        let chunkSize = 32
        var offset = 0
        while offset < nonEmptyIndices.count {
            let end = min(offset + chunkSize, nonEmptyIndices.count)
            let batchIndices = Array(nonEmptyIndices[offset..<end])
            let requests = batchIndices.map { idx in
                TranslationSession.Request(sourceText: rawLines[idx], clientIdentifier: String(idx))
            }
            let responses = try await session.translations(from: requests)
            for response in responses {
                if let idStr = response.clientIdentifier, let lineIdx = Int(idStr), lineIdx < outputLines.count {
                    outputLines[lineIdx] = response.targetText
                }
            }
            offset = end
        }
        return outputLines.joined(separator: "\n")
    }
}

/// Unified multi-provider translation router supporting:
/// - Apple Offline Translation (default, 100% free & local)
/// - Google Gemini API (`AIza...` Developer API & `AQ....` Vertex AI Express + model fallback chain)
/// - OpenAI-compatible AI providers (Groq, OpenRouter, Local Ollama, Custom)
/// with automatic silent fallback to Apple Offline and structured HTTP error hints.
public actor TranslationRouterService {
    private let nativeBackend: any NativeTranslationBackend
    private let geminiClient: any GeminiHTTPClient
    private let openAIClient: any OpenAICompatibleHTTPClient

    /// Per-provider rate-limit / timeout / transient cooldown deadlines so repeated requests route
    /// cleanly to backup providers or Apple Offline instead of hammering rate-limited APIs.
    private var providerCooldownUntil: [String: Date] = [:]
    /// Escalating strike counter per provider (`60s -> 120s -> 300s`, matching MacRay Mobile cascade).
    private var providerCooldownStrikes: [String: Int] = [:]
    /// Providers with permanent auth/billing errors (`401/403`) deprioritized until re-verified.
    private var providerAuthErrorKeys: Set<String> = []
    /// Deduplication timestamps for fallback warning logs so identical errors never spam `macray.log`.
    private var lastLoggedFallbackAt: [String: Date] = [:]

    public static let cooldownEscalationSeconds: [TimeInterval] = [60, 120, 300]
    public static let defaultRateLimitCooldownSeconds: TimeInterval = 60
    public static let minRateLimitCooldownSeconds: TimeInterval = 15
    public static let maxRateLimitCooldownSeconds: TimeInterval = 300
    public static let timeoutCooldownSeconds: TimeInterval = 60
    public static let serverTransientCooldownSeconds: TimeInterval = 45

    public init(
        nativeBackend: any NativeTranslationBackend = SystemNativeTranslationBackend(),
        geminiClient: any GeminiHTTPClient = GeminiTranslationService(),
        openAIClient: any OpenAICompatibleHTTPClient = OpenAICompatibleTranslationService()
    ) {
        self.nativeBackend = nativeBackend
        self.geminiClient = geminiClient
        self.openAIClient = openAIClient
    }

    public static func providerKey(for preset: OpenAICompatiblePreset) -> String {
        "openai:\(preset.rawValue)"
    }

    public static func providerKey(for provider: MacRayAIProvider) -> String {
        switch provider {
        case .gemini: return geminiProviderKey
        case .groq: return providerKey(for: OpenAICompatiblePreset.groq)
        case .openRouter: return providerKey(for: OpenAICompatiblePreset.openRouter)
        case .ollama: return providerKey(for: OpenAICompatiblePreset.ollama)
        case .custom: return providerKey(for: OpenAICompatiblePreset.custom)
        case .mistral, .openAI, .deepSeek: return "provider:\(provider.rawValue)"
        }
    }

    public static let geminiProviderKey: String = "gemini"

    public func isProviderInCooldown(_ providerKey: String, now: Date = Date()) -> Bool {
        guard let until = providerCooldownUntil[providerKey] else { return false }
        if now >= until {
            providerCooldownUntil.removeValue(forKey: providerKey)
            return false
        }
        return true
    }

    public func isOnCooldown(_ provider: MacRayAIProvider, now: Date = Date()) -> Bool {
        isProviderInCooldown(Self.providerKey(for: provider), now: now)
    }

    public func remainingCooldownSeconds(for provider: MacRayAIProvider, now: Date = Date()) -> Int {
        let rem = cooldownRemainingSeconds(for: Self.providerKey(for: provider), now: now)
        return rem > 0 ? max(1, Int(ceil(rem))) : 0
    }

    public func cooldownRemainingSeconds(for providerKey: String, now: Date = Date()) -> TimeInterval {
        guard let until = providerCooldownUntil[providerKey], until > now else {
            providerCooldownUntil.removeValue(forKey: providerKey)
            return 0
        }
        return until.timeIntervalSince(now)
    }

    public func clearProviderCooldown(_ providerKey: String) {
        providerCooldownUntil.removeValue(forKey: providerKey)
        providerCooldownStrikes.removeValue(forKey: providerKey)
        providerAuthErrorKeys.remove(providerKey)
    }

    public func clearStatus(for provider: MacRayAIProvider) {
        clearProviderCooldown(Self.providerKey(for: provider))
    }

    public func pruneExpiredCooldowns(now: Date = Date()) {
        for (key, until) in providerCooldownUntil where until <= now {
            providerCooldownUntil.removeValue(forKey: key)
        }
    }

    public func runtimeSnapshot(now: Date = Date()) -> ProviderRuntimeSnapshot {
        pruneExpiredCooldowns(now: now)
        var cooldownMap: [MacRayAIProvider: Date] = [:]
        var authSet: Set<MacRayAIProvider> = []
        for provider in MacRayAIProvider.allCases {
            let key = Self.providerKey(for: provider)
            if let until = providerCooldownUntil[key], until > now {
                cooldownMap[provider] = until
            }
            if providerAuthErrorKeys.contains(key) {
                authSet.insert(provider)
            }
        }
        return ProviderRuntimeSnapshot(cooldownUntil: cooldownMap, authErrorProviders: authSet)
    }

    /// Pre-flight check before calling an AI provider (both streaming and non-streaming):
    /// blocks doomed HTTP 413 oversized payloads and active HTTP 429 cooldown windows.
    public func checkProviderEligibility(
        providerKey: String,
        providerDisplayName: String,
        text: String,
        baseURL: String,
        model: String,
        languageCode: String = "en",
        now: Date = Date()
    ) -> (allowed: Bool, fallbackReason: String?, shortHint: String?) {
        let remaining = cooldownRemainingSeconds(for: providerKey, now: now)
        if remaining > 0 {
            let secs = Int(ceil(remaining))
            let reason = MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "\(providerDisplayName) rate-limit cooldown active (\(secs)s remaining) — using Apple Offline",
                ru: "Пауза лимита \(providerDisplayName) (осталось \(secs) с) — используется Apple Offline",
                th: "\(providerDisplayName) ติดจำกัดความถี่ (พักอีก \(secs) วินาที) — ใช้ Apple Offline"
            )
            let short = MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "\(providerDisplayName) 429 · Offline",
                ru: "\(providerDisplayName) лимит · Offline",
                th: "\(providerDisplayName) 429 · ออฟไลน์"
            )
            return (false, reason, short)
        }
        if OpenAICompatibleTranslationService.exceedsProviderPayloadLimit(
            text: text,
            baseURL: baseURL,
            model: model
        ) {
            let reason = MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "\(providerDisplayName) payload guard triggered (\(text.count) chars exceeds safe TPM limit) — using Apple Offline",
                ru: "Защита лимита объёма \(providerDisplayName) (\(text.count) симв. превышает лимит запроса) — используется Apple Offline",
                th: "ข้อความยาวเกินขีดจำกัด \(providerDisplayName) (\(text.count) ตัวอักษร) — ใช้ Apple Offline"
            )
            let short = MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "\(providerDisplayName) 413 · Offline",
                ru: "\(providerDisplayName) объём · Offline",
                th: "\(providerDisplayName) 413 · ออฟไลน์"
            )
            return (false, reason, short)
        }
        return (true, nil, nil)
    }

    @discardableResult
    private func applyEscalatingCooldown(
        providerKey: String,
        serverMessage: String,
        retryAfterSeconds: TimeInterval? = nil,
        now: Date = Date()
    ) -> Int {
        let nextStrike = (providerCooldownStrikes[providerKey] ?? 0) + 1
        providerCooldownStrikes[providerKey] = nextStrike
        let ladderIdx = min(nextStrike - 1, Self.cooldownEscalationSeconds.count - 1)
        let baseSeconds = Self.cooldownEscalationSeconds[ladderIdx]
        let parsedRetry = retryAfterSeconds
            ?? TranslationProviderError.parseRetryAfterSeconds(serverMessage: serverMessage)
        let effective = min(
            max(max(baseSeconds, parsedRetry ?? baseSeconds), Self.minRateLimitCooldownSeconds),
            Self.maxRateLimitCooldownSeconds
        )
        let nextUntil = now.addingTimeInterval(effective)
        if let existing = providerCooldownUntil[providerKey], existing > nextUntil {
            return max(1, Int(ceil(existing.timeIntervalSince(now))))
        }
        providerCooldownUntil[providerKey] = nextUntil
        return max(1, Int(ceil(effective)))
    }

    /// Records a provider failure (from streaming or HTTP client), activating escalating cooldowns
    /// on HTTP 429 / timeouts / 5xx and marking auth errors on 401/403.
    @discardableResult
    public func recordProviderFailure(
        providerKey: String,
        providerDisplayName: String,
        statusCode: Int?,
        serverMessage: String,
        retryAfterSeconds: TimeInterval? = nil,
        languageCode: String = "en",
        now: Date = Date()
    ) -> (fallbackReason: String, shortHint: String) {
        let cleanMsg = ErrorLogService.redactSensitiveTokens(serverMessage)
        let lower = cleanMsg.lowercased()
        if statusCode == 429 || lower.contains("rate limit") || lower.contains("resource_exhausted") || lower.contains("too many requests") {
            let secs = applyEscalatingCooldown(
                providerKey: providerKey,
                serverMessage: cleanMsg,
                retryAfterSeconds: retryAfterSeconds,
                now: now
            )
            return (
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) HTTP 429 (cooldown \(secs)s): \(cleanMsg)",
                    ru: "\(providerDisplayName) HTTP 429 (пауза \(secs) с): лимит запросов",
                    th: "\(providerDisplayName) HTTP 429 (พัก \(secs) วินาที): เกินขีดจำกัดคำขอ"
                ),
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) 429 · Offline",
                    ru: "\(providerDisplayName) лимит · Offline",
                    th: "\(providerDisplayName) 429 · ออฟไลน์"
                )
            )
        }
        if statusCode == 413 {
            return (
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) HTTP 413 (request too large): \(cleanMsg)",
                    ru: "\(providerDisplayName) HTTP 413: превышен допустимый размер текста",
                    th: "\(providerDisplayName) HTTP 413: ข้อความยาวเกินขีดจำกัด"
                ),
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) 413 · Offline",
                    ru: "\(providerDisplayName) объём · Offline",
                    th: "\(providerDisplayName) 413 · ออฟไลน์"
                )
            )
        }
        if statusCode == 404 {
            return (
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) HTTP 404: model not found (\(cleanMsg))",
                    ru: "\(providerDisplayName) HTTP 404: выбранная модель не найдена",
                    th: "\(providerDisplayName) HTTP 404: ไม่พบโมเดลที่เลือก"
                ),
                "\(providerDisplayName) HTTP 404"
            )
        }
        if statusCode == 401 || statusCode == 403 || lower.contains("invalid_api_key") || lower.contains("api_key_invalid") {
            providerAuthErrorKeys.insert(providerKey)
            let code = statusCode ?? 401
            return (
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) HTTP \(code): \(cleanMsg)",
                    ru: "\(providerDisplayName) HTTP \(code): ошибка ключа или доступа к API",
                    th: "\(providerDisplayName) HTTP \(code): คีย์ไม่ถูกต้องหรือไม่มีสิทธิ์เข้าถึง API"
                ),
                "\(providerDisplayName) HTTP \(code)"
            )
        }
        if let statusCode, [500, 502, 503, 504].contains(statusCode) {
            let until = now.addingTimeInterval(Self.serverTransientCooldownSeconds)
            providerCooldownUntil[providerKey] = max(providerCooldownUntil[providerKey] ?? .distantPast, until)
            let secs = Int(Self.serverTransientCooldownSeconds)
            return (
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) HTTP \(statusCode) (cooldown \(secs)s): \(cleanMsg)",
                    ru: "\(providerDisplayName) HTTP \(statusCode) (пауза \(secs) с): временная ошибка сервера",
                    th: "\(providerDisplayName) HTTP \(statusCode) (พัก \(secs) วินาที): เซิร์ฟเวอร์ขัดข้องชั่วคราว"
                ),
                "\(providerDisplayName) HTTP \(statusCode)"
            )
        }
        if lower.contains("timed out") || lower.contains("timeout") {
            let until = now.addingTimeInterval(Self.timeoutCooldownSeconds)
            providerCooldownUntil[providerKey] = max(providerCooldownUntil[providerKey] ?? .distantPast, until)
            let secs = Int(Self.timeoutCooldownSeconds)
            return (
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) timeout (cooldown \(secs)s): \(cleanMsg)",
                    ru: "\(providerDisplayName) таймаут ответа (пауза \(secs) с)",
                    th: "\(providerDisplayName) หมดเวลาเชื่อมต่อ (พัก \(secs) วินาที)"
                ),
                MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(providerDisplayName) timeout",
                    ru: "\(providerDisplayName) таймаут",
                    th: "\(providerDisplayName) หมดเวลา"
                )
            )
        }
        if let statusCode {
            return (
                "\(providerDisplayName) HTTP \(statusCode): \(cleanMsg)",
                "\(providerDisplayName) HTTP \(statusCode)"
            )
        }
        return (
            MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "\(providerDisplayName) offline: \(cleanMsg)",
                ru: "\(providerDisplayName) недоступен: резервный режим",
                th: "\(providerDisplayName) ออฟไลน์: ใช้ระบบสำรอง"
            ),
            MacRayLocalizer.tr(
                languageCode: languageCode,
                en: "\(providerDisplayName) offline",
                ru: "\(providerDisplayName) офлайн",
                th: "\(providerDisplayName) ออฟไลน์"
            )
        )
    }

    // MARK: - Multi-Provider Cascade (Groq / Gemini / OpenRouter + Backup / Offline)

    /// Computes ordered AI candidates matching MacRay Mobile's cascade rules:
    /// - `.auto`: follows user priority (`Groq → Gemini → OpenRouter → ...`), skips providers on cooldown,
    ///   deprioritizes `.failed` providers behind healthy ones, and keeps `openrouter/free` as an automatic
    ///   backup behind faster providers (or primary if it is the only configured provider).
    /// - Single-provider mode: starts with the selected provider and appends healthy backups when `autoFallbackOnLimit` is on.
    public func orderedCascadeCandidates(
        for config: CascadeRequestConfig,
        skipProviders: Set<MacRayAIProvider> = [],
        now: Date = Date()
    ) -> (candidates: [CascadeProviderConfig], firstSkipped: (provider: MacRayAIProvider, reason: String)?) {
        pruneExpiredCooldowns(now: now)
        guard config.routingMode != .appleOfflineOnly else {
            return ([], nil)
        }

        let enabledConfigured = config.cascadeEnabledProviders.filter { !skipProviders.contains($0.provider) }
        var candidates: [CascadeProviderConfig] = []
        var firstSkipped: (provider: MacRayAIProvider, reason: String)?

        func isFailedOrAuthError(_ item: CascadeProviderConfig) -> Bool {
            item.verificationState == .failed || providerAuthErrorKeys.contains(Self.providerKey(for: item.provider))
        }

        let resolvedSingle: MacRayAIProvider? = {
            if let explicit = config.preferredSingleProvider {
                return explicit
            }
            switch config.routingMode {
            case .geminiAPI: return .gemini
            case .openAICompatible: return config.orderedProviders.first(where: { $0.provider != .gemini && $0.isConfigured })?.provider
            case .auto, .appleOfflineOnly: return nil
            }
        }()

        if let primaryID = resolvedSingle {
            if let primary = config.orderedProviders.first(where: { $0.provider == primaryID && $0.isConfigured }),
               !skipProviders.contains(primaryID) {
                if isOnCooldown(primaryID, now: now) {
                    firstSkipped = (primaryID, "limit")
                    if !config.autoFallbackOnLimit {
                        // Respect strict single-provider mode (caller sees cooldown failure cleanly)
                        return ([], firstSkipped)
                    }
                } else {
                    candidates.append(primary)
                }
            }

            if config.autoFallbackOnLimit {
                let fastBackups = enabledConfigured.filter {
                    $0.provider != primaryID && !isOnCooldown($0.provider, now: now) && !$0.isOpenRouterFreeModel
                }
                let healthyBackups = fastBackups.filter { !isFailedOrAuthError($0) }
                candidates.append(contentsOf: healthyBackups.isEmpty ? fastBackups : healthyBackups)

                if primaryID != .openRouter,
                   let openRouter = enabledConfigured.first(where: { $0.provider == .openRouter }),
                   !isOnCooldown(.openRouter, now: now),
                   !candidates.contains(where: { $0.provider == .openRouter }) {
                    candidates.append(openRouter)
                }
            }
            return (candidates, firstSkipped)
        }

        // Auto cascade mode: fast configured providers first, openrouter/free appended as backup
        let primaryPool = enabledConfigured.filter { !$0.isOpenRouterFreeModel }
        var healthy: [CascadeProviderConfig] = []
        var failed: [CascadeProviderConfig] = []

        for item in primaryPool {
            if isOnCooldown(item.provider, now: now) {
                if firstSkipped == nil {
                    firstSkipped = (item.provider, "limit")
                }
            } else if isFailedOrAuthError(item) {
                failed.append(item)
            } else {
                healthy.append(item)
            }
        }

        candidates = !healthy.isEmpty ? healthy : failed

        if let openRouter = enabledConfigured.first(where: { $0.provider == .openRouter }),
           !candidates.contains(where: { $0.provider == .openRouter }) {
            if isOnCooldown(.openRouter, now: now) {
                if firstSkipped == nil {
                    firstSkipped = (.openRouter, "limit")
                }
            } else {
                candidates.append(openRouter)
            }
        }

        return (candidates, firstSkipped)
    }

    private func timeoutSeconds(for item: CascadeProviderConfig, isAutoMode: Bool, isLongText: Bool) -> TimeInterval {
        if isAutoMode {
            if isLongText { return 8.5 }
            return item.isOpenRouterFreeModel ? 6.5 : 5.5
        }
        if isLongText { return 14.0 }
        return item.isOpenRouterFreeModel ? 11.0 : 9.0
    }

    private func isDeviceOfflineError(_ error: Error) -> Bool {
        if let urlErr = error as? URLError {
            return urlErr.code == .notConnectedToInternet || urlErr.code == .dataNotAllowed
        }
        let nsErr = error as NSError
        return nsErr.domain == NSURLErrorDomain
            && (nsErr.code == NSURLErrorNotConnectedToInternet || nsErr.code == NSURLErrorDataNotAllowed)
    }

    private func executeSingleProvider(
        _ item: CascadeProviderConfig,
        systemPrompt: String,
        userText: String,
        timeoutSeconds: TimeInterval
    ) async throws -> String {
        if item.provider == .gemini {
            guard let key = item.apiKey, !key.isEmpty else {
                throw TranslationProviderError(providerName: "Gemini", statusCode: 401, serverMessage: "API key is empty")
            }
            let response = try await geminiClient.translateWithPrompt(
                systemPrompt: systemPrompt,
                userText: userText,
                preferredModel: item.model,
                apiKey: key,
                timeoutSeconds: timeoutSeconds
            )
            return response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            let text = try await openAIClient.translateWithPrompt(
                systemPrompt: systemPrompt,
                userText: userText,
                baseURL: item.baseURL,
                model: item.model,
                apiKey: item.apiKey,
                timeoutSeconds: timeoutSeconds
            )
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Runs the full multi-provider cascade (Groq → Gemini → OpenRouter → Backups) with payload-size
    /// protection (HTTP 413), escalating cooldowns (HTTP 429 / timeouts / 5xx), per-request auto budget,
    /// and automatic failover to backup providers before falling back to Apple Offline.
    public func executeCascade(
        systemPrompt: String,
        userText: String,
        config: CascadeRequestConfig,
        languageCode: String = "en",
        skipProviders: Set<MacRayAIProvider> = [],
        now: Date = Date()
    ) async -> CascadeExecutionOutcome {
        let isRU = languageCode.hasPrefix("ru")
        let (candidates, initialSkipped) = orderedCascadeCandidates(
            for: config,
            skipProviders: skipProviders,
            now: now
        )

        var firstSkipped = initialSkipped
        var updatedStates: [MacRayAIProvider: APIKeyVerificationState] = [:]

        guard !candidates.isEmpty else {
            let cooldowns = config.cascadeEnabledProviders.compactMap { item -> (MacRayAIProvider, Int)? in
                let rem = remainingCooldownSeconds(for: item.provider, now: now)
                return rem > 0 ? (item.provider, rem) : nil
            }
            if let earliest = cooldowns.min(by: { $0.1 < $1.1 }) {
                let detail = cooldowns.map { "\($0.0.shortPillName) \($0.1)s" }.joined(separator: ", ")
                let shortHint = MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "AI cooldown (\(earliest.1)s) · Offline",
                    ru: "Пауза ИИ (\(earliest.1) с) · Offline",
                    th: "พัก AI (\(earliest.1) วินาที) · ออฟไลน์"
                )
                let localizedDetail = MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "All AI providers on cooldown (\(detail)) — using Apple Offline",
                    ru: "Все ИИ-провайдеры на паузе (\(detail)) — используется Apple Offline",
                    th: "ผู้ให้บริการ AI ทั้งหมดอยู่ระหว่างพัก (\(detail)) — ใช้ Apple Offline"
                )
                return CascadeExecutionOutcome(
                    translatedText: nil,
                    usedProvider: nil,
                    engineSource: .appleOffline,
                    fallbackShortHint: shortHint,
                    fallbackDetail: localizedDetail,
                    updatedVerificationStates: updatedStates
                )
            }
            return CascadeExecutionOutcome(
                translatedText: nil,
                usedProvider: nil,
                engineSource: .appleOffline,
                fallbackShortHint: nil,
                fallbackDetail: nil,
                updatedVerificationStates: updatedStates
            )
        }

        let isAutoMode = (config.routingMode == .auto && config.preferredSingleProvider == nil)
        let isLongText = userText.count >= 280
        let cascadeStart = Date()
        let autoBudgetSeconds: TimeInterval = isLongText ? 14.0 : 9.5
        var failureReasons: [String] = []
        var firstShortHint: String?

        for (idx, item) in candidates.enumerated() {
            if Task.isCancelled {
                return CascadeExecutionOutcome(updatedVerificationStates: updatedStates)
            }
            if isAutoMode && idx > 0 && Date().timeIntervalSince(cascadeStart) >= autoBudgetSeconds {
                failureReasons.append("Auto cascade budget reached")
                break
            }

            let key = Self.providerKey(for: item.provider)
            if OpenAICompatibleTranslationService.exceedsProviderPayloadLimit(
                text: userText,
                baseURL: item.baseURL,
                model: item.model
            ) {
                let reason = MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(item.provider.shortPillName) payload guard (\(userText.count) chars)",
                    ru: "Защита объёма \(item.provider.shortPillName) (\(userText.count) симв.)",
                    th: "ข้อความเกินขีดจำกัด \(item.provider.shortPillName) (\(userText.count) ตัวอักษร)"
                )
                failureReasons.append(reason)
                firstShortHint = firstShortHint ?? MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "\(item.provider.shortPillName) 413 · Offline",
                    ru: "\(item.provider.shortPillName) объём · Offline",
                    th: "\(item.provider.shortPillName) 413 · ออฟไลน์"
                )
                if firstSkipped == nil {
                    firstSkipped = (item.provider, MacRayLocalizer.tr(languageCode: languageCode, en: "size", ru: "объём", th: "ขนาด"))
                }
                continue
            }

            let timeout = timeoutSeconds(for: item, isAutoMode: isAutoMode, isLongText: isLongText)
            do {
                let out = try await executeSingleProvider(
                    item,
                    systemPrompt: systemPrompt,
                    userText: userText,
                    timeoutSeconds: timeout
                )
                if !out.isEmpty {
                    clearProviderCooldown(key)
                    updatedStates[item.provider] = .verified
                    var shortHint: String?
                    var detail: String?
                    var didFallbackAI = false
                    if let skipped = firstSkipped, skipped.provider != item.provider {
                        didFallbackAI = true
                        shortHint = "\(skipped.provider.shortPillName) → \(item.provider.shortPillName)"
                        detail = MacRayLocalizer.tr(
                            languageCode: languageCode,
                            en: "Auto-fallback: \(skipped.provider.shortPillName) (\(skipped.reason)) → \(item.provider.shortPillName)",
                            ru: "Резервный переход: \(skipped.provider.shortPillName) (\(skipped.reason)) → \(item.provider.shortPillName)",
                            th: "สลับอัตโนมัติ: \(skipped.provider.shortPillName) (\(skipped.reason)) → \(item.provider.shortPillName)"
                        )
                    }
                    return CascadeExecutionOutcome(
                        translatedText: out,
                        usedProvider: item.provider,
                        engineSource: TranslationEngineSource.from(provider: item.provider),
                        fallbackShortHint: shortHint,
                        fallbackDetail: detail,
                        didFallbackBetweenAIProviders: didFallbackAI,
                        updatedVerificationStates: updatedStates
                    )
                }
                failureReasons.append("\(item.provider.shortPillName) returned empty response")
                firstShortHint = firstShortHint ?? "\(item.provider.shortPillName) empty"
                if firstSkipped == nil {
                    firstSkipped = (item.provider, isRU ? "пустой ответ" : "empty")
                }
            } catch is CancellationError {
                return CascadeExecutionOutcome(updatedVerificationStates: updatedStates)
            } catch let providerErr as TranslationProviderError {
                let code = providerErr.statusCode
                if code == 401 || code == 402 || code == 403 || code == 404 {
                    updatedStates[item.provider] = .failed
                }
                let recorded = recordProviderFailure(
                    providerKey: key,
                    providerDisplayName: item.provider.shortPillName,
                    statusCode: code,
                    serverMessage: providerErr.serverMessage,
                    retryAfterSeconds: providerErr.retryAfterSeconds,
                    languageCode: languageCode,
                    now: Date()
                )
                failureReasons.append(recorded.fallbackReason)
                firstShortHint = firstShortHint ?? recorded.shortHint
                if firstSkipped == nil {
                    let reasonTag: String = {
                        if code == 429 { return MacRayLocalizer.tr(languageCode: languageCode, en: "limit", ru: "лимит", th: "จำกัดความถี่") }
                        if code == 413 { return MacRayLocalizer.tr(languageCode: languageCode, en: "size", ru: "объём", th: "ขนาด") }
                        if code == 401 || code == 403 { return MacRayLocalizer.tr(languageCode: languageCode, en: "auth", ru: "ключ", th: "คีย์") }
                        if code == 404 { return MacRayLocalizer.tr(languageCode: languageCode, en: "model", ru: "модель", th: "โมเดล") }
                        return MacRayLocalizer.tr(languageCode: languageCode, en: "error", ru: "сбой", th: "ขัดข้อง")
                    }()
                    firstSkipped = (item.provider, reasonTag)
                }
            } catch {
                if isDeviceOfflineError(error) {
                    return CascadeExecutionOutcome(
                        translatedText: nil,
                        usedProvider: nil,
                        engineSource: .appleOffline,
                        fallbackShortHint: MacRayLocalizer.tr(languageCode: languageCode, en: "Offline network", ru: "Нет сети · Offline", th: "ออฟไลน์"),
                        fallbackDetail: MacRayLocalizer.tr(languageCode: languageCode, en: "Network offline — using Apple Offline", ru: "Нет подключения к сети — используется Apple Offline", th: "ไม่มีอินเทอร์เน็ต — ใช้ Apple Offline"),
                        updatedVerificationStates: updatedStates,
                        isOfflineNetwork: true
                    )
                }
                let recorded = recordProviderFailure(
                    providerKey: key,
                    providerDisplayName: item.provider.shortPillName,
                    statusCode: nil,
                    serverMessage: error.localizedDescription,
                    languageCode: languageCode,
                    now: Date()
                )
                failureReasons.append(recorded.fallbackReason)
                firstShortHint = firstShortHint ?? recorded.shortHint
                if firstSkipped == nil {
                    firstSkipped = (item.provider, MacRayLocalizer.tr(languageCode: languageCode, en: "error", ru: "сбой", th: "ขัดข้อง"))
                }
            }
        }

        return CascadeExecutionOutcome(
            translatedText: nil,
            usedProvider: nil,
            engineSource: .appleOffline,
            fallbackShortHint: firstShortHint,
            fallbackDetail: failureReasons.isEmpty ? nil : failureReasons.joined(separator: "; "),
            updatedVerificationStates: updatedStates
        )
    }

    /// Live key & endpoint verification for any provider (`Groq`, `Gemini`, `OpenRouter`, `Mistral`, `OpenAI`, `DeepSeek`, `Ollama`).
    public func verifyProvider(
        _ config: CascadeProviderConfig,
        languageCode: String
    ) async -> ProviderKeyVerificationResult {
        let key = Self.providerKey(for: config.provider)

        if config.provider.requiresAPIKey, (config.apiKey?.isEmpty ?? true) {
            return ProviderKeyVerificationResult(
                isValid: false,
                verificationState: .untested,
                message: MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "Enter an API key for \(config.provider.displayName)",
                    ru: "Введите API-ключ для \(config.provider.displayName)",
                    th: "กรุณากรอก API Key สำหรับ \(config.provider.displayName)"
                )
            )
        }

        let pingSystem = "Respond with strictly one word: OK"
        do {
            if config.provider == .gemini {
                let res = try await geminiClient.translateWithPrompt(
                    systemPrompt: pingSystem,
                    userText: "ping",
                    preferredModel: config.model,
                    apiKey: config.apiKey ?? "",
                    timeoutSeconds: 12
                )
                clearProviderCooldown(key)
                let msg = MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "✓ Key works (\(res.modelUsed))",
                    ru: "✓ Ключ работает (\(res.modelUsed))",
                    th: "✓ คีย์พร้อมใช้งาน (\(res.modelUsed))"
                )
                return ProviderKeyVerificationResult(
                    isValid: true,
                    verificationState: .verified,
                    message: msg,
                    modelUsed: res.modelUsed
                )
            } else {
                _ = try await openAIClient.translateWithPrompt(
                    systemPrompt: pingSystem,
                    userText: "ping",
                    baseURL: config.baseURL,
                    model: config.model,
                    apiKey: config.apiKey,
                    timeoutSeconds: 12
                )
                clearProviderCooldown(key)
                let msg = MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "✓ Key works (\(config.model))",
                    ru: "✓ Ключ работает (\(config.model))",
                    th: "✓ คีย์พร้อมใช้งาน (\(config.model))"
                )
                return ProviderKeyVerificationResult(
                    isValid: true,
                    verificationState: .verified,
                    message: msg,
                    modelUsed: config.model
                )
            }
        } catch let providerErr as TranslationProviderError {
            let code = providerErr.statusCode
            _ = recordProviderFailure(
                providerKey: key,
                providerDisplayName: config.provider.shortPillName,
                statusCode: code,
                serverMessage: providerErr.serverMessage,
                retryAfterSeconds: providerErr.retryAfterSeconds,
                languageCode: languageCode
            )
            if code == 429 {
                let rem = remainingCooldownSeconds(for: config.provider)
                let msg = MacRayLocalizer.tr(
                    languageCode: languageCode,
                    en: "Rate limited — cooldown \(rem)s (try again shortly)",
                    ru: "Лимит запросов — пауза \(rem) с (ключ принят, попробуйте позже)",
                    th: "เกินขีดจำกัดคำขอ — พัก \(rem) วินาที (ลองใหม่ในอีกสักครู่)"
                )
                return ProviderKeyVerificationResult(
                    isValid: false,
                    verificationState: config.verificationState,
                    message: msg,
                    cooldownSeconds: rem
                )
            }
            if let code, [500, 502, 503, 504].contains(code) {
                let rem = remainingCooldownSeconds(for: config.provider)
                return ProviderKeyVerificationResult(
                    isValid: false,
                    verificationState: config.verificationState,
                    message: providerErr.localizedDiagnosticHint(languageCode: languageCode),
                    cooldownSeconds: rem
                )
            }
            return ProviderKeyVerificationResult(
                isValid: false,
                verificationState: .failed,
                message: providerErr.localizedDiagnosticHint(languageCode: languageCode)
            )
        } catch {
            if isDeviceOfflineError(error) {
                return ProviderKeyVerificationResult(
                    isValid: false,
                    verificationState: config.verificationState,
                    message: MacRayLocalizer.tr(
                        languageCode: languageCode,
                        en: "No internet connection",
                        ru: "Нет подключения к интернету",
                        th: "ไม่มีการเชื่อมต่ออินเทอร์เน็ต"
                    )
                )
            }
            let lower = error.localizedDescription.lowercased()
            if lower.contains("timed out") || lower.contains("timeout") {
                _ = recordProviderFailure(
                    providerKey: key,
                    providerDisplayName: config.provider.shortPillName,
                    statusCode: nil,
                    serverMessage: error.localizedDescription,
                    languageCode: languageCode
                )
                let rem = remainingCooldownSeconds(for: config.provider)
                return ProviderKeyVerificationResult(
                    isValid: false,
                    verificationState: config.verificationState,
                    message: MacRayLocalizer.tr(
                        languageCode: languageCode,
                        en: "Request timed out — cooldown \(rem)s",
                        ru: "Таймаут ответа — пауза \(rem) с",
                        th: "หมดเวลาเชื่อมต่อ — พัก \(rem) วินาที"
                    ),
                    cooldownSeconds: rem
                )
            }
            return ProviderKeyVerificationResult(
                isValid: false,
                verificationState: .failed,
                message: "✗ \(ErrorLogService.redactSensitiveTokens(error.localizedDescription))"
            )
        }
    }

    /// Returns `true` at most once per `cooldownSeconds` for a given `dedupKey` so repeated
    /// identical fallback events do not spam `macray.log`.
    public func shouldEmitFallbackLog(
        dedupKey: String,
        cooldownSeconds: TimeInterval = 60,
        now: Date = Date()
    ) -> Bool {
        if let previous = lastLoggedFallbackAt[dedupKey],
           now.timeIntervalSince(previous) < cooldownSeconds {
            return false
        }
        lastLoggedFallbackAt[dedupKey] = now
        return true
    }

    private struct ScriptBreakdown {
        var totalLetters: Int = 0
        var thai: Int = 0
        var cyrillic: Int = 0
        var latin: Int = 0
        var cjk: Int = 0
        var arabic: Int = 0

        static func analyze(_ text: String) -> ScriptBreakdown {
            var b = ScriptBreakdown()
            for scalar in text.unicodeScalars {
                let v = scalar.value
                if (0x0E00...0x0E7F).contains(v) {
                    b.thai += 1
                    b.totalLetters += 1
                } else if TextTransformEngine.isCyrillicScalar(scalar) {
                    b.cyrillic += 1
                    b.totalLetters += 1
                } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) || (0x00C0...0x024F).contains(v) {
                    b.latin += 1
                    b.totalLetters += 1
                } else if (0x4E00...0x9FFF).contains(v) || (0x3040...0x30FF).contains(v) || (0xAC00...0xD7AF).contains(v) {
                    b.cjk += 1
                    b.totalLetters += 1
                } else if (0x0600...0x06FF).contains(v) {
                    b.arabic += 1
                    b.totalLetters += 1
                }
            }
            return b
        }
    }

    /// Detects the dominant language of input text using script-ratio proportions combined with
    /// Apple's local zero-MB `NLLanguageRecognizer`, so mixed-script text is classified by its true majority script.
    public static func detectLanguageCode(for text: String, fallback: String = "ru") -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }

        let stats = ScriptBreakdown.analyze(trimmed)
        if stats.totalLetters > 0 {
            let total = Double(stats.totalLetters)
            let thaiRatio = Double(stats.thai) / total
            let cyrillicRatio = Double(stats.cyrillic) / total
            let latinRatio = Double(stats.latin) / total

            if thaiRatio >= 0.45 || (stats.thai >= 2 && stats.thai > stats.cyrillic && stats.thai > stats.latin) {
                return "th"
            }
            if cyrillicRatio >= 0.45 || (stats.cyrillic >= 2 && stats.cyrillic > stats.latin && stats.cyrillic > stats.thai) {
                return "ru"
            }
            if latinRatio >= 0.50 {
                let recognizer = NLLanguageRecognizer()
                recognizer.processString(trimmed)
                if let dominant = recognizer.dominantLanguage {
                    let code = dominant.rawValue
                    let hypotheses = recognizer.languageHypotheses(withMaximum: 1)
                    let confidence = hypotheses[dominant] ?? 0
                    let isReliableShortOrAmbiguous = trimmed.count >= 24 || confidence >= 0.85
                    if isReliableShortOrAmbiguous && code != "ru" && code != "uk" && code != "th" && !code.hasPrefix("zh") {
                        return code
                    }
                }
                return "en"
            }
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage {
            let code = dominant.rawValue
            if code.hasPrefix("zh") { return "zh-Hans" }
            return code
        }
        return fallback
    }

    /// Resolves the effective source language for `Auto` mode while guarding against mixed-language inputs
    /// (e.g. English logs + Russian summary pasted with target = `ru`): if the text contains substantial
    /// non-target content, returns the dominant foreign language instead of short-circuiting as untranslated passthrough.
    public static func detectEffectiveSourceLanguage(for text: String, targetCode: String) -> String {
        let fallback = targetCode == "ru" ? "en" : "ru"
        let detected = detectLanguageCode(for: text, fallback: fallback)
        guard detected == targetCode else {
            return detected
        }

        let stats = ScriptBreakdown.analyze(text)
        guard stats.totalLetters >= 12 else {
            return detected
        }
        let total = Double(stats.totalLetters)
        let latinRatio = Double(stats.latin) / total
        let cyrillicRatio = Double(stats.cyrillic) / total
        let thaiRatio = Double(stats.thai) / total

        switch targetCode {
        case "ru", "uk":
            if stats.latin >= 12 && latinRatio >= 0.20 { return "en" }
            if stats.thai >= 6 && thaiRatio >= 0.20 { return "th" }
        case "th":
            if stats.latin >= 10 && latinRatio >= 0.20 { return "en" }
            if stats.cyrillic >= 8 && cyrillicRatio >= 0.20 { return "ru" }
        case "en":
            if stats.cyrillic >= 8 && cyrillicRatio >= 0.18 { return "ru" }
            if stats.thai >= 6 && thaiRatio >= 0.18 { return "th" }
        default:
            break
        }

        return detected
    }

    public func languagePairStatus(sourceCode: String, targetCode: String) async -> OfflineTranslationPackStatus {
        let resolvedSource = sourceCode == "auto" ? "ru" : sourceCode
        if resolvedSource == targetCode { return .installed }
        return await nativeBackend.languagePairStatus(sourceCode: resolvedSource, targetCode: targetCode)
    }

    /// Live probe for the "Test Key" button in Settings (Gemini).
    public func testGeminiKey(_ rawKey: String) async -> Result<GeminiTranslationResponse, TranslationProviderError> {
        let cleanKey = KeychainStore.sanitizeKey(rawKey)
        do {
            let response = try await geminiClient.translateDetailed(
                text: "Hello",
                sourceLanguage: "en",
                targetLanguage: "ru",
                apiKey: cleanKey
            )
            return .success(response)
        } catch let providerErr as TranslationProviderError {
            return .failure(providerErr)
        } catch {
            return .failure(TranslationProviderError(providerName: "Gemini", serverMessage: error.localizedDescription))
        }
    }

    /// Live probe for the "Test Key" button in Settings (OpenAI-compatible providers).
    public func testOpenAIProvider(
        preset: OpenAICompatiblePreset,
        baseURL: String,
        model: String,
        apiKey: String?
    ) async -> Result<String, TranslationProviderError> {
        do {
            let output = try await openAIClient.translate(
                text: "Hello",
                sourceLanguage: "en",
                targetLanguage: "ru",
                baseURL: baseURL,
                model: model,
                apiKey: apiKey.map(KeychainStore.sanitizeKey)
            )
            return .success(output)
        } catch let providerErr as TranslationProviderError {
            return .failure(providerErr)
        } catch {
            return .failure(TranslationProviderError(providerName: preset.displayName, serverMessage: error.localizedDescription, modelName: model))
        }
    }

    /// Attempts configured AI providers according to `config.routingMode`, respecting payload size guards
    /// (HTTP 413 protection), rate-limit cooldowns (HTTP 429), and already-attempted `skipProviders`.
    /// Returns `nil` when Apple Offline should be used (either by choice or after fallback).
    public func tryAIProviders(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        config: TranslationRequestConfig,
        skipProviders: Set<String> = [],
        now: Date = Date()
    ) async -> (result: TranslationRouteResult?, fallbackReason: String?, fallbackShortHint: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, nil, nil) }

        switch config.routingMode {
        case .appleOfflineOnly:
            return (nil, nil, nil)

        case .geminiAPI:
            guard !skipProviders.contains(Self.geminiProviderKey) else {
                return (nil, nil, nil)
            }
            guard config.hasGeminiKey, let key = config.geminiAPIKey else {
                return (nil, "Gemini API key not configured", "Gemini no key")
            }
            return await attemptGemini(
                trimmed,
                sourceCode: sourceCode,
                targetCode: targetCode,
                apiKey: key,
                now: now
            )

        case .openAICompatible:
            let providerKey = Self.providerKey(for: config.openAIPreset)
            guard !skipProviders.contains(providerKey) else {
                return (nil, nil, nil)
            }
            guard config.canAttemptOpenAIProvider else {
                return (nil, "\(config.openAIPreset.displayName) provider not configured", "\(config.openAIPreset.displayName) no key")
            }
            return await attemptOpenAI(
                trimmed,
                sourceCode: sourceCode,
                targetCode: targetCode,
                config: config,
                now: now
            )

        case .auto:
            var reasons: [String] = []
            var firstShortHint: String?

            if !skipProviders.contains(Self.geminiProviderKey),
               config.hasGeminiKey,
               let key = config.geminiAPIKey {
                let (result, reason, hint) = await attemptGemini(
                    trimmed,
                    sourceCode: sourceCode,
                    targetCode: targetCode,
                    apiKey: key,
                    now: now
                )
                if let result {
                    return (result, nil, nil)
                }
                if let reason { reasons.append(reason) }
                firstShortHint = firstShortHint ?? hint
            }

            let openAIKey = Self.providerKey(for: config.openAIPreset)
            if !skipProviders.contains(openAIKey),
               config.hasOpenAIKey && config.canAttemptOpenAIProvider {
                let (result, reason, hint) = await attemptOpenAI(
                    trimmed,
                    sourceCode: sourceCode,
                    targetCode: targetCode,
                    config: config,
                    now: now
                )
                if let result {
                    return (result, nil, nil)
                }
                if let reason { reasons.append(reason) }
                firstShortHint = firstShortHint ?? hint
            }

            return (nil, reasons.isEmpty ? nil : reasons.joined(separator: "; "), firstShortHint)
        }
    }

    private func attemptGemini(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        apiKey: String,
        now: Date
    ) async -> (result: TranslationRouteResult?, fallbackReason: String?, fallbackShortHint: String?) {
        let eligibility = checkProviderEligibility(
            providerKey: Self.geminiProviderKey,
            providerDisplayName: "Gemini",
            text: text,
            baseURL: "",
            model: "",
            now: now
        )
        guard eligibility.allowed else {
            return (nil, eligibility.fallbackReason, eligibility.shortHint)
        }
        do {
            let out = try await geminiClient.translate(
                text: text,
                sourceLanguage: sourceCode,
                targetLanguage: targetCode,
                apiKey: apiKey
            )
            if !out.isEmpty {
                clearProviderCooldown(Self.geminiProviderKey)
                return (
                    TranslationRouteResult(
                        translatedText: out,
                        sourceLanguageCode: sourceCode,
                        targetLanguageCode: targetCode,
                        source: .geminiAI
                    ),
                    nil,
                    nil
                )
            }
            return (nil, "Gemini returned empty response", "Gemini empty")
        } catch let providerErr as TranslationProviderError {
            let recorded = recordProviderFailure(
                providerKey: Self.geminiProviderKey,
                providerDisplayName: providerErr.providerName,
                statusCode: providerErr.statusCode,
                serverMessage: providerErr.serverMessage,
                retryAfterSeconds: providerErr.retryAfterSeconds,
                now: now
            )
            return (nil, recorded.fallbackReason, recorded.shortHint)
        } catch {
            let recorded = recordProviderFailure(
                providerKey: Self.geminiProviderKey,
                providerDisplayName: "Gemini",
                statusCode: nil,
                serverMessage: error.localizedDescription,
                now: now
            )
            return (nil, recorded.fallbackReason, recorded.shortHint)
        }
    }

    private func attemptOpenAI(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        config: TranslationRequestConfig,
        now: Date
    ) async -> (result: TranslationRouteResult?, fallbackReason: String?, fallbackShortHint: String?) {
        let providerKey = Self.providerKey(for: config.openAIPreset)
        let providerName = config.openAIPreset.displayName
        let eligibility = checkProviderEligibility(
            providerKey: providerKey,
            providerDisplayName: providerName,
            text: text,
            baseURL: config.openAIBaseURL,
            model: config.openAIModel,
            now: now
        )
        guard eligibility.allowed else {
            return (nil, eligibility.fallbackReason, eligibility.shortHint)
        }
        do {
            let out = try await openAIClient.translate(
                text: text,
                sourceLanguage: sourceCode,
                targetLanguage: targetCode,
                baseURL: config.openAIBaseURL,
                model: config.openAIModel,
                apiKey: config.openAIAPIKey
            )
            if !out.isEmpty {
                clearProviderCooldown(providerKey)
                return (
                    TranslationRouteResult(
                        translatedText: out,
                        sourceLanguageCode: sourceCode,
                        targetLanguageCode: targetCode,
                        source: .openAICompatible(config.openAIPreset)
                    ),
                    nil,
                    nil
                )
            }
            return (nil, "\(providerName) returned empty response", "\(providerName) empty")
        } catch let providerErr as TranslationProviderError {
            let recorded = recordProviderFailure(
                providerKey: providerKey,
                providerDisplayName: providerErr.providerName,
                statusCode: providerErr.statusCode,
                serverMessage: providerErr.serverMessage,
                retryAfterSeconds: providerErr.retryAfterSeconds,
                now: now
            )
            return (nil, recorded.fallbackReason, recorded.shortHint)
        } catch {
            let recorded = recordProviderFailure(
                providerKey: providerKey,
                providerDisplayName: providerName,
                statusCode: nil,
                serverMessage: error.localizedDescription,
                now: now
            )
            return (nil, recorded.fallbackReason, recorded.shortHint)
        }
    }

    /// End-to-end translation routing (AI providers first if enabled/configured, then Apple Offline fallback).
    /// When `sourceCode == "auto"` and the input text is already in `targetCode`, automatically redirects to the opposite
    /// bidirectional target language instead of returning a pointless same-language echo.
    public func translate(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        config: TranslationRequestConfig = TranslationRequestConfig()
    ) async -> TranslationRouteResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSource = sourceCode == "auto"
            ? Self.detectEffectiveSourceLanguage(for: trimmed, targetCode: targetCode)
            : sourceCode

        guard !trimmed.isEmpty else {
            return TranslationRouteResult(
                translatedText: "",
                sourceLanguageCode: resolvedSource,
                targetLanguageCode: targetCode,
                source: .appleOffline
            )
        }

        var effectiveTarget = targetCode
        if sourceCode == "auto",
           resolvedSource == effectiveTarget,
           let switched = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
               text: trimmed,
               detectedSource: resolvedSource,
               currentTarget: effectiveTarget
           ) {
            effectiveTarget = switched
        }

        if resolvedSource == effectiveTarget {
            let polished = TextTransformEngine().polishPunctuationAndSpacing(trimmed)
            return TranslationRouteResult(
                translatedText: polished,
                sourceLanguageCode: resolvedSource,
                targetLanguageCode: effectiveTarget,
                source: .appleOffline
            )
        }

        let (aiResult, fallbackReason, fallbackShortHint) = await tryAIProviders(
            trimmed,
            sourceCode: resolvedSource,
            targetCode: effectiveTarget,
            config: config
        )
        if let aiResult {
            return aiResult
        }

        let packStatus = await nativeBackend.languagePairStatus(sourceCode: resolvedSource, targetCode: effectiveTarget)
        if packStatus == .installed {
            do {
                let translated = try await nativeBackend.translateInstalled(
                    text: trimmed,
                    sourceCode: resolvedSource,
                    targetCode: effectiveTarget
                )
                return TranslationRouteResult(
                    translatedText: translated,
                    sourceLanguageCode: resolvedSource,
                    targetLanguageCode: effectiveTarget,
                    source: .appleOffline,
                    fellBackToAppleOffline: fallbackReason != nil,
                    fallbackReason: fallbackReason,
                    fallbackShortHint: fallbackShortHint
                )
            } catch {
                return TranslationRouteResult(
                    translatedText: "",
                    sourceLanguageCode: resolvedSource,
                    targetLanguageCode: effectiveTarget,
                    source: .appleOffline,
                    fellBackToAppleOffline: fallbackReason != nil,
                    fallbackReason: fallbackReason,
                    fallbackShortHint: fallbackShortHint,
                    statusMessage: error.localizedDescription
                )
            }
        }

        let guidance = packStatus == .supportedNeedsSystemDownload
            ? "NEEDS_SYSTEM_PACK_DOWNLOAD"
            : "UNSUPPORTED_LANGUAGE_PAIR"

        return TranslationRouteResult(
            translatedText: "",
            sourceLanguageCode: resolvedSource,
            targetLanguageCode: effectiveTarget,
            source: .appleOffline,
            fellBackToAppleOffline: fallbackReason != nil,
            fallbackReason: fallbackReason,
            fallbackShortHint: fallbackShortHint,
            statusMessage: guidance
        )
    }
}
