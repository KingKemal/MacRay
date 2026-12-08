import Foundation
import NaturalLanguage
import Translation

public enum TranslationEngineSource: Equatable, Sendable {
    case appleOffline
    case geminiAI
    case openAICompatible(OpenAICompatiblePreset)

    public var badgeTitle: String {
        switch self {
        case .appleOffline:
            return "Apple Offline"
        case .geminiAI:
            return "✦ Gemini AI"
        case .openAICompatible(let preset):
            return preset.sourceBadgeTitle
        }
    }

    public var isAIProvider: Bool {
        self != .appleOffline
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
        let response = try await session.translate(text)
        return response.targetText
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

    /// Per-provider rate-limit cooldown deadlines (e.g. after HTTP 429) so repeated requests route
    /// calmly to Apple Offline instead of hammering the rate-limited API.
    private var providerCooldownUntil: [String: Date] = [:]
    /// Deduplication timestamps for fallback warning logs so identical errors never spam `macray.log`.
    private var lastLoggedFallbackAt: [String: Date] = [:]

    public static let defaultRateLimitCooldownSeconds: TimeInterval = 45
    public static let minRateLimitCooldownSeconds: TimeInterval = 15
    public static let maxRateLimitCooldownSeconds: TimeInterval = 180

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

    public static let geminiProviderKey: String = "gemini"

    public func isProviderInCooldown(_ providerKey: String, now: Date = Date()) -> Bool {
        guard let until = providerCooldownUntil[providerKey] else { return false }
        if now >= until {
            providerCooldownUntil.removeValue(forKey: providerKey)
            return false
        }
        return true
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
    }

    /// Pre-flight check before calling an AI provider (both streaming and non-streaming):
    /// blocks doomed HTTP 413 oversized payloads and active HTTP 429 cooldown windows.
    public func checkProviderEligibility(
        providerKey: String,
        providerDisplayName: String,
        text: String,
        baseURL: String,
        model: String,
        now: Date = Date()
    ) -> (allowed: Bool, fallbackReason: String?, shortHint: String?) {
        let remaining = cooldownRemainingSeconds(for: providerKey, now: now)
        if remaining > 0 {
            let secs = Int(ceil(remaining))
            return (
                false,
                "\(providerDisplayName) rate-limit cooldown active (\(secs)s remaining) — using Apple Offline",
                "\(providerDisplayName) 429 · Offline"
            )
        }
        if OpenAICompatibleTranslationService.exceedsProviderPayloadLimit(
            text: text,
            baseURL: baseURL,
            model: model
        ) {
            return (
                false,
                "\(providerDisplayName) payload guard triggered (\(text.count) chars exceeds safe TPM limit) — using Apple Offline",
                "\(providerDisplayName) 413 · Offline"
            )
        }
        return (true, nil, nil)
    }

    /// Records a provider failure (from streaming or HTTP client), activating a cooldown on HTTP 429
    /// and returning clean, user-friendly fallback reason and short badge hint.
    @discardableResult
    public func recordProviderFailure(
        providerKey: String,
        providerDisplayName: String,
        statusCode: Int?,
        serverMessage: String,
        retryAfterSeconds: TimeInterval? = nil,
        now: Date = Date()
    ) -> (fallbackReason: String, shortHint: String) {
        let cleanMsg = ErrorLogService.redactSensitiveTokens(serverMessage)
        if statusCode == 429 {
            let parsedRetry = retryAfterSeconds
                ?? TranslationProviderError.parseRetryAfterSeconds(serverMessage: cleanMsg)
            let cooldown = min(
                max(parsedRetry ?? Self.defaultRateLimitCooldownSeconds, Self.minRateLimitCooldownSeconds),
                Self.maxRateLimitCooldownSeconds
            )
            providerCooldownUntil[providerKey] = now.addingTimeInterval(cooldown)
            let secs = Int(ceil(cooldown))
            return (
                "\(providerDisplayName) HTTP 429 (cooldown \(secs)s): \(cleanMsg)",
                "\(providerDisplayName) 429 · Offline"
            )
        }
        if statusCode == 413 {
            return (
                "\(providerDisplayName) HTTP 413 (request too large): \(cleanMsg)",
                "\(providerDisplayName) 413 · Offline"
            )
        }
        if let statusCode {
            return (
                "\(providerDisplayName) HTTP \(statusCode): \(cleanMsg)",
                "\(providerDisplayName) HTTP \(statusCode)"
            )
        }
        return (
            "\(providerDisplayName) offline: \(cleanMsg)",
            "\(providerDisplayName) offline"
        )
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

    /// Detects the dominant language of input text using Apple's local zero-MB `NLLanguageRecognizer`.
    public static func detectLanguageCode(for text: String, fallback: String = "ru") -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }

        if trimmed.unicodeScalars.contains(where: { (0x0E00...0x0E7F).contains($0.value) }) {
            return "th"
        }
        if trimmed.unicodeScalars.contains(where: TextTransformEngine.isCyrillicScalar) {
            return "ru"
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
    public func translate(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        config: TranslationRequestConfig = TranslationRequestConfig()
    ) async -> TranslationRouteResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSource = sourceCode == "auto"
            ? Self.detectLanguageCode(for: trimmed, fallback: targetCode == "ru" ? "en" : "ru")
            : sourceCode

        guard !trimmed.isEmpty else {
            return TranslationRouteResult(
                translatedText: "",
                sourceLanguageCode: resolvedSource,
                targetLanguageCode: targetCode,
                source: .appleOffline
            )
        }

        if resolvedSource == targetCode {
            return TranslationRouteResult(
                translatedText: trimmed,
                sourceLanguageCode: resolvedSource,
                targetLanguageCode: targetCode,
                source: .appleOffline
            )
        }

        let (aiResult, fallbackReason, fallbackShortHint) = await tryAIProviders(
            trimmed,
            sourceCode: resolvedSource,
            targetCode: targetCode,
            config: config
        )
        if let aiResult {
            return aiResult
        }

        let packStatus = await nativeBackend.languagePairStatus(sourceCode: resolvedSource, targetCode: targetCode)
        if packStatus == .installed {
            do {
                let translated = try await nativeBackend.translateInstalled(
                    text: trimmed,
                    sourceCode: resolvedSource,
                    targetCode: targetCode
                )
                return TranslationRouteResult(
                    translatedText: translated,
                    sourceLanguageCode: resolvedSource,
                    targetLanguageCode: targetCode,
                    source: .appleOffline,
                    fellBackToAppleOffline: fallbackReason != nil,
                    fallbackReason: fallbackReason,
                    fallbackShortHint: fallbackShortHint
                )
            } catch {
                return TranslationRouteResult(
                    translatedText: "",
                    sourceLanguageCode: resolvedSource,
                    targetLanguageCode: targetCode,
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
            targetLanguageCode: targetCode,
            source: .appleOffline,
            fellBackToAppleOffline: fallbackReason != nil,
            fallbackReason: fallbackReason,
            fallbackShortHint: fallbackShortHint,
            statusMessage: guidance
        )
    }
}
