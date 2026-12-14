import Foundation

/// Structured, redacted HTTP/network error for AI translation providers (never exposes opaque `-1011`).
public struct TranslationProviderError: Error, LocalizedError, Equatable, Sendable {
    public let providerName: String
    public let statusCode: Int?
    public let serverMessage: String
    public let modelName: String?
    public let retryAfterSeconds: TimeInterval?

    public init(
        providerName: String,
        statusCode: Int? = nil,
        serverMessage: String,
        modelName: String? = nil,
        retryAfterSeconds: TimeInterval? = nil
    ) {
        self.providerName = providerName
        self.statusCode = statusCode
        self.serverMessage = ErrorLogService.redactSensitiveTokens(serverMessage)
        self.modelName = modelName
        self.retryAfterSeconds = retryAfterSeconds
    }

    public var shortCodeLabel: String {
        if let statusCode {
            return "\(providerName) HTTP \(statusCode)"
        }
        return "\(providerName) offline"
    }

    public var errorDescription: String? {
        if let statusCode {
            return "HTTP \(statusCode): \(serverMessage)"
        }
        return serverMessage
    }

    public func localizedDiagnosticHint(languageCode: String) -> String {
        let isRU = languageCode.hasPrefix("ru")
        let isTH = languageCode.hasPrefix("th")
        guard let code = statusCode else {
            return "✗ \(serverMessage)"
        }
        switch code {
        case 400:
            if isRU { return "✗ HTTP 400 — неверный формат ключа или запроса (\(serverMessage))" }
            if isTH { return "✗ HTTP 400 — คีย์หรือคำขอไม่ถูกต้อง" }
            return "✗ HTTP 400 — invalid key or request"
        case 401:
            if isRU { return "✗ HTTP 401 — неверный ключ" }
            if isTH { return "✗ HTTP 401 — API Key ไม่ถูกต้อง" }
            return "✗ HTTP 401 — invalid API key"
        case 402:
            if isRU { return "✗ HTTP 402 — требуется биллинг или нет доступа" }
            if isTH { return "✗ HTTP 402 — ต้องเปิดใช้งานการเรียกเก็บเงินหรือไม่มีสิทธิ์" }
            return "✗ HTTP 402 — billing required or access denied"
        case 403:
            if isRU { return "✗ HTTP 403 — требуется биллинг или нет доступа к API/региону" }
            if isTH { return "✗ HTTP 403 — ต้องเปิดการเรียกเก็บเงินหรือไม่มีสิทธิ์เข้าถึง API/ภูมิภาค" }
            return "✗ HTTP 403 — billing required or API/region access denied"
        case 404:
            if isRU { return "✗ HTTP 404 — модель не найдена" }
            if isTH { return "✗ HTTP 404 — ไม่พบโมเดลที่เลือก" }
            return "✗ HTTP 404 — model not found"
        case 413:
            if isRU { return "✗ HTTP 413 — текст превышает лимит размера запроса" }
            if isTH { return "✗ HTTP 413 — ข้อความมีขนาดเกินขีดจำกัดคำขอ" }
            return "✗ HTTP 413 — request payload too large"
        case 429:
            if isRU { return "✗ HTTP 429 — исчерпан лимит запросов" }
            if isTH { return "✗ HTTP 429 — เกินขีดจำกัดคำขอแล้ว" }
            return "✗ HTTP 429 — rate limit exceeded"
        default:
            return "✗ HTTP \(code) — \(serverMessage)"
        }
    }

