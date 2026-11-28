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
            throw URLError(.badURL)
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
            throw URLError(.badURL)
        }

        let sourceDesc = sourceLanguage == "auto" ? "the detected source language" : Self.languageDisplayName(sourceLanguage)
        let targetDesc = Self.languageDisplayName(targetLanguage)

        let systemPrompt = "You are a precise, natural conversational translator. Return ONLY the translated text without quotes, explanations, or commentary."
        let userPrompt = "Translate from \(sourceDesc) into natural \(targetDesc), preserving tone and formatting:\n\n\(text)"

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

        if let cleanKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanKey.isEmpty {
            request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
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

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        guard let parsed = Self.extractAssistantText(from: data), !parsed.isEmpty else {
            throw URLError(.cannotParseResponse)
        }
        return parsed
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
