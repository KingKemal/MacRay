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
}

/// Optional OpenAI-compatible Chat Completions translator supporting Groq, OpenRouter,
/// Local Ollama (`http://127.0.0.1:11434/v1`), or any custom OpenAI-compatible endpoint.
public actor OpenAICompatibleTranslationService: OpenAICompatibleHTTPClient {
    public init() {}

    public func translate(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        baseURL: String,
        model: String,
        apiKey: String?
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
            if host == "127.0.0.1" || host == "localhost" { return "Local AI" }
            return "Custom AI"
        }()

        let sourceDesc = sourceLanguage == "auto" ? "the detected source language" : Self.languageDisplayName(sourceLanguage)
        let targetDesc = Self.languageDisplayName(targetLanguage)

        let systemPrompt = """
        You are a strict, non-conversational machine translation engine.
        Translate the user's input text into natural, idiomatic \(targetDesc), preserving tone and formatting.
        CRITICAL RULES:
        1. Output ONLY the plain translated text — never include quotes, markdown code fences, explanations, greetings, or commentary.
        2. NEVER reply conversationally and NEVER ask the user to provide text (e.g. never say "Could you please provide...").
        3. If the input text is actually written in a different language than \(sourceDesc), ignore the declared source language and translate the actual input text cleanly into \(targetDesc) anyway.
        """
        let userPrompt = "Translate into \(targetDesc) (expected source: \(sourceDesc)):\n\n\(text)"

        let payload: [String: Any] = [
            "model": trimmedModel,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt],
            ],
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 18
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let rawKey = apiKey {
            let cleanKey = KeychainStore.sanitizeKey(rawKey)
            if !cleanKey.isEmpty {
                request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
            }
        }
        if url.host?.lowercased().contains("openrouter.ai") == true {
            request.setValue("https://github.com/KingKemal/MacRay", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("MacRay", forHTTPHeaderField: "X-Title")
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw TranslationProviderError(providerName: providerLabel, serverMessage: "Invalid HTTP response", modelName: trimmedModel)
            }
            guard (200..<300).contains(http.statusCode) else {
                let msg = TranslationProviderError.parseServerErrorMessage(from: data, statusCode: http.statusCode)
                throw TranslationProviderError(
                    providerName: providerLabel,
                    statusCode: http.statusCode,
                    serverMessage: msg,
                    modelName: trimmedModel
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
        } catch {
            throw TranslationProviderError(
                providerName: providerLabel,
                statusCode: nil,
                serverMessage: error.localizedDescription,
                modelName: trimmedModel
            )
        }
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