    /// Parses retry delay from `Retry-After` header or provider error body (e.g. Groq's `"try again in 12.4s"` / `"in 1m5.2s"`).
    public static func parseRetryAfterSeconds(headerValue: String? = nil, serverMessage: String? = nil) -> TimeInterval? {
        if let rawHeader = headerValue?.trimmingCharacters(in: .whitespacesAndNewlines), !rawHeader.isEmpty {
            if let seconds = TimeInterval(rawHeader), seconds > 0 {
                return seconds
            }
        }
        guard let message = serverMessage, !message.isEmpty else { return nil }
        let pattern = #"try again in\s+(?:(\d+)m)?(\d+(?:\.\d+)?)s"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: message, range: NSRange(message.startIndex..., in: message)) {
            var total: TimeInterval = 0
            if match.range(at: 1).location != NSNotFound,
               let minRange = Range(match.range(at: 1), in: message),
               let minutes = TimeInterval(message[minRange]) {
                total += minutes * 60
            }
            if match.range(at: 2).location != NSNotFound,
               let secRange = Range(match.range(at: 2), in: message),
               let seconds = TimeInterval(message[secRange]) {
                total += seconds
            }
            if total > 0 {
                return total
            }
        }
        return nil
    }

    /// Extracts concise error message from Google Gemini, Vertex AI Express, or OpenAI-compatible JSON payloads.
    public static func parseServerErrorMessage(from data: Data, statusCode: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) {
            if let dict = obj as? [String: Any],
               let err = dict["error"] as? [String: Any],
               let msg = err["message"] as? String,
               !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return truncateAndRedact(msg)
            }
            if let arr = obj as? [[String: Any]],
               let first = arr.first,
               let err = first["error"] as? [String: Any],
               let msg = err["message"] as? String,
               !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return truncateAndRedact(msg)
            }
            if let dict = obj as? [String: Any],
               let msg = dict["message"] as? String,
               !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return truncateAndRedact(msg)
            }
        }
        if let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty {
            return truncateAndRedact(raw)
        }
        return HTTPURLResponse.localizedString(forStatusCode: statusCode)
    }

    private static func truncateAndRedact(_ text: String) -> String {
        let cleaned = ErrorLogService.redactSensitiveTokens(text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count <= 140 {
            return cleaned
        }
        return String(cleaned.prefix(137)) + "…"
    }
}

public struct GeminiTranslationResponse: Equatable, Sendable {
    public let text: String
    public let modelUsed: String

    public init(text: String, modelUsed: String) {
        self.text = text
        self.modelUsed = modelUsed
    }
}

public protocol GeminiHTTPClient: Sendable {
    func translateDetailed(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        apiKey: String
    ) async throws -> GeminiTranslationResponse

    func translateWithPrompt(
        systemPrompt: String,
        userText: String,
        preferredModel: String?,
        apiKey: String,
        timeoutSeconds: TimeInterval
    ) async throws -> GeminiTranslationResponse
}

public extension GeminiHTTPClient {
    func translate(text: String, sourceLanguage: String, targetLanguage: String, apiKey: String) async throws -> String {
        try await translateDetailed(text: text, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage, apiKey: apiKey).text
    }

    func translateWithPrompt(
        systemPrompt: String,
        userText: String,
        preferredModel: String?,
        apiKey: String,
        timeoutSeconds: TimeInterval
    ) async throws -> GeminiTranslationResponse {
        try await translateDetailed(
            text: userText,
            sourceLanguage: "auto",
            targetLanguage: "en",
            apiKey: apiKey
        )
    }
}

public struct GeminiEndpointCandidate: Equatable, Sendable {
    public let url: URL
    public let sendHeaderKey: Bool
    public let label: String

    public init(url: URL, sendHeaderKey: Bool, label: String) {
        self.url = url
        self.sendHeaderKey = sendHeaderKey
        self.label = label
    }
}

