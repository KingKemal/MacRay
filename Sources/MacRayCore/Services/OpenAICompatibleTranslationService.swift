import Foundation

public protocol OpenAICompatibleHTTPClient: Sendable {
    func translate(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        baseURL: String,
        model: String,
        apiKey: String?
    ) async throws -> String

    func translateWithPrompt(
        systemPrompt: String,
        userText: String,
        baseURL: String,
        model: String,
        apiKey: String?,
        timeoutSeconds: TimeInterval
    ) async throws -> String
}

public extension OpenAICompatibleHTTPClient {
    func translateWithPrompt(
        systemPrompt: String,
        userText: String,
        baseURL: String,
        model: String,
        apiKey: String?,
        timeoutSeconds: TimeInterval
    ) async throws -> String {
        try await translate(
            text: userText,
            sourceLanguage: "auto",
            targetLanguage: "en",
            baseURL: baseURL,
            model: model,
            apiKey: apiKey
        )
    }
}

/// Optional OpenAI-compatible Chat Completions translator supporting Groq, OpenRouter,
/// Local Ollama (`http://127.0.0.1:11434/v1`), or any custom OpenAI-compatible endpoint.
public actor OpenAICompatibleTranslationService: OpenAICompatibleHTTPClient {
    /// Conservative payload guard for Groq free-tier TPM ceilings (e.g. `openai/gpt-oss-120b` 8,000 TPM)
    /// so oversized pastes route cleanly to Apple Offline before triggering HTTP 413.
    public static let groqMaxRequestCharacters: Int = 2_800
    public static let groqMaxEstimatedTokens: Int = 3_200

    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.httpMaximumConnectionsPerHost = 4
        self.session = URLSession(configuration: config)
    }

    /// Conservative token estimate (Cyrillic/Thai/CJK tokenize denser than ASCII English).
    public static func estimatedTokenCount(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var asciiChars = 0
        var nonASCIIChars = 0
        for scalar in text.unicodeScalars {
            if scalar.isASCII {
                asciiChars += 1
            } else {
                nonASCIIChars += 1
            }
        }
        // ~3.5 ASCII chars/token, ~1.5 non-ASCII chars/token + ~160 prompt overhead
        let bodyTokens = Int(ceil(Double(asciiChars) / 3.5 + Double(nonASCIIChars) / 1.5))
        return bodyTokens + 160
    }

    /// Returns `true` when `text` is likely to exceed the provider's single-request/TPM ceiling (HTTP 413).
    public static func exceedsProviderPayloadLimit(
        text: String,
        baseURL: String,
        model: String
    ) -> Bool {
        let lowerBase = baseURL.lowercased()
        let lowerModel = model.lowercased()
        let isGroq = lowerBase.contains("groq.com") || lowerModel.contains("gpt-oss")
        guard isGroq else { return false }
        if text.count > groqMaxRequestCharacters {
            return true
        }
        return estimatedTokenCount(for: text) > groqMaxEstimatedTokens
    }

    public func translate(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        baseURL: String,
        model: String,
        apiKey: String?
    ) async throws -> String {
        let sourceDesc = sourceLanguage == "auto" ? "the detected source language" : Self.languageDisplayName(sourceLanguage)
        let targetDesc = Self.languageDisplayName(targetLanguage)

        let systemPrompt = """
        You are a strict, non-conversational machine translation engine.
        Translate the user's input text into natural, idiomatic \(targetDesc), preserving tone and formatting.
        CRITICAL RULES:
        1. Output ONLY the plain translated text — never include quotes, markdown code fences, explanations, greetings, or commentary.
        2. NEVER reply conversationally and NEVER ask the user to provide text (e.g. never say "Could you please provide...").
        3. If the input text is actually written in a different language than \(sourceDesc), ignore the declared source language and translate the actual input text cleanly into \(targetDesc) anyway.
        4. Translate colloquialisms, slang, anatomical words, and direct everyday speech faithfully at their exact natural register without self-censorship or euphemisms (e.g. direct colloquial RU "попа"/"жопа" -> "ass"/"butt" according to context).
        """
        let userPrompt = "Translate into \(targetDesc) (expected source: \(sourceDesc)):\n\n\(text)"
        return try await translateWithPrompt(
            systemPrompt: systemPrompt,
            userText: userPrompt,
            baseURL: baseURL,
            model: model,
            apiKey: apiKey,
            timeoutSeconds: 18
        )
    }

    public func translateWithPrompt(
        systemPrompt: String,
        userText: String,
        baseURL: String,
        model: String,
        apiKey: String?,
        timeoutSeconds: TimeInterval
    ) async throws -> String {
        let trimmedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty, !trimmedModel.isEmpty else {
            throw TranslationProviderError(providerName: "OpenAI", statusCode: 400, serverMessage: "Base URL or model is empty")
        }

        let endpointString: String
        if trimmedBase.hasSuffix("/chat/completions") {
            endpointString = trimmedBase
        } else if trimmedBase.hasSuffix("/") {
            endpointString = trimmedBase + "chat/completions"
        } else {
            endpointString = trimmedBase + "/chat/completions"
        }

        guard let url = URL(string: endpointString) else {
            throw TranslationProviderError(providerName: "OpenAI", statusCode: 400, serverMessage: "Invalid endpoint URL")
        }

        let providerLabel: String = {
            let host = url.host?.lowercased() ?? ""
            if host.contains("groq.com") { return "Groq" }
            if host.contains("openrouter.ai") { return "OpenRouter" }
            if host.contains("mistral.ai") { return "Mistral" }
            if host.contains("deepseek.com") { return "DeepSeek" }
            if host.contains("openai.com") { return "ChatGPT" }
            if host == "127.0.0.1" || host == "localhost" { return "Local AI" }
            return "Custom AI"
        }()

        if Self.exceedsProviderPayloadLimit(text: userText, baseURL: trimmedBase, model: trimmedModel) {
            throw TranslationProviderError(
                providerName: providerLabel,
                statusCode: 413,
                serverMessage: "Request exceeds safe \(providerLabel) size limit (\(userText.count) chars)",
                modelName: trimmedModel
            )
        }

        let payload: [String: Any] = [
            "model": trimmedModel,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userText],
            ],
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = max(4, timeoutSeconds)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let rawKey = apiKey {
            let cleanKey = KeychainStore.sanitizeKey(rawKey)
            if !cleanKey.isEmpty {
                request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
            }
        }
        if url.host?.lowercased().contains("openrouter.ai") == true {
            request.setValue("https://kingkemal.github.io/MacRay/", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("MacRay", forHTTPHeaderField: "X-Title")
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        for attempt in 0..<2 {
            try Task.checkCancellation()
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw TranslationProviderError(providerName: providerLabel, serverMessage: "Invalid HTTP response", modelName: trimmedModel)
                }
                guard (200..<300).contains(http.statusCode) else {
                    let msg = TranslationProviderError.parseServerErrorMessage(from: data, statusCode: http.statusCode)
                    let retryAfter = TranslationProviderError.parseRetryAfterSeconds(
                        headerValue: http.value(forHTTPHeaderField: "Retry-After"),
                        serverMessage: msg
                    )
                    if http.statusCode == 429, attempt == 0, let delay = retryAfter, delay > 0, delay <= 2.5 {
                        let clampedDelay = max(0.6, min(delay, 2.5))
                        try await Task.sleep(nanoseconds: UInt64(clampedDelay * 1_000_000_000))
                        continue
                    }
                    throw TranslationProviderError(
                        providerName: providerLabel,
                        statusCode: http.statusCode,
                        serverMessage: msg,
                        modelName: trimmedModel,
                        retryAfterSeconds: retryAfter
                    )
                }

                guard let parsed = Self.extractAssistantText(from: data), !parsed.isEmpty else {
                    throw TranslationProviderError(
                        providerName: providerLabel,
                        statusCode: http.statusCode,
                        serverMessage: "Empty assistant message returned",
                        modelName: trimmedModel
                    )
                }
                return parsed
            } catch let providerErr as TranslationProviderError {
                throw providerErr
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw TranslationProviderError(
                    providerName: providerLabel,
                    statusCode: nil,
                    serverMessage: error.localizedDescription,
                    modelName: trimmedModel
                )
            }
        }

        throw TranslationProviderError(
            providerName: providerLabel,
            statusCode: 429,
            serverMessage: "Rate limit exceeded",
            modelName: trimmedModel
        )
    }

    /// Pure JSON extractor for standard OpenAI Chat Completions responses (unit-testable offline).
    public static func extractAssistantText(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            return nil
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func languageDisplayName(_ code: String) -> String {
        switch code.lowercased() {
        case "ru": return "Russian"
        case "th": return "Thai"
        case "en": return "English"
        case "de": return "German"
        case "fr": return "French"
        case "es": return "Spanish"
        case "zh-hans", "zh": return "Simplified Chinese"
        case "ja": return "Japanese"
        case "ko": return "Korean"
        case "uk": return "Ukrainian"
        case "tr": return "Turkish"
        case "pt": return "Portuguese"
        case "it": return "Italian"
        case "pl": return "Polish"
        case "ar": return "Arabic"
        case "vi": return "Vietnamese"
        case "id": return "Indonesian"
        default: return code
        }
    }
}
