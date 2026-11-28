import Foundation

public protocol GeminiHTTPClient: Sendable {
    func translate(text: String, sourceLanguage: String, targetLanguage: String, apiKey: String) async throws -> String
}

/// Optional conversational translator backed by Google Gemini 2.5 Flash (`generativelanguage.googleapis.com`).
/// Strictly inactive unless the user explicitly enters an API Key in Settings (stored in macOS Keychain).
public actor GeminiTranslationService: GeminiHTTPClient {
    public static let endpointBase = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

    public init() {}

    public func translate(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        apiKey: String
    ) async throws -> String {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            throw URLError(.userAuthenticationRequired)
        }
        guard var components = URLComponents(string: Self.endpointBase) else {
            throw URLError(.badURL)
        }
        components.queryItems = [URLQueryItem(name: "key", value: cleanKey)]
        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let sourceDesc = sourceLanguage == "auto" ? "the detected source language" : Self.languageDisplayName(sourceLanguage)
        let targetDesc = Self.languageDisplayName(targetLanguage)

        let prompt = """
        Translate the following text from \(sourceDesc) into natural, conversational \(targetDesc).
        Preserve the tone, formatting, and meaning accurately.
        Return ONLY the translated text with no quotes, explanations, or extra commentary.

        Text:
        \(text)
        """

        let payload: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        ["text": prompt]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.2,
            ],
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        guard let parsed = Self.extractCandidateText(from: data), !parsed.isEmpty else {
            throw URLError(.cannotParseResponse)
        }
        return parsed
    }

    public static func extractCandidateText(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.first?["text"] as? String else {
            return nil
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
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
        default: return code
        }
    }
}
