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
        self.geminiAPIKey = geminiAPIKey
        self.openAIPreset = openAIPreset
        self.openAIBaseURL = openAIBaseURL
        self.openAIModel = openAIModel
        self.openAIAPIKey = openAIAPIKey
    }

    public var hasGeminiKey: Bool {
        !(geminiAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    public var hasOpenAIKey: Bool {
        !(openAIAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    public var canAttemptOpenAIProvider: Bool {
        let baseOK = !openAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let modelOK = !openAIModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard baseOK && modelOK else { return false }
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
    public let statusMessage: String?

    public init(
        translatedText: String,
        sourceLanguageCode: String,
        targetLanguageCode: String,
        source: TranslationEngineSource,
        fellBackToAppleOffline: Bool = false,
        fallbackReason: String? = nil,
        statusMessage: String? = nil
    ) {
        self.translatedText = translatedText
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguageCode = targetLanguageCode
        self.source = source
        self.fellBackToAppleOffline = fellBackToAppleOffline
        self.fallbackReason = fallbackReason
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
/// - Google Gemini API (`gemini-2.5-flash`)
/// - OpenAI-compatible AI providers (Groq, OpenRouter, Local Ollama, Custom)
/// with automatic silent fallback to Apple Offline whenever an AI provider is unavailable.
public actor TranslationRouterService {
    private let nativeBackend: any NativeTranslationBackend
    private let geminiClient: any GeminiHTTPClient
    private let openAIClient: any OpenAICompatibleHTTPClient

    public init(
        nativeBackend: any NativeTranslationBackend = SystemNativeTranslationBackend(),
        geminiClient: any GeminiHTTPClient = GeminiTranslationService(),
        openAIClient: any OpenAICompatibleHTTPClient = OpenAICompatibleTranslationService()
    ) {
        self.nativeBackend = nativeBackend
        self.geminiClient = geminiClient
        self.openAIClient = openAIClient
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

    /// Attempts configured AI providers according to `config.routingMode`.
    /// Returns `nil` when Apple Offline should be used (either by choice or after fallback).
    public func tryAIProviders(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        config: TranslationRequestConfig
    ) async -> (result: TranslationRouteResult?, fallbackReason: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, nil) }

        switch config.routingMode {
        case .appleOfflineOnly:
            return (nil, nil)

        case .geminiAPI:
            guard config.hasGeminiKey, let key = config.geminiAPIKey else {
                return (nil, "Gemini API key not configured")
            }
            do {
                let out = try await geminiClient.translate(
                    text: trimmed,
                    sourceLanguage: sourceCode,
                    targetLanguage: targetCode,
                    apiKey: key
                )
                if !out.isEmpty {
                    return (
                        TranslationRouteResult(
                            translatedText: out,
                            sourceLanguageCode: sourceCode,
                            targetLanguageCode: targetCode,
                            source: .geminiAI
                        ),
                        nil
                    )
                }
                return (nil, "Gemini returned empty response")
            } catch {
                return (nil, "Gemini error: \(error.localizedDescription)")
            }

        case .openAICompatible:
            guard config.canAttemptOpenAIProvider else {
                return (nil, "\(config.openAIPreset.displayName) provider not configured")
            }
            do {
                let out = try await openAIClient.translate(
                    text: trimmed,
                    sourceLanguage: sourceCode,
                    targetLanguage: targetCode,
                    baseURL: config.openAIBaseURL,
                    model: config.openAIModel,
                    apiKey: config.openAIAPIKey
                )
                if !out.isEmpty {
                    return (
                        TranslationRouteResult(
                            translatedText: out,
                            sourceLanguageCode: sourceCode,
                            targetLanguageCode: targetCode,
                            source: .openAICompatible(config.openAIPreset)
                        ),
                        nil
                    )
                }
                return (nil, "\(config.openAIPreset.displayName) returned empty response")
            } catch {
                return (nil, "\(config.openAIPreset.displayName) error: \(error.localizedDescription)")
            }

        case .auto:
            var reasons: [String] = []
            if config.hasGeminiKey, let key = config.geminiAPIKey {
                do {
                    let out = try await geminiClient.translate(
                        text: trimmed,
                        sourceLanguage: sourceCode,
                        targetLanguage: targetCode,
                        apiKey: key
                    )
                    if !out.isEmpty {
                        return (
                            TranslationRouteResult(
                                translatedText: out,
                                sourceLanguageCode: sourceCode,
                                targetLanguageCode: targetCode,
                                source: .geminiAI
                            ),
                            nil
                        )
                    }
                    reasons.append("Gemini returned empty response")
                } catch {
                    reasons.append("Gemini unavailable: \(error.localizedDescription)")
                }
            }

            // In Auto mode, try OpenAI-compatible provider if user saved an API key in Keychain.
            if config.hasOpenAIKey && config.canAttemptOpenAIProvider {
                do {
                    let out = try await openAIClient.translate(
                        text: trimmed,
                        sourceLanguage: sourceCode,
                        targetLanguage: targetCode,
                        baseURL: config.openAIBaseURL,
                        model: config.openAIModel,
                        apiKey: config.openAIAPIKey
                    )
                    if !out.isEmpty {
                        return (
                            TranslationRouteResult(
                                translatedText: out,
                                sourceLanguageCode: sourceCode,
                                targetLanguageCode: targetCode,
                                source: .openAICompatible(config.openAIPreset)
                            ),
                            nil
                        )
                    }
                    reasons.append("\(config.openAIPreset.displayName) returned empty response")
                } catch {
                    reasons.append("\(config.openAIPreset.displayName) unavailable: \(error.localizedDescription)")
                }
            }

            return (nil, reasons.isEmpty ? nil : reasons.joined(separator: "; "))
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

        let (aiResult, fallbackReason) = await tryAIProviders(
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
                    fallbackReason: fallbackReason
                )
            } catch {
                return TranslationRouteResult(
                    translatedText: "",
                    sourceLanguageCode: resolvedSource,
                    targetLanguageCode: targetCode,
                    source: .appleOffline,
                    fellBackToAppleOffline: fallbackReason != nil,
                    fallbackReason: fallbackReason,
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
            statusMessage: guidance
        )
    }
}
