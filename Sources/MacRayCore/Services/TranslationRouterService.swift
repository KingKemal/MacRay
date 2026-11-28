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

    /// Attempts configured AI providers according to `config.routingMode`.
    /// Returns `nil` when Apple Offline should be used (either by choice or after fallback).
    public func tryAIProviders(
        _ text: String,
        sourceCode: String,
        targetCode: String,
        config: TranslationRequestConfig
    ) async -> (result: TranslationRouteResult?, fallbackReason: String?, fallbackShortHint: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, nil, nil) }

        switch config.routingMode {
        case .appleOfflineOnly:
            return (nil, nil, nil)

        case .geminiAPI:
            guard config.hasGeminiKey, let key = config.geminiAPIKey else {
                return (nil, "Gemini API key not configured", "Gemini no key")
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
                        nil,
                        nil
                    )
                }
                return (nil, "Gemini returned empty response", "Gemini empty")
            } catch let providerErr as TranslationProviderError {
                return (nil, "\(providerErr.shortCodeLabel): \(providerErr.serverMessage)", providerErr.shortCodeLabel)
            } catch {
                return (nil, "Gemini error: \(ErrorLogService.redactSensitiveTokens(error.localizedDescription))", "Gemini offline")
            }

        case .openAICompatible:
            guard config.canAttemptOpenAIProvider else {
                return (nil, "\(config.openAIPreset.displayName) provider not configured", "\(config.openAIPreset.displayName) no key")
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
                        nil,
                        nil
                    )
                }
                return (nil, "\(config.openAIPreset.displayName) returned empty response", "\(config.openAIPreset.displayName) empty")
            } catch let providerErr as TranslationProviderError {
                return (nil, "\(providerErr.shortCodeLabel): \(providerErr.serverMessage)", providerErr.shortCodeLabel)
            } catch {
                return (nil, "\(config.openAIPreset.displayName) error: \(ErrorLogService.redactSensitiveTokens(error.localizedDescription))", "\(config.openAIPreset.displayName) offline")
            }

        case .auto:
            var reasons: [String] = []
            var firstShortHint: String?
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
                            nil,
                            nil
                        )
                    }
                    reasons.append("Gemini returned empty response")
                    firstShortHint = firstShortHint ?? "Gemini empty"
                } catch let providerErr as TranslationProviderError {
                    reasons.append("\(providerErr.shortCodeLabel): \(providerErr.serverMessage)")
                    firstShortHint = firstShortHint ?? providerErr.shortCodeLabel
                } catch {
                    reasons.append("Gemini unavailable: \(ErrorLogService.redactSensitiveTokens(error.localizedDescription))")
                    firstShortHint = firstShortHint ?? "Gemini offline"
                }
            }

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
                            nil,
                            nil
                        )
                    }
                    reasons.append("\(config.openAIPreset.displayName) returned empty response")
                    firstShortHint = firstShortHint ?? "\(config.openAIPreset.displayName) empty"
                } catch let providerErr as TranslationProviderError {
                    reasons.append("\(providerErr.shortCodeLabel): \(providerErr.serverMessage)")
                    firstShortHint = firstShortHint ?? providerErr.shortCodeLabel
                } catch {
                    reasons.append("\(config.openAIPreset.displayName) unavailable: \(ErrorLogService.redactSensitiveTokens(error.localizedDescription))")
                    firstShortHint = firstShortHint ?? "\(config.openAIPreset.displayName) offline"
                }
            }

            return (nil, reasons.isEmpty ? nil : reasons.joined(separator: "; "), firstShortHint)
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