/// Optional conversational translator backed by Google Gemini (`generativelanguage.googleapis.com` for `AIza...` keys
/// and Vertex AI Express `aiplatform.googleapis.com` for `AQ....` keys) with automatic model fallback chain.
public actor GeminiTranslationService: GeminiHTTPClient {
    public static let fallbackModels: [String] = [
        "gemini-2.5-flash",
        "gemini-2.5-flash-lite",
        "gemini-flash-lite-latest",
        "gemini-flash-latest",
        "gemini-2.0-flash",
    ]

    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.httpMaximumConnectionsPerHost = 4
        self.session = URLSession(configuration: config)
    }

    /// Returns true for Google AI Studio / Vertex AI Express auth keys prefixed with `AQ.`.
    public static func isVertexExpressKey(_ rawKey: String) -> Bool {
        rawKey.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("AQ.")
    }

    /// Builds ordered endpoint candidates for a given API key and model.
    /// - Classic `AIza...` keys use `generativelanguage.googleapis.com` with `x-goog-api-key` header.
    /// - New `AQ....` keys try Vertex AI Express (`aiplatform.googleapis.com/v1/publishers/google/models/<model>:generateContent`)
    ///   first (with `x-goog-api-key` + `?key=`), and fall back to `generativelanguage.googleapis.com` if needed.
    public static func buildCandidateEndpoints(forKey rawKey: String, model: String) -> [GeminiEndpointCandidate] {
        let cleanKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else { return [] }

        var candidates: [GeminiEndpointCandidate] = []

        if isVertexExpressKey(cleanKey) {
            if var vertexComponents = URLComponents(string: "https://aiplatform.googleapis.com/v1/publishers/google/models/\(model):generateContent") {
                vertexComponents.queryItems = [URLQueryItem(name: "key", value: cleanKey)]
                if let url = vertexComponents.url {
                    candidates.append(GeminiEndpointCandidate(url: url, sendHeaderKey: true, label: "Vertex Express"))
                }
            }
            if let devURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") {
                candidates.append(GeminiEndpointCandidate(url: devURL, sendHeaderKey: true, label: "Gemini Developer"))
            }
        } else {
            if let devURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") {
                candidates.append(GeminiEndpointCandidate(url: devURL, sendHeaderKey: true, label: "Gemini Developer"))
            }
            if var vertexComponents = URLComponents(string: "https://aiplatform.googleapis.com/v1/publishers/google/models/\(model):generateContent") {
                vertexComponents.queryItems = [URLQueryItem(name: "key", value: cleanKey)]
                if let url = vertexComponents.url {
                    candidates.append(GeminiEndpointCandidate(url: url, sendHeaderKey: true, label: "Vertex Express"))
                }
            }
        }
        return candidates
    }

    public func translateDetailed(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        apiKey: String
    ) async throws -> GeminiTranslationResponse {
        let sourceDesc = sourceLanguage == "auto" ? "the detected source language" : Self.languageDisplayName(sourceLanguage)
        let targetDesc = Self.languageDisplayName(targetLanguage)
        let systemPrompt = """
        You are a strict, non-conversational machine translation engine.
        Translate the user's text into natural, idiomatic \(targetDesc) (expected source: \(sourceDesc)).
        Preserve the tone, formatting, and meaning accurately.
        CRITICAL RULES:
        1. Return ONLY the plain translated text with no quotes, markdown code blocks, explanations, or extra commentary.
        2. NEVER reply conversationally or ask the user for text.
        3. If the input text is actually written in a different language than \(sourceDesc), translate the actual input text cleanly into \(targetDesc) anyway.
        4. Translate colloquialisms, slang, anatomical words, and direct everyday speech faithfully at their exact natural register without self-censorship or euphemisms (e.g. direct colloquial RU "попа"/"жопа" -> "ass"/"butt" according to context).
        """
        return try await translateWithPrompt(
            systemPrompt: systemPrompt,
            userText: text,
            preferredModel: nil,
            apiKey: apiKey,
            timeoutSeconds: 15
        )
    }

    public func translateWithPrompt(
        systemPrompt: String,
        userText: String,
        preferredModel: String?,
        apiKey: String,
        timeoutSeconds: TimeInterval
    ) async throws -> GeminiTranslationResponse {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            throw TranslationProviderError(providerName: "Gemini", statusCode: 401, serverMessage: "API key is empty")
        }

        let prompt = """
        \(systemPrompt)

        Text:
        \(userText)
        """

        // Explicit `"role": "user"` is required by Vertex AI Express (`AQ.` keys) and accepted by Gemini Developer API (`AIza` keys).
        let payload: [String: Any] = [
            "contents": [
                [
                    "role": "user",
                    "parts": [
                        ["text": prompt]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.25,
            ],
            "safetySettings": [
                ["category": "HARM_CATEGORY_HARASSMENT", "threshold": "BLOCK_ONLY_HIGH"],
                ["category": "HARM_CATEGORY_HATE_SPEECH", "threshold": "BLOCK_ONLY_HIGH"],
                ["category": "HARM_CATEGORY_SEXUALLY_EXPLICIT", "threshold": "BLOCK_ONLY_HIGH"],
                ["category": "HARM_CATEGORY_DANGEROUS_CONTENT", "threshold": "BLOCK_ONLY_HIGH"],
            ],
        ]

        let bodyData = try JSONSerialization.data(withJSONObject: payload)

        var modelsToTry: [String] = []
        if let preferred = preferredModel?.trimmingCharacters(in: .whitespacesAndNewlines), !preferred.isEmpty {
            modelsToTry.append(preferred)
        }
        for fallback in Self.fallbackModels where !modelsToTry.contains(fallback) {
            modelsToTry.append(fallback)
        }

        var lastError: TranslationProviderError?

        for model in modelsToTry {
            try Task.checkCancellation()
            let endpoints = Self.buildCandidateEndpoints(forKey: cleanKey, model: model)
            var shouldTryNextModel = false

            for endpoint in endpoints {
                try Task.checkCancellation()
                var request = URLRequest(url: endpoint.url)
                request.httpMethod = "POST"
                request.timeoutInterval = max(4, timeoutSeconds)
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                if endpoint.sendHeaderKey {
                    request.setValue(cleanKey, forHTTPHeaderField: "x-goog-api-key")
                }
                request.httpBody = bodyData

                do {
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        lastError = TranslationProviderError(providerName: "Gemini", serverMessage: "Invalid HTTP response", modelName: model)
                        continue
                    }

                    if (200..<300).contains(http.statusCode) {
                        if let parsed = Self.extractCandidateText(from: data), !parsed.isEmpty {
                            return GeminiTranslationResponse(text: parsed, modelUsed: model)
                        }
                        lastError = TranslationProviderError(
                            providerName: "Gemini",
                            statusCode: http.statusCode,
                            serverMessage: "Empty translation candidate returned",
                            modelName: model
                        )
                        continue
                    }

                    let msg = TranslationProviderError.parseServerErrorMessage(from: data, statusCode: http.statusCode)
                    let retryAfter = TranslationProviderError.parseRetryAfterSeconds(
                        headerValue: http.value(forHTTPHeaderField: "Retry-After"),
                        serverMessage: msg
                    )
                    let providerErr = TranslationProviderError(
                        providerName: "Gemini",
                        statusCode: http.statusCode,
                        serverMessage: msg,
                        modelName: model,
                        retryAfterSeconds: retryAfter
                    )
                    lastError = providerErr

                    if http.statusCode == 404 {
                        shouldTryNextModel = true
                        continue
                    }
                    if http.statusCode == 429 {
                        shouldTryNextModel = true
                        break
                    }
                    if http.statusCode == 400 || http.statusCode == 401 || http.statusCode == 403 {
                        continue
                    }
                    throw providerErr
                } catch let providerErr as TranslationProviderError {
                    throw providerErr
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    throw TranslationProviderError(
                        providerName: "Gemini",
                        statusCode: nil,
                        serverMessage: error.localizedDescription,
                        modelName: model
                    )
                }
            }

            if !shouldTryNextModel {
                break
            }
        }

        throw lastError ?? TranslationProviderError(providerName: "Gemini", serverMessage: "Translation request failed")
    }

    public static func extractCandidateText(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            return nil
        }
        let joined = parts.compactMap { $0["text"] as? String }.joined()
        return stripMarkdownFences(from: joined)
    }

    private static func stripMarkdownFences(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") && text.hasSuffix("```") {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count >= 3 {
                text = lines.dropFirst().dropLast().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return text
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
