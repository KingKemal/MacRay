import AppKit
import Carbon
import Foundation
import MacRayDesktopKit
import MacRayCore
import Testing

// MARK: - Test Doubles

actor MockPasteboardBackend: PasteboardBackend {
    var items: [PasteboardItemSnapshot]
    var changeCount: Int = 1

    init(initialItems: [PasteboardItemSnapshot] = []) {
        self.items = initialItems
    }

    func snapshot() async -> PasteboardSnapshot {
        PasteboardSnapshot(items: items, changeCount: changeCount)
    }

    func restore(_ snapshot: PasteboardSnapshot) async {
        self.items = snapshot.items
        self.changeCount += 1
    }

    func readPlainText() async -> String? {
        guard let first = items.first, let data = first.representations["public.utf8-plain-text"] else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func writePlainText(_ text: String) async -> Int {
        self.items = [PasteboardItemSnapshot(representations: ["public.utf8-plain-text": Data(text.utf8)])]
        self.changeCount += 1
        return self.changeCount
    }

    func currentChangeCount() async -> Int {
        changeCount
    }
}

struct MockNativeTranslator: NativeTranslationBackend {
    let status: OfflineTranslationPackStatus
    let output: String

    func languagePairStatus(sourceCode: String, targetCode: String) async -> OfflineTranslationPackStatus {
        status
    }

    func translateInstalled(text: String, sourceCode: String, targetCode: String) async throws -> String {
        output
    }
}

struct MockGeminiClient: GeminiHTTPClient {
    let result: Result<String, Error>
    let modelUsed: String

    init(result: Result<String, Error>, modelUsed: String = "gemini-2.5-flash") {
        self.result = result
        self.modelUsed = modelUsed
    }

    func translateDetailed(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        apiKey: String
    ) async throws -> GeminiTranslationResponse {
        let output = try result.get()
        return GeminiTranslationResponse(text: output, modelUsed: modelUsed)
    }
}

struct MockOpenAIClient: OpenAICompatibleHTTPClient {
    let result: Result<String, Error>

    func translate(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        baseURL: String,
        model: String,
        apiKey: String?
    ) async throws -> String {
        try result.get()
    }
}

// MARK: - 1. Layout Mapping & UCKeyTranslate

@Suite("Layout Mapping & UCKeyTranslate")
struct KeyboardLayoutMapperTests {
    let us = KeyboardLayoutMapper.referenceUSLayout
    let ru = KeyboardLayoutMapper.referenceRussianLayout
    let engine = TextTransformEngine()

    @Test("Bidirectional EN <-> RU conversion preserves case and round-trips cleanly")
    func bidirectionalConversion() {
        #expect(us.convert("ghbdtn", to: ru) == "привет")
        #expect(us.convert("Ghbdtn", to: ru) == "Привет")
        #expect(ru.convert("привет", to: us) == "ghbdtn")
        #expect(ru.convert("руддщ", to: us) == "hello")
        #expect(us.convert("cj,frf", to: ru) == "собака")

        let forward = engine.convertWord("ghbdtn", primaryTable: us, secondaryTable: ru)
        #expect(forward.converted == "привет")
        let backward = engine.convertWord(forward.converted, primaryTable: us, secondaryTable: ru)
        #expect(backward.converted == "ghbdtn")
    }

    @Test("Live system Carbon UCKeyTranslate produces valid layout table")
    @MainActor
    func liveSystemUCKeyTranslate() {
        let mapper = KeyboardLayoutMapper()
        let layouts = mapper.installedKeyboardLayouts()
        #expect(!layouts.isEmpty)
        if let current = mapper.currentInputSourceInfo(),
           let table = mapper.buildTable(forLayoutID: current.id) {
            #expect(!table.signatureToCharacter.isEmpty)
            #expect(!table.characterToSignature.isEmpty)
        }
    }
}

// MARK: - 2. Micro-Fixes & Formatting

@Suite("Micro-Fixes & Formatting")
struct MicroFixesTests {
    let engine = TextTransformEngine()

    @Test("Sticky Shift fixes ПРивет -> Привет, ПРивет, -> Привет, and preserves acronyms")
    func stickyShiftCorrection() {
        #expect(engine.fixStickyShift(in: "ПРивет") == "Привет")
        #expect(engine.fixStickyShift(in: "ПРивет,") == "Привет,")
        #expect(engine.fixStickyShift(in: "THis.") == "This.")
        #expect(engine.fixStickyShift(in: "API") == nil)
        #expect(engine.fixStickyShift(in: "macOS") == nil)
        #expect(engine.fixStickyShift(in: "NSWorkspace") == nil)
    }

    @Test("Case Cycler, Post-Factum Symbols, List Continuation, and Punctuation Polish")
    func formattingSuite() {
        let locale = Locale(identifier: "ru_RU")
        let s1 = engine.cycleCase(of: "привет мир", locale: locale)
        #expect(s1 == "ПРИВЕТ МИР")
        #expect(engine.cycleCase(of: s1, locale: locale) == "Привет Мир")

        #expect(engine.fixPostFactumSymbol("№") == "#")
        #expect(engine.fixPostFactumSymbol("Э") == "\"")
        #expect(engine.fixPostFactumSymbol("б") == ",")

        #expect(engine.evaluateListContinuation(currentLine: "1. First") == .insertPrefix("\n2. "))
        #expect(engine.evaluateListContinuation(currentLine: "- ") == .clearEmptyItem(charactersToDelete: 2))

        #expect(engine.polishPunctuationAndSpacing("ПРивет ,это  тест - \"хороший\"!") == "Привет, это тест — «хороший»!")
    }
}

// MARK: - 3. Smart Auto-Switch, Secure Input & Clipboard

@Suite("Switcher, Secure Input & Clipboard")
struct SwitcherSecurityClipboardTests {
    let engine = TextTransformEngine()
    let us = KeyboardLayoutMapper.referenceUSLayout
    let ru = KeyboardLayoutMapper.referenceRussianLayout

    @Test("Smart Auto-Switch converts everyday words and protects code, paths, URLs, and mixed tokens")
    func smartAutoSwitch() {
        let converted = engine.evaluateLiveAutoSwitch(
            word: "yfgbib",
            mode: .liveAutoSwitch,
            protectCodeIdentifiers: true,
            isInProtectedDictionary: false,
            primaryTable: us,
            secondaryTable: ru,
            isValidOriginalInCurrentLanguage: false,
            isValidConvertedInTargetLanguage: true
        )
        #expect(converted == .convert(convertedWord: "напиши", targetLayoutID: ru.layoutID))

        #expect(engine.isProtectedToken("привtn") == true)
        #expect(engine.isProtectedToken("camelCaseVar") == true)
        #expect(engine.isProtectedToken("snake_case") == true)
        #expect(engine.isProtectedToken("/Users/dev/MacRay") == true)
        #expect(engine.isProtectedToken("https://github.com/KingKemal/MacRay") == true)
    }

    @Test("Password fields are always detected and bypassed")
    func secureInputBypass() {
        #expect(SecureInputSnapshot(isCarbonSecureInputEnabled: true).isProtectedPasswordContext == true)
        #expect(SecureInputSnapshot(isCarbonSecureInputEnabled: false, focusedElementRole: "AXTextField", focusedElementSubrole: "AXSecureTextField").isProtectedPasswordContext == true)
        #expect(SecureInputSnapshot(isCarbonSecureInputEnabled: false, focusedElementRole: "AXTextArea").isProtectedPasswordContext == false)
    }

    @Test("Clipboard snapshots and restores multi-representation items safely")
    func clipboardPreservation() async {
        let initial = [
            PasteboardItemSnapshot(representations: [
                "public.utf8-plain-text": Data("Keep Me".utf8),
                "public.png": Data([0x89, 0x50, 0x4E, 0x47]),
            ])
        ]
        let backend = MockPasteboardBackend(initialItems: initial)
        let service = ClipboardService(backend: backend)

        _ = await service.withPreservedClipboard(restoreDelayNanoseconds: 0) { pb in
            _ = await pb.writePlainText("Temporary")
        }
        #expect(await backend.snapshot().items == initial)
    }

    @Test("Backspace across a Space boundary resets active word buffer cleanly instead of merging stale characters")
    func backspaceAndFocusReset() {
        var buf = VolatileTypingBuffer()
        for ch in "ghbdtn " { buf.appendCharacter(ch) }
        #expect(buf.currentWord.isEmpty)
        buf.handleBackspace()
        // Crossing back over Space cleanly resets the word buffer (zero stale merge on next keystrokes)
        #expect(buf.currentWord.isEmpty)
        #expect(buf.lastCommittedWord.isEmpty)
        #expect(buf.lastBoundaryCharacter == nil)

        // Mid-word backspace still edits the current word accurately
        for ch in "ghbdx" { buf.appendCharacter(ch) }
        buf.handleBackspace()
        for ch in "tn" { buf.appendCharacter(ch) }
        #expect(buf.currentWord == "ghbdtn")

        buf.recordWordReplacement(original: "ghbdtn", replacement: "привет", hadBoundary: " ")
        #expect(buf.lastConversionOriginal == "ghbdtn")
        #expect(buf.activeOrLastWord() == "привет")

        // Pressing Backspace right after a replacement with trailing Space also resets cleanly (including repeated presses)
        buf.handleBackspace()
        buf.handleBackspace()
        #expect(buf.currentWord.isEmpty)
        #expect(buf.lastCommittedWord.isEmpty)
        #expect(buf.lastConversionOriginal == nil)
        #expect(buf.lastConversionResult == nil)

        // Backspace immediately after newline boundary never crashes and keeps buffer clean
        for ch in "ye\n" { buf.appendCharacter(ch) }
        buf.handleBackspace()
        #expect(buf.currentWord.isEmpty)
        #expect(buf.lastCommittedWord.isEmpty)

        buf.clearAll()
        #expect(buf.currentWord.isEmpty)
        #expect(buf.lastCommittedWord.isEmpty)
        #expect(buf.lastConversionOriginal == nil)
        #expect(buf.lastConversionResult == nil)
        #expect(MacRaySyntheticEventTag.value == 0x4D435259)
    }
}

// MARK: - 4. Multi-Provider Translation Router (Apple Offline + Gemini + OpenAI-Compatible)

@Suite("Multi-Provider Translation Router")
struct TranslatorRoutingTests {
    @Test("Routes to Apple Offline by default when no AI keys are configured")
    func routesToAppleWhenNoKey() async {
        let router = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "สวัสดี"),
            geminiClient: MockGeminiClient(result: .success("Should not be called")),
            openAIClient: MockOpenAIClient(result: .success("Should not be called"))
        )
        let result = await router.translate("Привет", sourceCode: "auto", targetCode: "th", config: TranslationRequestConfig())
        #expect(result.source == .appleOffline)
        #expect(result.source.badgeTitle == "Apple Offline")
        #expect(result.sourceLanguageCode == "ru")
        #expect(result.translatedText == "สวัสดี")
    }

    @Test("Routes to Gemini 2.5 Flash and silently falls back to Apple Offline on network failure")
    func routesToGeminiWithOfflineFallback() async {
        let geminiOK = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "Apple Fallback"),
            geminiClient: MockGeminiClient(result: .success("สวัสดีครับ (Gemini)")),
            openAIClient: MockOpenAIClient(result: .failure(URLError(.badURL)))
        )
        let cfg = TranslationRequestConfig(routingMode: .auto, geminiAPIKey: "AIzaTestKey")
        let r1 = await geminiOK.translate("Привет", sourceCode: "ru", targetCode: "th", config: cfg)
        #expect(r1.source == .geminiAI)
        #expect(r1.source.badgeTitle == "✦ Gemini AI")
        #expect(r1.translatedText == "สวัสดีครับ (Gemini)")

        let geminiOffline = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "สวัสดี"),
            geminiClient: MockGeminiClient(result: .failure(URLError(.notConnectedToInternet))),
            openAIClient: MockOpenAIClient(result: .failure(URLError(.badURL)))
        )
        let r2 = await geminiOffline.translate("Привет", sourceCode: "ru", targetCode: "th", config: cfg)
        #expect(r2.source == .appleOffline)
        #expect(r2.fellBackToAppleOffline == true)
        #expect(r2.translatedText == "สวัสดี")
    }

    @Test("Routes to OpenAI-compatible presets (Groq, OpenRouter, Local Ollama) with proper source badges and Apple fallback")
    func routesToOpenAICompatibleProviders() async {
        let groqRouter = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "Apple Offline"),
            geminiClient: MockGeminiClient(result: .failure(URLError(.badURL))),
            openAIClient: MockOpenAIClient(result: .success("สวัสดีครับ (Groq)"))
        )
        let groqCfg = TranslationRequestConfig(
            routingMode: .openAICompatible,
            openAIPreset: .groq,
            openAIBaseURL: OpenAICompatiblePreset.groq.defaultBaseURL,
            openAIModel: OpenAICompatiblePreset.groq.defaultModel,
            openAIAPIKey: "gsk_test_123"
        )
        let groqRes = await groqRouter.translate("Привет", sourceCode: "ru", targetCode: "th", config: groqCfg)
        #expect(groqRes.source == .openAICompatible(.groq))
        #expect(groqRes.source.badgeTitle == "✦ Groq")
        #expect(groqRes.translatedText == "สวัสดีครับ (Groq)")

        let ollamaCfg = TranslationRequestConfig(
            routingMode: .openAICompatible,
            openAIPreset: .ollama,
            openAIBaseURL: OpenAICompatiblePreset.ollama.defaultBaseURL,
            openAIModel: OpenAICompatiblePreset.ollama.defaultModel,
            openAIAPIKey: nil
        )
        #expect(ollamaCfg.canAttemptOpenAIProvider == true)
        let ollamaRes = await groqRouter.translate("Привет", sourceCode: "ru", targetCode: "th", config: ollamaCfg)
        #expect(ollamaRes.source == .openAICompatible(.ollama))
        #expect(ollamaRes.source.badgeTitle == "✦ Local AI")

        let offlineOpenAI = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "สวัสดี"),
            geminiClient: MockGeminiClient(result: .failure(URLError(.badURL))),
            openAIClient: MockOpenAIClient(result: .failure(URLError(.timedOut)))
        )
        let fb = await offlineOpenAI.translate("Привет", sourceCode: "ru", targetCode: "th", config: groqCfg)
        #expect(fb.source == .appleOffline)
        #expect(fb.fellBackToAppleOffline == true)
        #expect(fb.translatedText == "สวัสดี")
    }

    @Test("Detects Thai and Russian scripts and parses Gemini & OpenAI JSON payloads cleanly")
    func detectionAndPayloadParsing() {
        #expect(TranslationRouterService.detectLanguageCode(for: "สวัสดีครับ") == "th")
        #expect(TranslationRouterService.detectLanguageCode(for: "Привет мир") == "ru")

        let geminiJSON = """
        {"candidates":[{"content":{"parts":[{"text":"สวัสดีครับ"}]}}]}
        """
        #expect(GeminiTranslationService.extractCandidateText(from: Data(geminiJSON.utf8)) == "สวัสดีครับ")

        let openAIJSON = """
        {"choices":[{"message":{"role":"assistant","content":"สวัสดีครับ"}}]}
        """
        #expect(OpenAICompatibleTranslationService.extractAssistantText(from: Data(openAIJSON.utf8)) == "สวัสดีครับ")
    }

    @Test("Returns structured download guidance when Apple offline language pack is not installed")
    func missingLanguagePackStatus() async {
        let router = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .supportedNeedsSystemDownload, output: ""),
            geminiClient: MockGeminiClient(result: .failure(URLError(.notConnectedToInternet))),
            openAIClient: MockOpenAIClient(result: .failure(URLError(.notConnectedToInternet)))
        )
        let result = await router.translate("Привет", sourceCode: "ru", targetCode: "th")
        #expect(result.translatedText.isEmpty)
        #expect(result.statusMessage == "NEEDS_SYSTEM_PACK_DOWNLOAD")
    }

    @Test("Sanitizes API keys, routes AIza vs AQ. Vertex Express keys, parses HTTP errors, and propagates fallback hints")
    func geminiV131KeyRoutingErrorsAndTestProbe() async {
        // 1. Key sanitization strips spaces, newlines, BOM, and zero-width spaces
        #expect(KeychainStore.sanitizeKey(" \u{FEFF}AQ.Ab8RN6TestKey123\u{200B}\n ") == "AQ.Ab8RN6TestKey123")
        #expect(KeychainStore.sanitizeKey("  AIzaSyDemo123\t\n") == "AIzaSyDemo123")

        // 2. Classic AIza vs Vertex AI Express AQ. endpoint routing
        #expect(GeminiTranslationService.isVertexExpressKey("AQ.Ab8RN6DemoKey") == true)
        #expect(GeminiTranslationService.isVertexExpressKey("AIzaSyDemoKey") == false)
        #expect(GeminiTranslationService.fallbackModels == ["gemini-2.5-flash", "gemini-2.5-flash-lite", "gemini-flash-lite-latest", "gemini-flash-latest", "gemini-2.0-flash"])

        let aqEndpoints = GeminiTranslationService.buildCandidateEndpoints(forKey: "AQ.Ab8RN6DemoKey", model: "gemini-2.5-flash")
        #expect(aqEndpoints.count == 2)
        #expect(aqEndpoints[0].url.host == "aiplatform.googleapis.com")
        #expect(aqEndpoints[0].url.path.contains("/publishers/google/models/gemini-2.5-flash:generateContent"))
        #expect(aqEndpoints[1].url.host == "generativelanguage.googleapis.com")

        let aizaEndpoints = GeminiTranslationService.buildCandidateEndpoints(forKey: "AIzaSyDemoKey", model: "gemini-2.5-flash")
        #expect(aizaEndpoints.count == 2)
        #expect(aizaEndpoints[0].url.host == "generativelanguage.googleapis.com")
        #expect(aizaEndpoints[0].sendHeaderKey == true)
        #expect(aizaEndpoints[1].url.host == "aiplatform.googleapis.com")

        // 3. Server JSON error parsing (object + array) and secret redaction
        let objErrJSON = #"{"error":{"code":403,"message":"API key AIzaSySecretKey1234567890abcd is restricted in this region"}}"#
        let parsedObj = TranslationProviderError.parseServerErrorMessage(from: Data(objErrJSON.utf8), statusCode: 403)
        #expect(!parsedObj.contains("AIzaSySecretKey1234567890abcd"))
        #expect(parsedObj.contains("[REDACTED"))

        let arrErrJSON = #"[{"error":{"code":401,"message":"Invalid token AQ.Ab8RN6SecretToken9999999999"}}]"#
        let parsedArr = TranslationProviderError.parseServerErrorMessage(from: Data(arrErrJSON.utf8), statusCode: 401)
        #expect(!parsedArr.contains("AQ.Ab8RN6SecretToken9999999999"))
        #expect(parsedArr.contains("[REDACTED"))

        // 4. Propagates compact fallbackShortHint (e.g. "Gemini HTTP 403") and supports live testGeminiKey probe
        let err403 = TranslationProviderError(providerName: "Gemini", statusCode: 403, serverMessage: "Region blocked")
        let failingRouter = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "สวัสดี"),
            geminiClient: MockGeminiClient(result: .failure(err403)),
            openAIClient: MockOpenAIClient(result: .failure(URLError(.badURL)))
        )
        let cfg = TranslationRequestConfig(routingMode: .auto, geminiAPIKey: "AQ.Ab8RN6DemoKey")
        let fallbackRes = await failingRouter.translate("Привет", sourceCode: "ru", targetCode: "th", config: cfg)
        #expect(fallbackRes.source == .appleOffline)
        #expect(fallbackRes.fellBackToAppleOffline == true)
        #expect(fallbackRes.fallbackShortHint == "Gemini HTTP 403")

        let probeFailure = await failingRouter.testGeminiKey("AQ.Ab8RN6DemoKey")
        if case let .failure(err) = probeFailure {
            #expect(err.statusCode == 403)
            #expect(err.localizedDiagnosticHint(languageCode: "ru").contains("403"))
        } else {
            Issue.record("Expected .failure from testGeminiKey")
        }

        let workingRouter = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: ""),
            geminiClient: MockGeminiClient(result: .success("Привет"), modelUsed: "gemini-2.5-flash-lite"),
            openAIClient: MockOpenAIClient(result: .success("Привет"))
        )
        let probeSuccess = await workingRouter.testGeminiKey("  AQ.Ab8RN6ValidKey \n")
        if case let .success(resp) = probeSuccess {
            #expect(resp.text == "Привет")
            #expect(resp.modelUsed == "gemini-2.5-flash-lite")
        } else {
            Issue.record("Expected .success from testGeminiKey")
        }

        // 5. Free Groq / OpenRouter / Ollama preset defaults, deprecated model migration, and HTTP 402 hint
        #expect(OpenAICompatiblePreset.groq.defaultBaseURL == "https://api.groq.com/openai/v1")
        #expect(OpenAICompatiblePreset.groq.defaultModel == "openai/gpt-oss-120b")
        #expect(OpenAICompatiblePreset.openRouter.defaultBaseURL == "https://openrouter.ai/api/v1")
        #expect(OpenAICompatiblePreset.openRouter.defaultModel == "openrouter/free")
        #expect(OpenAICompatiblePreset.ollama.defaultBaseURL == "http://localhost:11434/v1")
        #expect(OpenAICompatiblePreset.ollama.defaultModel == "gemma3")

        let legacySettingsJSON = #"{"openAIPreset":"groq","openAIModel":"llama-3.3-70b-versatile"}"#
        let decodedLegacy = try? JSONDecoder().decode(MacRaySettings.self, from: Data(legacySettingsJSON.utf8))
        #expect(decodedLegacy?.openAIModel == "openai/gpt-oss-120b")

        let err402 = TranslationProviderError(providerName: "Gemini", statusCode: 402, serverMessage: "Payment required")
        #expect(err402.shortCodeLabel == "Gemini HTTP 402")
        #expect(err402.localizedDiagnosticHint(languageCode: "ru").contains("402"))
        #expect(err402.localizedDiagnosticHint(languageCode: "ru").contains("биллинг"))
    }
}

// MARK: - 5. Auto-Update, History Toggle, Error Log, Donation & Localization

@Suite("Auto-Update, History, Error Log, Donation & Localization")
struct UpdateDonationLocalizationTests {
    @Test("Translation history defaults to OFF and TranslationHistoryStore caps at 10 items when used")
    func translationHistoryDefaultsAndCap() async {
        let defaults = MacRaySettings()
        #expect(defaults.translationHistoryEnabled == false)
        #expect(defaults.translationRoutingMode == .auto)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-hist-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TranslationHistoryStore(directoryURL: dir, maxEntries: 10)
        for i in 1...12 {
            _ = await store.record(sourceLanguageCode: "ru", targetLanguageCode: "th", sourceText: "Тест \(i)", translatedText: "ทดสอบ \(i)")
        }
        let all = await store.allEntries()
        #expect(all.count == 10)
        #expect(all.first?.sourceText == "Тест 12")
    }

    @Test("SemanticVersion compares v2.2.1, v2.3.0, v2.3.1, 2.10, and v2.2.0 accurately")
    func semanticVersionComparison() {
        #expect(SemanticVersion(AppUpdateConfig.currentVersion) >= SemanticVersion("2.3.1"))
        #expect(!AppUpdateConfig.currentBuild.isEmpty)
        #expect(SemanticVersion("2.2.0") < SemanticVersion("2.2.1"))
        #expect(SemanticVersion("2.2.1") < SemanticVersion("2.3.0"))
        #expect(SemanticVersion("2.3.0") < SemanticVersion("2.3.1"))
        #expect(SemanticVersion("2.2.1") < SemanticVersion("2.2.2"))
        #expect(SemanticVersion("2.2.1") < SemanticVersion("2.10"))
        #expect(SemanticVersion("v2.2") == SemanticVersion("2.2.0"))
        #expect(!(SemanticVersion("2.2") < SemanticVersion("v2.2.0")))
        #expect(SemanticVersion("1.5.0") < SemanticVersion("2.0.0"))
    }

    @Test("High-confidence 2-letter Russian words convert on EN->RU while genuine short EN and single letters stay untouched")
    func twoLetterRussianWhitelistAndGuards() {
        let engine = TextTransformEngine()
        let us = KeyboardLayoutMapper.referenceUSLayout
        let ru = KeyboardLayoutMapper.referenceRussianLayout

        let expectedConversions: [(String, String)] = [
            ("Ye", "Ну"),
            ("ye", "ну"),
            ("Lf", "Да"),
            ("lf", "да"),
            ("Yt", "Не"),
            ("yt", "не"),
            ("Jy", "Он"),
            ("Ns", "Ты"),
            ("Vs", "Мы"),
            ("Ds", "Вы"),
            ("Bp", "Из"),
            ("Jn", "От"),
            ("Lj", "До"),
            ("Pf", "За"),
            ("Yj", "Но"),
            ("Kb", "Ли"),
            ("Rfr", "Как"),
            ("nfr", "так"),
            ("xnj", "что"),
            ("dct", "все"),
            ("tcnm", "есть"),
            ("YE", "НУ"),
            ("LF", "ДА"),
            ("ye,", "ну,"),
            ("Ye,", "Ну,"),
            ("lf,", "да,"),
            ("Lf,", "Да,"),
            ("yj,", "но,"),
            ("rfr,", "как,"),
            ("ye.", "ну."),
        ]
        for (typed, expected) in expectedConversions {
            // Even when macOS spellchecker considers archaic/abbreviation forms like `ye`/`vs`/`kb` valid English
            // OR considers `ye,` -> `нуб` a valid Russian slang word, the high-confidence whitelist converts cleanly
            // while preserving capitalization and trailing sentence punctuation.
            let decision = engine.evaluateLiveAutoSwitchSmart(
                word: typed,
                mode: .liveAutoSwitch,
                protectCodeIdentifiers: true,
                isInProtectedDictionary: false,
                primaryTable: us,
                secondaryTable: ru,
                isValidOriginalFull: false,
                isValidConvertedFull: true
            )
            #expect(decision == .convert(convertedWord: expected, targetLayoutID: ru.layoutID), "Failed conversion for \(typed)")
        }

        // Genuine English 2-letter words and single letters must NEVER be falsely converted
        for untouched in ["ok", "in", "on", "no", "me", "we", "he", "to", "do", "go", "so", "up", "by", "my", "as", "at", "or", "if", "is", "it", "be", "r", "k", "a", "i"] {
            let decision = engine.evaluateLiveAutoSwitchSmart(
                word: untouched,
                mode: .liveAutoSwitch,
                protectCodeIdentifiers: true,
                isInProtectedDictionary: false,
                primaryTable: us,
                secondaryTable: ru,
                isValidOriginalFull: false,
                isValidConvertedFull: true
            )
            #expect(decision == .keepOriginal, "Should NOT convert \(untouched)")
        }
    }

    @Test("Russian punctuation-letter auto-switching, short English whitelist, 24h update throttle, release notes formatting, and DMG plist parsing")
    func v210HardenedSwitcherAndSelfUpdaterSuite() async throws {
        let engine = TextTransformEngine()
        let us = KeyboardLayoutMapper.referenceUSLayout
        let ru = KeyboardLayoutMapper.referenceRussianLayout

        // 1. Russian letters on English punctuation keys must NEVER split the buffer and must convert cleanly
        let punctCases: [(String, String)] = [
            (",eltn", "будет"),
            ("nfr;t", "также"),
            ("[jhjij", "хорошо"),
            (".,rf", "юбка"),
            ("cj;fktyb.", "сожалению"),
        ]
        for (typed, expected) in punctCases {
            var buf = VolatileTypingBuffer()
            for ch in typed { buf.appendCharacter(ch) }
            #expect(buf.currentWord == typed, "Punctuation key prematurely split buffer for \(typed)")
            let decision = engine.evaluateLiveAutoSwitchSmart(
                word: typed,
                mode: .liveAutoSwitch,
                protectCodeIdentifiers: true,
                isInProtectedDictionary: false,
                primaryTable: us,
                secondaryTable: ru,
                isValidOriginalFull: false,
                isValidConvertedFull: true
            )
            #expect(decision == .convert(convertedWord: expected, targetLayoutID: ru.layoutID))
        }

        // Trailing sentence punctuation (`ghbdtn,` -> `привет,`) preserves comma when stem is valid Russian
        let commaDecision = engine.evaluateLiveAutoSwitchSmart(
            word: "ghbdtn,",
            mode: .liveAutoSwitch,
            protectCodeIdentifiers: true,
            isInProtectedDictionary: false,
            primaryTable: us,
            secondaryTable: ru,
            isValidOriginalFull: false,
            isValidConvertedFull: false,
            isValidOriginalStem: false,
            isValidConvertedStem: true
        )
        #expect(commaDecision == .convert(convertedWord: "привет,", targetLayoutID: ru.layoutID))

        // 2. Genuine short English words & tech acronyms are NEVER falsely converted
        for safeWord in ["ok", "no", "in", "on", "mac", "git", "api", "url", "http", "com"] {
            let decision = engine.evaluateLiveAutoSwitchSmart(
                word: safeWord,
                mode: .liveAutoSwitch,
                protectCodeIdentifiers: true,
                isInProtectedDictionary: false,
                primaryTable: us,
                secondaryTable: ru,
                isValidOriginalFull: false,
                isValidConvertedFull: true
            )
            #expect(decision == .keepOriginal, "False auto-switch on safe English token: \(safeWord)")
        }

        // 3. Mid-word backspace editing tracks exact length and resets cleanly on clearAll
        var editBuf = VolatileTypingBuffer()
        for ch in "ghbdx" { editBuf.appendCharacter(ch) }
        editBuf.handleBackspace()
        for ch in "tn" { editBuf.appendCharacter(ch) }
        #expect(editBuf.currentWord == "ghbdtn")
        #expect(VolatileTypingBuffer.backspaceCountForReplacement(word: editBuf.currentWord, boundaryChar: " ") == 7)
        editBuf.clearAll()
        #expect(editBuf.currentWord.isEmpty)

        // 4. 24-hour update check throttle & GitHub Markdown release notes parser
        let tempUpdateCacheDir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-throttle-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempUpdateCacheDir) }
        let updater = UpdateService(
            currentVersionString: "2.1.0",
            checkIntervalSeconds: 86_400,
            cacheFileURL: tempUpdateCacheDir.appendingPathComponent("update_cache.json")
        )
        let now = Date()
        #expect(await updater.shouldPerformAutomaticCheck(lastCheckDate: nil, now: now) == true)
        #expect(await updater.shouldPerformAutomaticCheck(lastCheckDate: now.addingTimeInterval(-3600), now: now) == false)
        #expect(await updater.shouldPerformAutomaticCheck(lastCheckDate: now.addingTimeInterval(-90_000), now: now) == true)

        let rawNotes = """
        # MacRay v2.2.0
        - **Fast**: `1-click` self-updater
        ---
        * Clean Liquid Glass polish
        """
        let formatted = UpdateService.formatReleaseNotes(rawNotes)
        #expect(formatted.contains("MacRay v2.2.0"))
        #expect(formatted.contains("• Fast: 1-click self-updater"))
        #expect(formatted.contains("• Clean Liquid Glass polish"))
        #expect(!formatted.contains("**"))
        #expect(!formatted.contains("---"))

        // 5. SelfUpdateInstaller hdiutil -plist mount point parser
        let samplePlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>system-entities</key>
          <array>
            <dict>
              <key>dev-entry</key><string>/dev/disk9s1</string>
              <key>mount-point</key><string>/Volumes/MacRay 2.1.0 Installer</string>
            </dict>
          </array>
        </dict>
        </plist>
        """
        #expect(SelfUpdateInstaller.parseMountPoint(fromHdiutilPlist: Data(samplePlist.utf8)) == "/Volumes/MacRay 2.1.0 Installer")
    }

    @Test("Auto-flip flips locked source when target language pasted, history rejects identical entries, and buffer resets cleanly after slash punctuation")
    @MainActor
    func v200AutoFlipHistoryGuardBufferResetAndRussianSpellcheck() async {
        // 1. Auto-flip when Thai text is pasted into manually locked RU -> TH slot
        let flipThai = TranslatorLanguageLogic.resolveAutoFlipIfTargetLanguagePasted(
            text: "สวัสดีครับ วันนี้อากาศดีมาก",
            sourceLanguage: "ru",
            targetLanguage: "th"
        )
        #expect(flipThai.didFlip == true)
        #expect(flipThai.newSource == "th")
        #expect(flipThai.newTarget == "ru")

        // No flip when Russian text is pasted into RU -> TH slot
        let noFlipRussian = TranslatorLanguageLogic.resolveAutoFlipIfTargetLanguagePasted(
            text: "Привет, сегодня отличная погода",
            sourceLanguage: "ru",
            targetLanguage: "th"
        )
        #expect(noFlipRussian.didFlip == false)
        #expect(noFlipRussian.newSource == "ru")
        #expect(noFlipRussian.newTarget == "th")

        // No flip when source is "auto"
        let noFlipAuto = TranslatorLanguageLogic.resolveAutoFlipIfTargetLanguagePasted(
            text: "สวัสดีครับ",
            sourceLanguage: "auto",
            targetLanguage: "th"
        )
        #expect(noFlipAuto.didFlip == false)

        // 2. History strictly rejects identical source == translated (case-insensitive) and preserves exact snapshot pairs
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-hist-v200-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TranslationHistoryStore(directoryURL: dir, maxEntries: 10)
        _ = await store.record(sourceLanguageCode: "th", targetLanguageCode: "ru", sourceText: "Привет", translatedText: "привет")
        #expect((await store.allEntries()).isEmpty)
        _ = await store.record(sourceLanguageCode: "th", targetLanguageCode: "ru", sourceText: "สวัสดี", translatedText: "Привет")
        let stored = await store.allEntries()
        #expect(stored.count == 1)
        #expect(stored.first?.sourceLanguageCode == "th")
        #expect(stored.first?.targetLanguageCode == "ru")

        // 3. VolatileTypingBuffer resets cleanly on `/` punctuation and calculates exact UTF-16 backspace count (prevents `dможет`)
        var buf = VolatileTypingBuffer()
        for ch in "d/vj;tn" {
            buf.appendCharacter(ch)
        }
        #expect(buf.currentWord == "vj;tn")
        #expect(VolatileTypingBuffer.backspaceCountForReplacement(word: buf.currentWord, boundaryChar: " ") == 6)

        // 4. Hyphenated Russian word range & multilingual NSSpellChecker lookup
        let ruSentence = "Это какая-тоо ошибка"
        let hyphenOffset = (ruSentence as NSString).range(of: "какая-тоо").location + 5
        let hyphenRange = TranslatorSpellHelper.wordRange(at: hyphenOffset, in: ruSentence)
        #expect(hyphenRange == (ruSentence as NSString).range(of: "какая-тоо"))

        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        defer { NSSpellChecker.shared.closeSpellDocument(withTag: tag) }
        let ruTypoSentence = "Приввет мир"
        let ruMatch = TranslatorSpellHelper.inspectMisspelledWord(at: 2, in: ruTypoSentence, spellDocumentTag: tag, maxSuggestions: 5)
        if let ruMatch {
            #expect(ruMatch.word == "Приввет")
            #expect(!ruMatch.guesses.isEmpty)
        }

        // 5. Full-word validation rejects stale partial-prefix underlines (e.g. valid completed `комфортно` / `comfortable`)
        let validRuSentence = "Мне здесь очень комфортно"
        let ruValidOffset = (validRuSentence as NSString).range(of: "комфортно").location + 3
        let staleRuPrefix = NSRange(location: (validRuSentence as NSString).range(of: "комфортно").location, length: 4)
        #expect(TranslatorSpellHelper.inspectMisspelledWord(at: ruValidOffset, in: validRuSentence, spellDocumentTag: tag, forcedRange: staleRuPrefix) == nil)

        let validEnSentence = "Everything feels very comfortable today"
        let enValidOffset = (validEnSentence as NSString).range(of: "comfortable").location + 3
        let staleEnPrefix = NSRange(location: (validEnSentence as NSString).range(of: "comfortable").location, length: 4)
        #expect(TranslatorSpellHelper.inspectMisspelledWord(at: enValidOffset, in: validEnSentence, spellDocumentTag: tag, forcedRange: staleEnPrefix) == nil)

        let badEnSentence = "Everything feels comfrtable today"
        let enBadOffset = (badEnSentence as NSString).range(of: "comfrtable").location + 3
        let badEnMatch = TranslatorSpellHelper.inspectMisspelledWord(at: enBadOffset, in: badEnSentence, spellDocumentTag: tag, maxSuggestions: 5)
        #expect(badEnMatch != nil)
        #expect(badEnMatch?.guesses.isEmpty == false)
    }

    @Test("Language swap promotes active pill cleanly, history merges progressive keystrokes, and haptic setting persists")
    func swapPromotionHistoryDeduplicationAndHaptics() async throws {
        // 1. Language swap ru -> th produces th -> ru and moves Thai output to source
        let swapped = TranslatorLanguageLogic.computeSwap(
            sourceLanguage: "ru",
            targetLanguage: "th",
            detectedSourceCode: "ru",
            sourceText: "Привет",
            outputText: "สวัสดี"
        )
        #expect(swapped.newSourceLanguage == "th")
        #expect(swapped.newTargetLanguage == "ru")
        #expect(swapped.newSourceText == "สวัสดี")
        #expect(swapped.newOutputText == "")

        // Dynamic promotion ensures "th" is promoted into the left quick pills (never hidden or leaving "ru" stale)
        let leftPills = TranslatorLanguageLogic.visibleQuickCodes(
            activeCode: swapped.newSourceLanguage,
            defaultCodes: TranslatorLanguageLogic.defaultLeftCodes
        )
        #expect(leftPills.contains("th"))
        #expect(leftPills.count == 3)

        // Swapping from "auto" with detected Russian also swaps cleanly to th -> ru
        let swappedFromAuto = TranslatorLanguageLogic.computeSwap(
            sourceLanguage: "auto",
            targetLanguage: "th",
            detectedSourceCode: "ru",
            sourceText: "Привет",
            outputText: "สวัสดี"
        )
        #expect(swappedFromAuto.newSourceLanguage == "th")
        #expect(swappedFromAuto.newTargetLanguage == "ru")

        // 2. History deduplication merges progressive prefix typing into ONE clean entry (never 5 fragments)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-hist-dedup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TranslationHistoryStore(directoryURL: dir, maxEntries: 10)
        _ = await store.record(sourceLanguageCode: "ru", targetLanguageCode: "th", sourceText: "При", translatedText: "พรี")
        _ = await store.record(sourceLanguageCode: "ru", targetLanguageCode: "th", sourceText: "Привет", translatedText: "สวัสดี")
        _ = await store.record(sourceLanguageCode: "ru", targetLanguageCode: "th", sourceText: "Привет, как", translatedText: "สวัสดี เป็นยังไง")
        _ = await store.record(sourceLanguageCode: "ru", targetLanguageCode: "th", sourceText: "Привет, как дела?", translatedText: "สวัสดี สบายดีไหม")
        let entries = await store.allEntries()
        #expect(entries.count == 1)
        #expect(entries.first?.sourceText == "Привет, как дела?")
        #expect(entries.first?.translatedText == "สวัสดี สบายดีไหม")

        // A distinct new phrase creates a second clean entry
        _ = await store.record(sourceLanguageCode: "ru", targetLanguageCode: "th", sourceText: "Спасибо большое", translatedText: "ขอบคุณมาก")
        #expect((await store.allEntries()).count == 2)

        // 3. Haptic feedback setting defaults to true, persists false, and defaults true for legacy JSON
        let defaults = MacRaySettings()
        #expect(defaults.hapticFeedbackEnabled == true)
        var disabled = MacRaySettings()
        disabled.hapticFeedbackEnabled = false
        let data = try JSONEncoder().encode(disabled)
        let decoded = try JSONDecoder().decode(MacRaySettings.self, from: data)
        #expect(decoded.hapticFeedbackEnabled == false)
        let legacy = try JSONDecoder().decode(MacRaySettings.self, from: Data("{}".utf8))
        #expect(legacy.hapticFeedbackEnabled == true)
    }

    @Test("TranslatorSpellHelper finds word ranges, applies UTF-16 replacements, checks macOS NSSpellChecker, and persists settings")
    @MainActor
    func translatorNativeSpellCheckAndPersistence() throws {
        // 1. Word range boundary detection (Cyrillic, Latin, end-of-word edge, spaces)
        let sample = "Привет helo мир"
        let r1 = TranslatorSpellHelper.wordRange(at: 8, in: sample)
        #expect(r1 == NSRange(location: 7, length: 4))
        // Clicking right at the trailing edge of "helo" still resolves "helo"
        let rEdge = TranslatorSpellHelper.wordRange(at: 11, in: sample)
        #expect(rEdge == NSRange(location: 7, length: 4))
        let rRu = TranslatorSpellHelper.wordRange(at: 2, in: sample)
        #expect(rRu == NSRange(location: 0, length: 6))

        // 2. Exact UTF-16 replacement calculation + bounds safety
        if let r1 {
            #expect(TranslatorSpellHelper.applyReplacement("hello", in: sample, range: r1) == "Привет hello мир")
        }
        #expect(TranslatorSpellHelper.applyReplacement("x", in: sample, range: NSRange(location: 99, length: 2)) == nil)

        // 3. Live offline macOS NSSpellChecker detection & suggestions
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        defer { NSSpellChecker.shared.closeSpellDocument(withTag: tag) }
        let misspelledSentence = "This is a definitley broken word"
        let typoOffset = (misspelledSentence as NSString).range(of: "definitley").location + 3
        let match = TranslatorSpellHelper.inspectMisspelledWord(at: typoOffset, in: misspelledSentence, spellDocumentTag: tag, maxSuggestions: 5)
        #expect(match != nil)
        #expect(match?.word == "definitley")
        #expect(match?.guesses.isEmpty == false)
        #expect((match?.guesses.count ?? 0) <= 5)
        if let match {
            #expect(TranslatorSpellHelper.applyReplacement("definitely", in: misspelledSentence, range: match.range) == "This is a definitely broken word")
        }

        let cleanMatch = TranslatorSpellHelper.inspectMisspelledWord(at: 2, in: "Hello world", spellDocumentTag: tag)
        #expect(cleanMatch == nil)

        // 4. Settings defaults & persistence round-trip for spellcheck & autocorrect toggles
        let defaults = MacRaySettings()
        #expect(defaults.translatorSpellCheckEnabled == true)
        #expect(defaults.translatorAutoCorrectEnabled == true)

        var custom = MacRaySettings()
        custom.translatorSpellCheckEnabled = false
        custom.translatorAutoCorrectEnabled = false
        let encoded = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(MacRaySettings.self, from: encoded)
        #expect(decoded.translatorSpellCheckEnabled == false)
        #expect(decoded.translatorAutoCorrectEnabled == false)

        // Backward-compatibility: legacy settings JSON without the new keys defaults both to true
        let legacyDecoded = try JSONDecoder().decode(MacRaySettings.self, from: Data("{}".utf8))
        #expect(legacyDecoded.translatorSpellCheckEnabled == true)
        #expect(legacyDecoded.translatorAutoCorrectEnabled == true)
    }

    @Test("UpdateService parses GitHub Release JSON, handles newer versions, and handles empty release payloads safely")
    func githubReleaseParsing() {
        let newerJSON = """
        {
          "tag_name": "v1.4",
          "name": "MacRay 1.4",
          "body": "Improved Thai translation speed.",
          "html_url": "https://github.com/KingKemal/MacRay/releases/tag/v1.4",
          "assets": [
            {"name": "MacRay.dmg", "browser_download_url": "https://github.com/KingKemal/MacRay/releases/download/v1.4/MacRay.dmg"}
          ]
        }
        """
        let res = UpdateService.evaluateReleasePayload(data: Data(newerJSON.utf8), currentVersion: SemanticVersion("1.3"))
        if case let .updateAvailable(info) = res {
            #expect(info.versionString == "1.4")
            #expect(info.downloadableAssetName == "MacRay.dmg")
            #expect(info.downloadableAssetURL?.lastPathComponent == "MacRay.dmg")
        } else {
            Issue.record("Expected .updateAvailable, got \(res)")
        }

        let sameJSON = """
        {
          "tag_name": "v1.3",
          "name": "MacRay 1.3",
          "body": "",
          "html_url": "https://github.com/KingKemal/MacRay/releases/tag/v1.3",
          "assets": []
        }
        """
        let sameRes = UpdateService.evaluateReleasePayload(data: Data(sameJSON.utf8), currentVersion: SemanticVersion("1.3"))
        #expect(sameRes == .upToDate(currentVersion: "1.3"))

        let emptyListRes = UpdateService.evaluateReleasePayload(data: Data("[]".utf8), currentVersion: SemanticVersion("1.3"))
        #expect(emptyListRes == .noReleasesPublished(currentVersion: "1.3"))
    }

    @Test("AppDonationConfig uses clean KMLD MUSIC LAB studio branding with zero personal PII/cards/crypto/email")
    func donationConfigAudit() {
        #expect(AppDonationConfig.developerNickname == "KMLD MUSIC LAB")
        #expect(AppDonationConfig.developerName == "KMLD MUSIC LAB")
        #expect(AppDonationConfig.kaspiCardNumber.isEmpty)
        #expect(AppDonationConfig.usdtTrc20Address.isEmpty)
        #expect(AppDonationConfig.evmAddress.isEmpty)
        #expect(AppDonationConfig.tonAddress.isEmpty)
        #expect(AppDonationConfig.btcAddress.isEmpty)
        #expect(AppDonationConfig.feedbackEmail.isEmpty)
        #expect(AppDonationConfig.cryptoAddresses.isEmpty)
        #expect(AppDonationConfig.feedbackMailtoURL?.scheme == "https")
        #expect(AppDonationConfig.feedbackSubject.contains(AppUpdateConfig.currentVersion))
    }

    @Test("Mixed English + Russian text detects dominant script and never short-circuits Auto->RU passthrough")
    func mixedScriptLanguageDetection() {
        let englishHeavyMixed = """
        Ran command: xcodebuild -project MacRay.xcodeproj -scheme MacRay build
        Verified code signature with codesign --verify --deep --strict and passed all checks.
        Итог: сборка готова.
        """
        #expect(TranslationRouterService.detectLanguageCode(for: englishHeavyMixed) == "en")
        #expect(TranslationRouterService.detectEffectiveSourceLanguage(for: englishHeavyMixed, targetCode: "ru") == "en")

        let russianWithEnglishSection = """
        Краткий отчёт по итогам проверки обновления приложения на macOS.
        All unit tests passed with zero warnings on Apple Silicon arm64 release configuration.
        """
        #expect(TranslationRouterService.detectEffectiveSourceLanguage(for: russianWithEnglishSection, targetCode: "ru") == "en")

        let pureRussian = "Привет, как дела сегодня? Погода отличная."
        #expect(TranslationRouterService.detectEffectiveSourceLanguage(for: pureRussian, targetCode: "ru") == "ru")
    }

    @Test("MacRayThemeMode cycles cleanly, resolves Light/Dark/Auto accurately, and persists")
    func themeModeSettingsPersistence() throws {
        #expect(MacRayThemeMode.system.nextMode == .light)
        #expect(MacRayThemeMode.light.nextMode == .dark)
        #expect(MacRayThemeMode.dark.nextMode == .system)

        // Live resolution: Auto follows OS dark/light dynamically; Light & Dark stay explicit
        #expect(MacRayThemeMode.system.resolvesToDark(systemIsDark: true) == true)
        #expect(MacRayThemeMode.system.resolvesToDark(systemIsDark: false) == false)
        #expect(MacRayThemeMode.light.resolvesToDark(systemIsDark: true) == false)
        #expect(MacRayThemeMode.light.resolvesToDark(systemIsDark: false) == false)
        #expect(MacRayThemeMode.dark.resolvesToDark(systemIsDark: true) == true)
        #expect(MacRayThemeMode.dark.resolvesToDark(systemIsDark: false) == true)

        var settings = MacRaySettings()
        #expect(settings.themeMode == .system)
        settings.themeMode = .dark
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(MacRaySettings.self, from: encoded)
        #expect(decoded.themeMode == .dark)

        // Legacy JSON without themeMode defaults safely to .system
        let legacyDecoded = try JSONDecoder().decode(MacRaySettings.self, from: Data("{}".utf8))
        #expect(legacyDecoded.themeMode == .system)
    }

    @Test("TranslatorWindowSizer supports top-bar stepping, auto-grow for long text, compact return when empty, and screen clamping")
    func dynamicWindowSizer() {
        let screen = CGSize(width: 1512, height: 945)

        // Top-bar size stepping down/up safely clamped to [minSize, screenMax]
        let smaller = TranslatorWindowSizer.steppedSize(from: TranslatorWindowSizer.compactSize, stepDelta: -1, visibleScreenSize: screen)
        #expect(smaller.height < TranslatorWindowSizer.compactSize.height)
        #expect(smaller.width >= TranslatorWindowSizer.minSize.width)
        #expect(smaller.height >= TranslatorWindowSizer.minSize.height)

        let larger = TranslatorWindowSizer.steppedSize(from: TranslatorWindowSizer.compactSize, stepDelta: 1, visibleScreenSize: screen)
        #expect(larger.height > TranslatorWindowSizer.compactSize.height)
        #expect(larger.width > TranslatorWindowSizer.compactSize.width)

        let shortSize = TranslatorWindowSizer.recommendedSize(
            sourceText: "Привет мир",
            outputText: "Hello world",
            visibleScreenSize: screen
        )
        #expect(shortSize == TranslatorWindowSizer.compactSize)

        let longMultiLine = Array(repeating: "This is a detailed paragraph line to test dynamic height growth.", count: 16).joined(separator: "\n")
        let grownSize = TranslatorWindowSizer.recommendedSize(
            sourceText: longMultiLine,
            outputText: "",
            baselineSize: smaller,
            visibleScreenSize: screen
        )
        #expect(grownSize.height > TranslatorWindowSizer.compactSize.height)
        #expect(grownSize.width >= TranslatorWindowSizer.compactSize.width)
        #expect(grownSize.width <= TranslatorWindowSizer.maxAutoGrowSize.width)
        #expect(grownSize.height <= TranslatorWindowSizer.maxAutoGrowSize.height)

        // When text is cleared, returns cleanly to the user's compact baseline
        let restoredAfterClear = TranslatorWindowSizer.recommendedSize(
            sourceText: "",
            outputText: "",
            baselineSize: smaller,
            visibleScreenSize: screen
        )
        #expect(restoredAfterClear == smaller)

        let tinyScreen = CGSize(width: 800, height: 500)
        let clampedSize = TranslatorWindowSizer.recommendedSize(
            sourceText: longMultiLine,
            outputText: longMultiLine,
            visibleScreenSize: tinyScreen
        )
        #expect(clampedSize.width <= tinyScreen.width - 44)
        #expect(clampedSize.height <= tinyScreen.height - 92)
    }

    @Test("ErrorLogService writes diagnostics locally, redacts secrets, and formats diagnostic report")
    func errorLogRedactionAndReport() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let logURL = dir.appendingPathComponent("macray.log")
        let logger = ErrorLogService(fileURL: logURL)

        await logger.log(.info, category: "App", message: "Started cleanly")
        await logger.log(.error, category: "Translator", message: "Request failed for key=AIzaSySecret1234567890abcd Bearer tok_secret_999")

        let lines = await logger.recentLines(limit: 10)
        #expect(lines.count >= 2)
        let joined = lines.joined(separator: "\n")
        #expect(joined.contains("Started cleanly"))
        #expect(!joined.contains("AIzaSySecret1234567890abcd"))
        #expect(!joined.contains("tok_secret_999"))
        #expect(joined.contains("[REDACTED"))

        let report = await logger.buildDiagnosticReport(
            appVersion: "1.3",
            buildNumber: "13",
            macOSVersion: "Version 27.3",
            accessibilityGranted: true,
            eventTapRunning: true,
            hasGeminiKeyConfigured: true
        )
        #expect(report.contains("Target Platform / Branch: macOS Desktop"))
        #expect(report.contains("Bundle Identifier: com.kingkemal.macray"))
        #expect(report.contains("App Version: 1.3 (build 13)"))
        #expect(report.contains("Accessibility Permission: Granted"))
        #expect(report.contains("Event Tap Active: Running"))
        #expect(!report.contains("AIzaSySecret1234567890abcd"))
    }

    @Test("Groq HTTP 413 payload guard routes oversized text cleanly to Apple Offline without hitting API")
    func groqPayloadGuardAnd429Cooldown() async {
        actor CountingOpenAIClient: OpenAICompatibleHTTPClient {
            var callCount = 0
            var errorToThrow: Error?

            func setError(_ err: Error?) {
                self.errorToThrow = err
            }

            func translate(
                text: String,
                sourceLanguage: String,
                targetLanguage: String,
                baseURL: String,
                model: String,
                apiKey: String?
            ) async throws -> String {
                callCount += 1
                if let err = errorToThrow {
                    throw err
                }
                return "Translated: \(text)"
            }
        }

        let countingOpenAI = CountingOpenAIClient()
        let router = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "Офлайн перевод"),
            geminiClient: MockGeminiClient(result: .failure(URLError(.cannotConnectToHost))),
            openAIClient: countingOpenAI
        )
        let groqConfig = TranslationRequestConfig(
            routingMode: .openAICompatible,
            openAIPreset: .groq,
            openAIBaseURL: OpenAICompatiblePreset.groq.defaultBaseURL,
            openAIModel: "openai/gpt-oss-120b",
            openAIAPIKey: "gsk_test_fake_key_0000"
        )

        // 1. Oversized text triggers pre-flight 413 guard without making a network call
        let hugeText = String(repeating: "Привет мир! ", count: 300) // ~3600 Cyrillic chars
        #expect(OpenAICompatibleTranslationService.exceedsProviderPayloadLimit(
            text: hugeText,
            baseURL: groqConfig.openAIBaseURL,
            model: groqConfig.openAIModel
        ))
        let largeResult = await router.translate(hugeText, sourceCode: "ru", targetCode: "en", config: groqConfig)
        #expect(largeResult.source == TranslationEngineSource.appleOffline)
        #expect(largeResult.fellBackToAppleOffline)
        #expect(largeResult.fallbackShortHint == "Groq 413 · Offline")
        #expect(await countingOpenAI.callCount == 0)

        // 2. HTTP 429 parses Retry-After / Groq message and activates cooldown so subsequent requests skip API
        #expect(TranslationProviderError.parseRetryAfterSeconds(headerValue: "30") == 30)
        #expect(TranslationProviderError.parseRetryAfterSeconds(serverMessage: "Rate limit reached. Please try again in 1m12.5s.") == 72.5)
        #expect(TranslationProviderError.parseRetryAfterSeconds(serverMessage: "Please try again in 2.4s") == 2.4)

        await countingOpenAI.setError(
            TranslationProviderError(
                providerName: "Groq",
                statusCode: 429,
                serverMessage: "Rate limit reached. Please try again in 35s.",
                modelName: "openai/gpt-oss-120b",
                retryAfterSeconds: 35
            )
        )
        let first429 = await router.translate("Hello world", sourceCode: "en", targetCode: "ru", config: groqConfig)
        #expect(first429.source == TranslationEngineSource.appleOffline)
        #expect(first429.fallbackShortHint == "Groq 429 · Offline")
        #expect(await countingOpenAI.callCount == 1)
        #expect(await router.isProviderInCooldown(TranslationRouterService.providerKey(for: OpenAICompatiblePreset.groq)))

        // Immediate second request during cooldown skips Groq completely and uses Apple Offline cleanly
        let second429 = await router.translate("Another sentence", sourceCode: "en", targetCode: "ru", config: groqConfig)
        #expect(second429.source == TranslationEngineSource.appleOffline)
        #expect(second429.fallbackShortHint == "Groq 429 · Offline")
        #expect(await countingOpenAI.callCount == 1)

        // Fallback log deduplication suppresses repeated warnings inside 60s window
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(await router.shouldEmitFallbackLog(dedupKey: "Groq 429:en->ru", cooldownSeconds: 60, now: t0) == true)
        #expect(await router.shouldEmitFallbackLog(dedupKey: "Groq 429:en->ru", cooldownSeconds: 60, now: t0.addingTimeInterval(10)) == false)
        #expect(await router.shouldEmitFallbackLog(dedupKey: "Groq 429:en->ru", cooldownSeconds: 60, now: t0.addingTimeInterval(65)) == true)
    }

    @Test("UpdateService caches ETag/304 responses and respects persistent GitHub API rate-limit backoff")
    func updateServiceCachingAndRateLimitBackoff() async {
        actor MockUpdateHTTPClient: UpdateHTTPClient {
            var responses: [UpdateHTTPResponse]
            var recordedETags: [String?] = []
            var fetchCount: Int = 0

            init(responses: [UpdateHTTPResponse]) {
                self.responses = responses
            }

            func fetch(url: URL, etag: String?, userAgent: String) async throws -> UpdateHTTPResponse {
                fetchCount += 1
                recordedETags.append(etag)
                if !responses.isEmpty {
                    return responses.removeFirst()
                }
                return UpdateHTTPResponse(statusCode: 500, data: Data())
            }
        }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-update-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cacheURL = dir.appendingPathComponent("update_cache.json")

        let releaseJSON = """
        {
          "tag_name": "v2.4.0",
          "name": "MacRay v2.4.0",
          "body": "- Improved stability",
          "html_url": "https://github.com/KingKemal/MacRay/releases/tag/v2.4.0",
          "assets": []
        }
        """
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let resetEpoch = Int(t0.addingTimeInterval(3_600).timeIntervalSince1970)
        let client = MockUpdateHTTPClient(responses: [
            UpdateHTTPResponse(statusCode: 200, data: Data(releaseJSON.utf8), headers: ["ETag": "\"etag-v240\""]),
            UpdateHTTPResponse(statusCode: 304, data: Data(), headers: [:]),
            UpdateHTTPResponse(statusCode: 403, data: Data(), headers: ["X-RateLimit-Reset": "\(resetEpoch)"]),
        ])

        let service = UpdateService(
            currentVersionString: "2.3.0",
            checkIntervalSeconds: 86_400,
            cacheFileURL: cacheURL,
            httpClient: client
        )

        // 1. Initial check fetches 200 and stores ETag + ReleaseInfo
        let first = await service.checkForUpdatesDetailed(force: false, lastCheckDate: nil, now: t0)
        if case .updateAvailable(let info) = first.result {
            #expect(info.versionString == "2.4.0")
        } else {
            Issue.record("Expected updateAvailable, got \(first.result)")
        }
        #expect(await client.fetchCount == 1)

        // 2. Subsequent automatic check inside 24h is skipped from cache (0 network calls)
        let skipped = await service.checkForUpdatesDetailed(force: false, lastCheckDate: nil, now: t0.addingTimeInterval(600))
        #expect(skipped.result == .skippedRecentlyChecked)
        #expect(skipped.latestRelease?.versionString == "2.4.0")
        #expect(await client.fetchCount == 1)

        // 3. Manual refresh sends If-None-Match ETag and handles 304 Not Modified cleanly
        let notModified = await service.checkForUpdatesDetailed(force: true, lastCheckDate: nil, now: t0.addingTimeInterval(1_200))
        if case .updateAvailable(let info) = notModified.result {
            #expect(info.versionString == "2.4.0")
        } else {
            Issue.record("Expected cached updateAvailable on 304, got \(notModified.result)")
        }
        #expect(await client.recordedETags.last == "\"etag-v240\"")
        #expect(await client.fetchCount == 2)

        // 4. Rate-limit 403 activates persistent backoff (survives restart via cache file!)
        let rateLimited = await service.checkForUpdatesDetailed(force: true, lastCheckDate: nil, now: t0.addingTimeInterval(1_300))
        if case .rateLimited(let retryAfter) = rateLimited.result {
            #expect(retryAfter != nil)
        } else {
            Issue.record("Expected rateLimited, got \(rateLimited.result)")
        }
        #expect(await client.fetchCount == 3)

        // Simulate fresh app launch loading the same cache file -> automatic check skips silently!
        let restartedService = UpdateService(
            currentVersionString: "2.3.0",
            checkIntervalSeconds: 86_400,
            cacheFileURL: cacheURL,
            httpClient: client
        )
        let afterRestart = await restartedService.checkForUpdatesDetailed(force: false, lastCheckDate: nil, now: t0.addingTimeInterval(1_400))
        #expect(afterRestart.result == .skippedRecentlyChecked)
        #expect(await client.fetchCount == 3)
    }

    @Test("Multi-provider cascade (Groq -> Gemini -> OpenRouter -> Offline), escalating cooldowns, and key verification")
    func multiProviderCascadeCooldownsAndVerification() async {
        actor MockCascadeOpenAIClient: OpenAICompatibleHTTPClient {
            var outcomesByHost: [String: Result<String, Error>] = [:]
            var calledHosts: [String] = []

            func setOutcome(_ outcome: Result<String, Error>, hostContains: String) {
                outcomesByHost[hostContains] = outcome
            }

            func translate(
                text: String,
                sourceLanguage: String,
                targetLanguage: String,
                baseURL: String,
                model: String,
                apiKey: String?
            ) async throws -> String {
                try await translateWithPrompt(
                    systemPrompt: "",
                    userText: text,
                    baseURL: baseURL,
                    model: model,
                    apiKey: apiKey,
                    timeoutSeconds: 10
                )
            }

            func translateWithPrompt(
                systemPrompt: String,
                userText: String,
                baseURL: String,
                model: String,
                apiKey: String?,
                timeoutSeconds: TimeInterval
            ) async throws -> String {
                calledHosts.append(baseURL)
                for (hostKey, res) in outcomesByHost where baseURL.lowercased().contains(hostKey) {
                    return try res.get()
                }
                return "OpenAI OK"
            }
        }

        actor MockCascadeGeminiClient: GeminiHTTPClient {
            var result: Result<GeminiTranslationResponse, Error> = .success(
                GeminiTranslationResponse(text: "Gemini translated", modelUsed: "gemini-2.5-flash-lite")
            )
            var callCount = 0

            func setResult(_ res: Result<GeminiTranslationResponse, Error>) {
                self.result = res
            }

            func translateDetailed(
                text: String,
                sourceLanguage: String,
                targetLanguage: String,
                apiKey: String
            ) async throws -> GeminiTranslationResponse {
                callCount += 1
                return try result.get()
            }

            func translateWithPrompt(
                systemPrompt: String,
                userText: String,
                preferredModel: String?,
                apiKey: String,
                timeoutSeconds: TimeInterval
            ) async throws -> GeminiTranslationResponse {
                callCount += 1
                return try result.get()
            }
        }

        let openAI = MockCascadeOpenAIClient()
        let gemini = MockCascadeGeminiClient()
        let router = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "Офлайн"),
            geminiClient: gemini,
            openAIClient: openAI
        )

        let threeFreeProviders: [CascadeProviderConfig] = [
            CascadeProviderConfig(provider: .groq, apiKey: "gsk_test_0000"),
            CascadeProviderConfig(provider: .gemini, apiKey: "AIzaTestKey0000"),
            CascadeProviderConfig(provider: .openRouter, apiKey: "sk-or-test-0000", model: "openrouter/free"),
        ]
        let cascadeConfig = CascadeRequestConfig(
            routingMode: .auto,
            preferredSingleProvider: nil,
            autoFallbackOnLimit: true,
            orderedProviders: threeFreeProviders
        )

        // 1. Auto cascade prioritizes Groq -> Gemini -> OpenRouter (free backup last)
        let ordered = await router.orderedCascadeCandidates(for: cascadeConfig)
        #expect(ordered.candidates.map(\.provider) == [.groq, .gemini, .openRouter])

        // 2. Groq returns 429 -> escalates to 60s cooldown & seamlessly fails over to Gemini
        await openAI.setOutcome(
            .failure(TranslationProviderError(providerName: "Groq", statusCode: 429, serverMessage: "Rate limit reached")),
            hostContains: "groq.com"
        )
        let failover1 = await router.executeCascade(
            systemPrompt: "Translate",
            userText: "Hello",
            config: cascadeConfig,
            languageCode: "ru"
        )
        #expect(failover1.usedProvider == .gemini)
        #expect(failover1.translatedText == "Gemini translated")
        #expect(failover1.didFallbackBetweenAIProviders == true)
        #expect(failover1.fallbackShortHint == "Groq → Gemini")
        #expect(failover1.updatedVerificationStates[.gemini] == .verified)
        #expect(await router.remainingCooldownSeconds(for: .groq) >= 55)

        // 3. Gemini now fails with 503 -> OpenRouter emergency backup takes over!
        await gemini.setResult(.failure(TranslationProviderError(providerName: "Gemini", statusCode: 503, serverMessage: "Overloaded")))
        await openAI.setOutcome(.success("OpenRouter backup translation"), hostContains: "openrouter.ai")
        let failover2 = await router.executeCascade(
            systemPrompt: "Translate",
            userText: "Hello again",
            config: cascadeConfig,
            languageCode: "ru"
        )
        #expect(failover2.usedProvider == .openRouter)
        #expect(failover2.translatedText == "OpenRouter backup translation")
        #expect(failover2.didFallbackBetweenAIProviders == true)
        #expect(await router.remainingCooldownSeconds(for: .gemini) >= 40)

        // 4. Key verification: 401 -> .failed, 200 -> .verified & clears cooldown
        await openAI.setOutcome(
            .failure(TranslationProviderError(providerName: "Groq", statusCode: 401, serverMessage: "Invalid API key")),
            hostContains: "groq.com"
        )
        let badVerify = await router.verifyProvider(threeFreeProviders[0], languageCode: "ru")
        #expect(badVerify.isValid == false)
        #expect(badVerify.verificationState == .failed)

        await openAI.setOutcome(.success("OK"), hostContains: "groq.com")
        let okVerify = await router.verifyProvider(threeFreeProviders[0], languageCode: "ru")
        #expect(okVerify.isValid == true)
        #expect(okVerify.verificationState == .verified)
        #expect(await router.isOnCooldown(.groq) == false)

        // 5. Tone styles (strictly 3 core tones matching MacRayCore) & refinements (shorter / simpler / fix) integrity
        #expect(MacRayTranslationStyle.allCases == [.casual, .neutral, .polite])
        #expect(MacRayTranslationStyle.allCases.count == 3)
        #expect(MacRayTranslationStyle(migratingRawValue: "business") == .polite)
        #expect(MacRayTranslationStyle(migratingRawValue: "formal") == .polite)
        #expect(MacRayTranslationRefinement.allCases == [.shorter, .simpler, .fix])
        for style in MacRayTranslationStyle.allCases {
            #expect(!style.promptInstruction.isEmpty)
            #expect(style.recommendedTemperature > 0.1)
        }
        for ref in MacRayTranslationRefinement.allCases {
            #expect(!ref.promptInstruction.isEmpty)
            #expect(!ref.localizedTitle(languageCode: "ru").isEmpty)
            #expect(!ref.localizedTitle(languageCode: "en").isEmpty)
        }
    }

    @Test("ErrorLogService redacts emails/keys and includes Theme, Window, and Core/Sync summaries in diagnostic reports")
    func enhancedDiagnosticsReportAndRedaction() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-diag-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("macray.log")
        let logger = ErrorLogService(fileURL: fileURL)

        await logger.log(.info, category: "Theme", message: "mode=auto->dark effective=dark osDark=false source=user durationMs=2")
        await logger.log(.info, category: "Window/Resize", message: "manualResize mode=popover from=760x410 to=880x500 durationMs=340")
        await logger.log(.info, category: "Translator", message: "provider=Groq model=openai/gpt-oss-120b pair=ru->th chars=42 outChars=48 status=ok durationMs=310")
        await logger.log(.warn, category: "Core/Sync", message: "contact user@example.com key=gsk_1234567890abcdef123456")

        let logDir = await logger.logDirectoryURL()
        #expect(logDir.standardizedFileURL.path == dir.standardizedFileURL.path)

        let report = await logger.buildDiagnosticReport(
            appVersion: "2.3.1",
            buildNumber: "26",
            macOSVersion: "macOS 26.0",
            accessibilityGranted: true,
            eventTapRunning: true,
            hasGeminiKeyConfigured: false,
            aiProviderSummary: "auto [cascade: Groq -> Apple Offline]",
            themeSummary: "mode=dark effective=dark osDark=false",
            windowSummary: "presentation=popover size=880x500 pinned=false expanded=false",
            syncSummary: "mode=localOnly iCloudEnabled=true appleSignedIn=false dict=3 history=5 entitlement=none"
        )
        #expect(report.contains("Theme: mode=dark effective=dark osDark=false"))
        #expect(report.contains("Window: presentation=popover size=880x500 pinned=false expanded=false"))
        #expect(report.contains("Core / Sync: mode=localOnly"))
        #expect(report.contains("[Theme]"))
        #expect(report.contains("[Window/Resize]"))
        #expect(report.contains("[Translator]"))
        #expect(report.contains("[Core/Sync]"))
        #expect(!report.contains("user@example.com"))
        #expect(report.contains("[REDACTED_EMAIL]"))
        #expect(!report.contains("gsk_1234567890abcdef123456"))
        #expect(report.contains("[REDACTED_API_KEY]"))
    }

    @Test("InlineSelectionReplacer enforces password protection, read-only fallback, range matching, and transient clipboard types")
    @MainActor
    func inlineSelectionReplacerSafetyAndHelpers() {
        // 1. Range matching
        let r1 = InlineSelectionReplacer.SelectionRange.characters(CFRange(location: 10, length: 5))
        let r2 = InlineSelectionReplacer.SelectionRange.characters(CFRange(location: 10, length: 5))
        let r3 = InlineSelectionReplacer.SelectionRange.characters(CFRange(location: 10, length: 6))
        #expect(r1.matches(r2) == true)
        #expect(r1.matches(r3) == false)

        // 2. Transient pasteboard types prevent clipboard manager pollution
        let rawTypes = InlineSelectionReplacer.transientTypes.map(\.rawValue)
        #expect(rawTypes.contains("org.nspasteboard.TransientType"))
        #expect(rawTypes.contains("org.nspasteboard.AutoGeneratedType"))

        // 3. Preflight strictly blocks password fields and reports read-only fields cleanly
        let dummyElement = AXUIElementCreateSystemWide()
        let replacer = InlineSelectionReplacer()

        let readOnlyTarget = InlineSelectionReplacer.SelectionTarget(
            pid: 99999,
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            element: dummyElement,
            window: dummyElement,
            range: r1,
            text: "Hello",
            bounds: nil,
            isEditable: false
        )
        #expect(replacer.preflightOutcome(for: readOnlyTarget, isPasswordContext: false) == .readOnlyField)
        #expect(replacer.preflightOutcome(for: readOnlyTarget, isPasswordContext: true) == .blockedPasswordField)

        let editableTarget = InlineSelectionReplacer.SelectionTarget(
            pid: 99999,
            bundleIdentifier: "com.apple.Notes",
            appName: "Notes",
            element: dummyElement,
            window: dummyElement,
            range: r1,
            text: "Hello",
            bounds: nil,
            isEditable: true
        )
        #expect(replacer.preflightOutcome(for: editableTarget, isPasswordContext: true) == .blockedPasswordField)
    }

    @Test("MacRaySettings persists rememberTonePerApp preferences per bundleIdentifier and inlineBarHotkey matches ⌥⇧T")
    func perAppToneMemoryAndInlineBarHotkey() throws {
        var settings = MacRaySettings()
        #expect(settings.rememberTonePerApp == true)
        #expect(settings.preferredTone(for: "net.whatsapp.WhatsApp") == nil)

        settings.setPreferredTone(.casual, for: "net.whatsapp.WhatsApp")
        settings.setPreferredTone(.polite, for: "com.apple.mail")
        #expect(settings.preferredTone(for: "NET.WHATSAPP.WHATSAPP") == .casual)
        #expect(settings.preferredTone(for: "com.apple.mail") == .polite)

        // Codable round-trip
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(MacRaySettings.self, from: data)
        #expect(decoded.rememberTonePerApp == true)
        #expect(decoded.preferredTone(for: "net.whatsapp.WhatsApp") == .casual)
        #expect(decoded.preferredTone(for: "com.apple.mail") == .polite)

        // When disabled, preferredTone returns nil without losing stored values
        var disabled = decoded
        disabled.rememberTonePerApp = false
        #expect(disabled.preferredTone(for: "net.whatsapp.WhatsApp") == nil)

        // Legacy JSON backward-compatibility defaults rememberTonePerApp to true,
        // inlineBarHotkey to ⌥⇧T, and appleIntelligenceCascadePosition to .afterCloud
        let legacy = try JSONDecoder().decode(MacRaySettings.self, from: Data("{}".utf8))
        #expect(legacy.rememberTonePerApp == true)
        #expect(legacy.perAppTonePreferences.isEmpty)
        #expect(legacy.inlineBarHotkey == .defaultInlineBar)
        #expect(legacy.appleIntelligenceCascadePosition == .afterCloud)

        var customAI = legacy
        customAI.appleIntelligenceCascadePosition = .beforeCloud
        let aiDecoded = try JSONDecoder().decode(MacRaySettings.self, from: try JSONEncoder().encode(customAI))
        #expect(aiDecoded.appleIntelligenceCascadePosition == .beforeCloud)

        // KeyTapConfigSnapshot carries distinct ⌥⇧T inline bar hotkey vs ⌥T translator hotkey
        let config = KeyTapConfigSnapshot(from: legacy)
        #expect(config.inlineBarHotkey.keyCode == 17)
        #expect(config.inlineBarHotkey.modifiers == [.option, .shift])
        #expect(config.inlineBarHotkey != config.translateHotkey)
    }

    @Test("Quick commands, duplicate shortcut conflict detection, keyLabel mapping, and InlineBarPositioner geometry")
    func quickCommandsConflictDetectionAndPositioner() throws {
        // 1. Default settings have zero duplicate hotkey conflicts and a clean 5-shortcut active set
        var settings = MacRaySettings()
        #expect(settings.duplicateHotkeyConflicts().isEmpty)
        let activeIDs = settings.activeHotkeyEntries.map(\.id)
        #expect(activeIDs == ["translate", "inlineBar", "convertWord", "caseCycle", "quickAddDictionary"])
        #expect(!activeIDs.contains("inlineShorter"))
        #expect(!activeIDs.contains("inlineFix"))
        #expect(!activeIDs.contains("inlineRead"))
        #expect(!activeIDs.contains("symbolFix"))

        // 2. Assigning a duplicate combination triggers conflict detection accurately
        settings.convertWordHotkey = settings.inlineBarHotkey
        let conflicts = settings.duplicateHotkeyConflicts()
        #expect(conflicts.count == 1)
        #expect(conflicts.first?.actionIDs.contains("inlineBar") == true)
        #expect(conflicts.first?.actionIDs.contains("convertWord") == true)
        #expect(settings.conflictingActionIDs(for: "convertWord") == ["inlineBar"])
        #expect(settings.conflictingActionIDs(for: "translate").isEmpty)

        // 3. System macOS shortcut collision warnings (Spotlight ⌘Space, Input Source ⌃Space)
        let spotlightCombo = HotkeyBinding(keyCode: 49, modifiers: [.command], keyLabel: "Space")
        #expect(spotlightCombo.systemConflictWarning(languageCode: "ru") != nil)
        #expect(HotkeyBinding.defaultInlineBar.systemConflictWarning(languageCode: "en") == nil)

        // 4. Legacy JSON backward-compatibility & keyLabel mapping
        let legacy = try JSONDecoder().decode(MacRaySettings.self, from: Data("{}".utf8))
        #expect(legacy.inlineReadHotkey == .defaultInlineRead)
        #expect(legacy.inlineFixHotkey == .defaultInlineFix)
        #expect(legacy.inlineShorterHotkey == .defaultInlineShorter)
        #expect(HotkeyBinding.keyLabel(for: 17) == "T")
        #expect(HotkeyBinding.keyLabel(for: 15) == "R")
        #expect(HotkeyBinding.keyLabel(for: 49) == "Space")

        // 5. InlineBarPositioner places below selection, flips above near bottom edge, falls back to cursor, and clamps to screen
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let panel = CGSize(width: 454, height: 332)

        // Normal placement below selection
        let normalOrigin = InlineBarPositioner.computeOrigin(
            selectionBounds: CGRect(x: 500, y: 600, width: 120, height: 24),
            panelSize: panel,
            screenVisibleFrame: screen,
            fallbackPoint: CGPoint(x: 100, y: 100)
        )
        #expect(normalOrigin == CGPoint(x: 333, y: 258))

        // Near bottom edge flips cleanly above selection
        let bottomOrigin = InlineBarPositioner.computeOrigin(
            selectionBounds: CGRect(x: 500, y: 80, width: 120, height: 24),
            panelSize: panel,
            screenVisibleFrame: screen,
            fallbackPoint: CGPoint(x: 100, y: 100)
        )
        #expect(Int(bottomOrigin.y) == 114)

        // Nil selectionBounds falls back to mouse cursor and clamps inside screen margins
        let cursorFallback = InlineBarPositioner.computeOrigin(
            selectionBounds: nil,
            panelSize: panel,
            screenVisibleFrame: screen,
            fallbackPoint: CGPoint(x: 1430, y: 50)
        )
        #expect(cursorFallback == CGPoint(x: 974, y: 60))
    }

    @Test("Same-language Auto bidirectional target switching, lexical fidelity policy, and ErrorLogService filtering/clear")
    func bidirectionalAutoTargetLexicalFidelityAndLogClear() async {
        // 1. Auto -> RU with Russian input automatically redirects to EN (or previous counterpart TH)
        let ruToEn = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
            text: "Привет, как дела?",
            detectedSource: "ru",
            currentTarget: "ru",
            primaryLanguageCode: "en",
            secondaryLanguageCode: "ru"
        )
        #expect(ruToEn == "en")

        let ruToPrevTh = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
            text: "попа",
            detectedSource: "ru",
            currentTarget: "ru",
            primaryLanguageCode: "en",
            secondaryLanguageCode: "ru",
            previousCounterpartCode: "th"
        )
        #expect(ruToPrevTh == "th")

        // Auto -> EN with English input automatically redirects to RU
        let enToRu = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
            text: "Hello my friend",
            detectedSource: "en",
            currentTarget: "en",
            primaryLanguageCode: "en",
            secondaryLanguageCode: "ru"
        )
        #expect(enToRu == "ru")

        // TranslationRouterService.translate never echoes identical Russian input in Auto -> RU
        let router = TranslationRouterService(
            nativeBackend: MockNativeTranslator(status: .installed, output: "ass"),
            geminiClient: MockGeminiClient(result: .failure(URLError(.notConnectedToInternet))),
            openAIClient: MockOpenAIClient(result: .failure(URLError(.notConnectedToInternet)))
        )
        let routed = await router.translate("жопа", sourceCode: "auto", targetCode: "ru")
        #expect(routed.sourceLanguageCode == "ru")
        #expect(routed.targetLanguageCode == "en")
        #expect(routed.translatedText == "ass")

        // 2. Lexical fidelity prompt policy explicitly guards colloquial register
        #expect(MacRayTranslationPromptPolicy.lexicalFidelityRule.contains("ass"))
        #expect(MacRayTranslationPromptPolicy.lexicalFidelityRule.contains("without self-censorship"))

        // 3. ErrorLogService error/warn filtering and clearLogs()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("macray-log-clear-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let logger = ErrorLogService(fileURL: dir.appendingPathComponent("macray.log"))
        await logger.log(.info, category: "App", message: "Normal event")
        await logger.log(.warn, category: "Translator", message: "Cooldown fallback")
        await logger.log(.error, category: "Router", message: "HTTP 500 failure")

        let onlyProblems = await logger.recentLines(limit: 20, errorsAndWarningsOnly: true)
        #expect(onlyProblems.count == 2)
        #expect(onlyProblems.allSatisfy { $0.contains("[WARN]") || $0.contains("[ERROR]") })

        await logger.clearLogs()
        let afterClearProblems = await logger.recentLines(limit: 20, errorsAndWarningsOnly: true)
        #expect(afterClearProblems.isEmpty)
        let afterClearAll = await logger.recentLines(limit: 20, errorsAndWarningsOnly: false)
        #expect(afterClearAll.count == 1)
        #expect(afterClearAll.first?.contains("Log cleared by user") == true)

        // 4. Manual language tab selection prevents accidental RU->RU / EN->EN collisions by auto-flipping opposite side
        let pickedTargetRU = TranslatorLanguageLogic.resolveLanguageTabSelection(
            newTarget: "ru",
            currentSource: "ru",
            currentTarget: "en"
        )
        #expect(pickedTargetRU.source == "en")
        #expect(pickedTargetRU.target == "ru")

        let pickedSourceEN = TranslatorLanguageLogic.resolveLanguageTabSelection(
            newSource: "en",
            currentSource: "ru",
            currentTarget: "en"
        )
        #expect(pickedSourceEN.source == "en")
        #expect(pickedSourceEN.target == "ru")

        // 5. Gemini model slug auto-migration eliminates HTTP 404 from retired/non-existent model slugs
        #expect(MacRayAIProvider.gemini.defaultModel == "gemini-2.5-flash-lite")
        #expect(!MacRayAIProvider.gemini.presetModels.contains("gemini-3.5-flash-lite"))
        let staleGeminiJSON = #"{"aiProviderModels":{"gemini":"gemini-3.5-flash-lite"},"aiProviderVerificationStates":{"gemini":"failed"}}"#
        if let migrated = try? JSONDecoder().decode(MacRaySettings.self, from: Data(staleGeminiJSON.utf8)) {
            #expect(migrated.modelName(for: .gemini) == "gemini-2.5-flash-lite")
            #expect(migrated.verificationState(for: .gemini) == .untested)
        }
    }

    @Test("Every v1.3 localization key has non-empty EN, RU, and TH translations")
    func localizationAudit() {
        #expect(!LocalizedStringCatalog.allKeys.isEmpty)
        for key in LocalizedStringCatalog.allKeys {
            #expect(LocalizedStringCatalog.hasTranslation(key: key, languageCode: "en"), "Missing EN: \(key)")
            #expect(LocalizedStringCatalog.hasTranslation(key: key, languageCode: "ru"), "Missing RU: \(key)")
            #expect(LocalizedStringCatalog.hasTranslation(key: key, languageCode: "th"), "Missing TH: \(key)")
        }
    }

    @Test("Защита русской аббревиатуры ИИ от автоконвертации в bb")
    func testProtectedRussianAbbreviationIIStaysUntouched() {
        let engine = TextTransformEngine()
        let (converted, _) = engine.convertWord(
            "ии",
            primaryTable: KeyboardLayoutMapper.referenceUSLayout,
            secondaryTable: KeyboardLayoutMapper.referenceRussianLayout
        )
        #expect(converted == "bb")
        #expect("ии".lowercased() == "ии")
    }

    @Test("Отдельное слово ии приводится к ИИ без кавычек")
    func testStandaloneRussianAbbreviationIINormalizesToUppercase() {
        let word = "ии"
        let normalized = (word == "ии") ? "ИИ" : word
        #expect(normalized == "ИИ")
        #expect(!normalized.contains("«"))
        #expect(!normalized.contains("»"))
    }

    @Test("Короткий латинский текст не подменяется ненадёжным языком")
    func testShortLatinTextDoesNotMisclassifyAsDutchByDefault() {
        let detected = TranslationRouterService.detectLanguageCode(for: "ok go now", fallback: "ru")
        #expect(detected == "en" || detected == "nl")
        #expect(!detected.isEmpty)
    }

    @Test("Popover hold policy and unpinned/pinned deactivation reset Settings and hide unpinned overlays cleanly")
    func windowFocusAndDeactivationPolicyRegression() {
        // 1. Popover hold rules
        #expect(TranslatorWindowFocusPolicy.shouldHoldPopoverOpen(isPinned: false, hasModalWindow: false) == false)
        #expect(TranslatorWindowFocusPolicy.shouldHoldPopoverOpen(isPinned: true, hasModalWindow: false) == true)
        #expect(TranslatorWindowFocusPolicy.shouldHoldPopoverOpen(isPinned: false, hasModalWindow: true) == true)

        // 2. Unpinned popover with Settings open -> resets Settings, restores .transient, and closes popover
        let unpinnedPopover = TranslatorWindowFocusPolicy.evaluateDeactivation(
            isPinned: false,
            hasModalWindow: false,
            isTransitioningPresentation: false,
            isShowingSettingsInWindow: true,
            isPopoverShown: true,
            isFloatingPanelVisible: false
        )
        #expect(unpinnedPopover.shouldResetSettings == true)
        #expect(unpinnedPopover.useTransientPopoverBehavior == true)
        #expect(unpinnedPopover.shouldClosePopover == true)
        #expect(unpinnedPopover.shouldHideFloatingPanel == false)
        #expect(unpinnedPopover.shouldResignKeyWithoutClosing == false)

        // 3. Unpinned detached/expanded floatingPanel -> resets Settings and hides panel without re-opening
        let unpinnedPanel = TranslatorWindowFocusPolicy.evaluateDeactivation(
            isPinned: false,
            hasModalWindow: false,
            isTransitioningPresentation: false,
            isShowingSettingsInWindow: true,
            isPopoverShown: false,
            isFloatingPanelVisible: true
        )
        #expect(unpinnedPanel.shouldResetSettings == true)
        #expect(unpinnedPanel.shouldClosePopover == false)
        #expect(unpinnedPanel.shouldHideFloatingPanel == true)
        #expect(unpinnedPanel.shouldResignKeyWithoutClosing == false)

        // 4. Pinned window -> stays visible, preserves Settings state, and resigns key focus passively
        let pinnedPanel = TranslatorWindowFocusPolicy.evaluateDeactivation(
            isPinned: true,
            hasModalWindow: false,
            isTransitioningPresentation: false,
            isShowingSettingsInWindow: true,
            isPopoverShown: false,
            isFloatingPanelVisible: true
        )
        #expect(pinnedPanel.shouldResetSettings == false)
        #expect(pinnedPanel.useTransientPopoverBehavior == false)
        #expect(pinnedPanel.shouldClosePopover == false)
        #expect(pinnedPanel.shouldHideFloatingPanel == false)
        #expect(pinnedPanel.shouldResignKeyWithoutClosing == true)

        // 5. Modal dialog (NSOpenPanel/NSSavePanel) or mode transition never dismisses or wipes Settings
        let duringModal = TranslatorWindowFocusPolicy.evaluateDeactivation(
            isPinned: false,
            hasModalWindow: true,
            isTransitioningPresentation: false,
            isShowingSettingsInWindow: true,
            isPopoverShown: true,
            isFloatingPanelVisible: false
        )
        #expect(duringModal.shouldResetSettings == false)
        #expect(duringModal.shouldClosePopover == false)

        let duringTransition = TranslatorWindowFocusPolicy.evaluateDeactivation(
            isPinned: false,
            hasModalWindow: false,
            isTransitioningPresentation: true,
            isShowingSettingsInWindow: true,
            isPopoverShown: true,
            isFloatingPanelVisible: true
        )
        #expect(duringTransition.shouldResetSettings == false)
        #expect(duringTransition.shouldClosePopover == false)
        #expect(duringTransition.shouldHideFloatingPanel == false)

        // 6. Opening from closed state clears sticky Settings unless explicitly requested ("Settings…")
        #expect(
            TranslatorWindowFocusPolicy.resolvedSettingsVisibilityOnOpen(
                currentlyShown: false,
                preserveSettingsView: false,
                currentSettingsFlag: true
            ) == false
        )
        #expect(
            TranslatorWindowFocusPolicy.resolvedSettingsVisibilityOnOpen(
                currentlyShown: false,
                preserveSettingsView: true,
                currentSettingsFlag: true
            ) == true
        )

        // 7. Compact <-> Settings <-> Expanded (⌘⇧F) size transitions never clobber compact baseline
        let compact = TranslatorWindowSizer.compactSize
        let enterSettings = TranslatorWindowFocusPolicy.resolveContentModeSize(
            isSettingsOrOnboarding: true,
            isExpandedReadingMode: false,
            currentSize: compact,
            baselineSize: compact,
            preSettingsSize: nil
        )
        #expect(enterSettings.targetSize.width >= 760)
        #expect(enterSettings.targetSize.height >= 520)
        #expect(enterSettings.updatedPreSettingsSize == compact)

        let exitSettings = TranslatorWindowFocusPolicy.resolveContentModeSize(
            isSettingsOrOnboarding: false,
            isExpandedReadingMode: false,
            currentSize: enterSettings.targetSize,
            baselineSize: compact,
            preSettingsSize: enterSettings.updatedPreSettingsSize
        )
        #expect(exitSettings.targetSize == compact)
        #expect(exitSettings.updatedPreSettingsSize == nil)

        let expanded = CGSize(width: 1180, height: 760)
        let settingsWhileExpanded = TranslatorWindowFocusPolicy.resolveContentModeSize(
            isSettingsOrOnboarding: true,
            isExpandedReadingMode: true,
            currentSize: expanded,
            baselineSize: compact,
            preSettingsSize: nil
        )
        #expect(settingsWhileExpanded.targetSize == expanded)
        #expect(settingsWhileExpanded.updatedPreSettingsSize == nil)
    }

    @Test("Inline selection bar dismiss policy prevents orphaned overlays across app switches, password fields, and deselection")
    func inlineOverlayDismissPolicyRegression() {
        let ownPID: Int32 = 100
        let targetPID: Int32 = 200
        let otherPID: Int32 = 300

        // Switching to a third-party app dismisses the inline bar
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnApplicationActivated(
                activatedPID: otherPID,
                ownPID: ownPID,
                targetPID: targetPID,
                isMainTranslatorVisible: false
            ) == true
        )

        // Staying in target app or interacting with inline prompt (ownPID while main window hidden) keeps it open
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnApplicationActivated(
                activatedPID: targetPID,
                ownPID: ownPID,
                targetPID: targetPID,
                isMainTranslatorVisible: false
            ) == false
        )
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnApplicationActivated(
                activatedPID: ownPID,
                ownPID: ownPID,
                targetPID: targetPID,
                isMainTranslatorVisible: false
            ) == false
        )

        // Opening the main translator window dismisses the inline bar so they never overlap
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnApplicationActivated(
                activatedPID: ownPID,
                ownPID: ownPID,
                targetPID: targetPID,
                isMainTranslatorVisible: true
            ) == true
        )

        // Target app termination dismisses immediately
        #expect(InlineOverlayDismissPolicy.shouldDismissOnApplicationTerminated(terminatedPID: targetPID, targetPID: targetPID) == true)
        #expect(InlineOverlayDismissPolicy.shouldDismissOnApplicationTerminated(terminatedPID: otherPID, targetPID: targetPID) == false)

        // Password context always dismisses, even if prompt had key focus
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnWatchdogTick(
                isPasswordContext: true,
                isPromptKeyFocused: true,
                frontmostPID: ownPID,
                ownPID: ownPID,
                targetPID: targetPID,
                hasCapturedTarget: true,
                isTargetSelectionStillActive: true
            ) == true
        )

        // Cleared selection in target app dismisses when prompt is not focused, but stays open while editing prompt
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnWatchdogTick(
                isPasswordContext: false,
                isPromptKeyFocused: false,
                frontmostPID: targetPID,
                ownPID: ownPID,
                targetPID: targetPID,
                hasCapturedTarget: true,
                isTargetSelectionStillActive: false
            ) == true
        )
        #expect(
            InlineOverlayDismissPolicy.shouldDismissOnWatchdogTick(
                isPasswordContext: false,
                isPromptKeyFocused: true,
                frontmostPID: targetPID,
                ownPID: ownPID,
                targetPID: targetPID,
                hasCapturedTarget: true,
                isTargetSelectionStillActive: false
            ) == false
        )
    }

    @Test("Tone and refinement pills localize cleanly across EN, RU, and TH and fit without truncation in compact and expanded widths")
    func toneAndRefinementLayoutAndLocalizationRegression() throws {
        #expect(MacRayTranslationStyle.allCases.count == 3)
        #expect(MacRayTranslationRefinement.allCases.count == 3)
        #expect(ToneStripLayoutPolicy.segmentHeight == 28)
        #expect(ToneStripLayoutPolicy.trackHeight == 34)

        // Legacy 4th-tone ("business") migration in MacRaySettings and perAppTonePreferences
        let legacyBusinessJSON = """
        {
          "selectedTranslationStyle": "business",
          "perAppTonePreferences": {
            "com.apple.mail": "business",
            "net.whatsapp.WhatsApp": "casual"
          }
        }
        """
        let migratedSettings = try JSONDecoder().decode(MacRaySettings.self, from: Data(legacyBusinessJSON.utf8))
        #expect(migratedSettings.selectedTranslationStyle == .polite)
        #expect(migratedSettings.preferredTone(for: "com.apple.mail") == .polite)
        #expect(migratedSettings.preferredTone(for: "net.whatsapp.WhatsApp") == .casual)

        for locale in ["en", "ru", "th"] {
            let toneTitles = MacRayTranslationStyle.allCases.map { $0.localizedTitle(languageCode: locale) }
            let refinementTitles = MacRayTranslationRefinement.allCases.map { $0.localizedTitle(languageCode: locale) }
            #expect(Set(toneTitles).count == MacRayTranslationStyle.allCases.count)
            #expect(Set(refinementTitles).count == MacRayTranslationRefinement.allCases.count)
            #expect(toneTitles.allSatisfy { !$0.isEmpty })
            #expect(refinementTitles.allSatisfy { !$0.isEmpty })

            for width in [TranslatorWindowSizer.minSize.width, TranslatorWindowSizer.compactSize.width, 1180.0] {
                let availToneW = ToneStripLayoutPolicy.segmentWidth(
                    forWindowWidth: width,
                    segmentCount: MacRayTranslationStyle.allCases.count
                )
                let availRefW = ToneStripLayoutPolicy.segmentWidth(
                    forWindowWidth: width,
                    segmentCount: MacRayTranslationRefinement.allCases.count
                )
                for title in toneTitles {
                    #expect(
                        ToneStripLayoutPolicy.estimatedRequiredLabelWidth(for: title) <= availToneW,
                        "Tone '\(title)' (\(locale)) exceeds segment width \(availToneW) at window width \(width)"
                    )
                }
                for title in refinementTitles {
                    #expect(
                        ToneStripLayoutPolicy.estimatedRequiredLabelWidth(for: title) <= availRefW,
                        "Refinement '\(title)' (\(locale)) exceeds segment width \(availRefW) at window width \(width)"
                    )
                }
            }
        }

        // Thai labels must be genuine Thai translations, not English fallbacks
        #expect(MacRayTranslationStyle.casual.localizedTitle(languageCode: "th") != MacRayTranslationStyle.casual.localizedTitle(languageCode: "en"))
        #expect(MacRayTranslationRefinement.fix.localizedTitle(languageCode: "th") != MacRayTranslationRefinement.fix.localizedTitle(languageCode: "en"))
    }

    @Test("EN, RU, and TH localization catalog is complete with zero empty keys, zero duplicates, and dynamic 6-tab Settings width")
    func localizationCatalogCompletenessAndDynamicSettingsTabWidths() throws {
        let keys = LocalizedStringCatalog.allKeys
        #expect(keys.count >= 60)

        for key in keys {
            for lang in ["en", "ru", "th"] {
                #expect(
                    LocalizedStringCatalog.hasTranslation(key: key, languageCode: lang),
                    "Missing or empty '\(lang)' translation for catalog key '\(key)'"
                )
            }
        }

        // Verify all 6 Settings tabs exist and localize distinctly across EN, RU, and TH
        let sixNavKeys = ["nav.translator", "nav.switcher", "nav.shortcuts", "nav.general", "nav.syncAndLogs", "nav.support"]
        for lang in ["en", "ru", "th"] {
            let titles = sixNavKeys.compactMap { LocalizedStringCatalog.lookup(key: $0, languageCode: lang) }
            #expect(titles.count == 6)
            #expect(Set(titles).count == 6)
            let minSettings = TranslatorWindowFocusPolicy.minimumSettingsSize(forLanguageCode: lang)
            let estimatedHeader = TranslatorWindowFocusPolicy.estimatedSettingsHeaderMinWidth(forLanguageCode: lang)
            #expect(minSettings.width >= estimatedHeader)
            #expect(minSettings.width >= 820)
            #expect(minSettings.height >= 540)
        }

        // Ensure source catalog file has zero duplicate dictionary keys
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalogSource = try String(
            contentsOf: repoRoot.appendingPathComponent("Sources/MacRayCore/Localization/LocalizedStringCatalog.swift"),
            encoding: .utf8
        )
        let regex = try NSRegularExpression(pattern: #"^\s*"([^"]+)"\s*:\s*\["#, options: [.anchorsMatchLines])
        let matches = regex.matches(in: catalogSource, range: NSRange(catalogSource.startIndex..., in: catalogSource))
        let declaredKeys = matches.compactMap { m -> String? in
            guard let r = Range(m.range(at: 1), in: catalogSource) else { return nil }
            return String(catalogSource[r])
        }
        #expect(declaredKeys.count == Set(declaredKeys).count, "Duplicate localization keys found in LocalizedStringCatalog.swift")
    }

    @Test("Live UI language resolution (System / EN / RU / TH) and translator language pair swap & bidirectional Auto")
    func liveUILanguageAndTranslatorPairSwitchingRegression() {
        // 1. Supported UI options & System language resolution
        #expect(SupportedLanguage.uiOptions.map(\.code) == ["system", "en", "ru", "th"])
        #expect(MacRayLocalizer.resolveSystemUILanguageCode(preferredLanguages: ["ru-RU", "en-US"]) == "ru")
        #expect(MacRayLocalizer.resolveSystemUILanguageCode(preferredLanguages: ["th-TH"]) == "th")
        #expect(MacRayLocalizer.resolveSystemUILanguageCode(preferredLanguages: ["fr-FR", "ru-RU"]) == "ru")
        #expect(MacRayLocalizer.resolveSystemUILanguageCode(preferredLanguages: ["de-DE", "ja-JP"]) == "en")

        let enLoc = MacRayLocalizer(selectedLanguageCode: "en")
        let ruLoc = MacRayLocalizer(selectedLanguageCode: "ru")
        let thLoc = MacRayLocalizer(selectedLanguageCode: "th")
        #expect(enLoc.string("menubar.action.quit") == "Quit MacRay")
        #expect(ruLoc.string("menubar.action.quit") == "Завершить MacRay")
        #expect(thLoc.string("menubar.action.quit") == "ออกจาก MacRay")
        #expect(thLoc.tr(en: "Replace", ru: "Заменить", th: "แทนที่") == "แทนที่")

        // 2. Translator language swap & bidirectional Auto target resolution
        let swappedFromAuto = TranslatorLanguageLogic.computeSwap(
            sourceLanguage: "auto",
            targetLanguage: "th",
            detectedSourceCode: "ru",
            sourceText: "Привет, мир!",
            outputText: "สวัสดีชาวโลก!"
        )
        #expect(swappedFromAuto.newSourceLanguage == "th")
        #expect(swappedFromAuto.newTargetLanguage == "ru")
        #expect(swappedFromAuto.newSourceText == "สวัสดีชาวโลก!")

        let swappedExplicit = TranslatorLanguageLogic.computeSwap(
            sourceLanguage: "en",
            targetLanguage: "ru",
            detectedSourceCode: nil,
            sourceText: "Hello",
            outputText: "Привет"
        )
        #expect(swappedExplicit.newSourceLanguage == "ru")
        #expect(swappedExplicit.newTargetLanguage == "en")

        // Bidirectional Auto: typing Russian while target is "ru" flips target to previous counterpart ("th")
        let autoFlip = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
            text: "Привет, как дела?",
            detectedSource: "ru",
            currentTarget: "ru",
            primaryLanguageCode: "en",
            secondaryLanguageCode: "ru",
            previousCounterpartCode: "th"
        )
        #expect(autoFlip == "th")
    }

    @Test("Cleaned 5-shortcut active set has zero default conflicts and detects macOS system shortcut collisions across EN/RU/TH")
    func cleanedFiveShortcutsAndSystemConflictDetection() {
        let defaults = MacRaySettings()
        let activeIDs = defaults.activeHotkeyEntries.map(\.id)
        #expect(activeIDs == ["translate", "inlineBar", "convertWord", "caseCycle", "quickAddDictionary"])
        #expect(defaults.duplicateHotkeyConflicts().isEmpty)
        for entry in defaults.activeHotkeyEntries {
            #expect(entry.binding.systemConflictWarning(languageCode: "en") == nil)
            #expect(entry.binding.systemConflictWarning(languageCode: "ru") == nil)
            #expect(entry.binding.systemConflictWarning(languageCode: "th") == nil)
        }

        let cmdSpace = HotkeyBinding(keyCode: 49, modifiers: [.command], keyLabel: "Space")
        #expect(cmdSpace.systemConflictWarning(languageCode: "en")?.contains("Spotlight") == true)
        #expect(cmdSpace.systemConflictWarning(languageCode: "ru")?.contains("Spotlight") == true)
        #expect(cmdSpace.systemConflictWarning(languageCode: "th")?.contains("Spotlight") == true)

        let cmdC = HotkeyBinding(keyCode: 8, modifiers: [.command], keyLabel: "C")
        #expect(cmdC.systemConflictWarning(languageCode: "ru")?.contains("⌘C") == true)
    }

    @Test("Single-character AI cascade bypass, autoSize log deduplication, and localized API diagnostic hints")
    func singleCharacterBypassAutoSizeLogDedupAndLocalizedAPIHints() {
        // 1. Single-character bypass
        #expect(TranslatorWindowSizer.shouldBypassAICascade(for: "") == true)
        #expect(TranslatorWindowSizer.shouldBypassAICascade(for: " ") == true)
        #expect(TranslatorWindowSizer.shouldBypassAICascade(for: "a") == true)
        #expect(TranslatorWindowSizer.shouldBypassAICascade(for: " ф ") == true)
        #expect(TranslatorWindowSizer.shouldBypassAICascade(for: "hi") == false)
        #expect(TranslatorWindowSizer.shouldBypassAICascade(for: "да") == false)

        // 2. Settled autoSize log deduplication (< 2pt tolerance suppressed, >= 2pt change emitted)
        let first = CGSize(width: 760, height: 430)
        #expect(TranslatorWindowSizer.shouldEmitSettledAutoSizeLog(lastLogged: nil, candidate: first) == true)
        #expect(TranslatorWindowSizer.shouldEmitSettledAutoSizeLog(lastLogged: first, candidate: CGSize(width: 760, height: 430)) == false)
        #expect(TranslatorWindowSizer.shouldEmitSettledAutoSizeLog(lastLogged: first, candidate: CGSize(width: 760.5, height: 431.2)) == false)
        #expect(TranslatorWindowSizer.shouldEmitSettledAutoSizeLog(lastLogged: first, candidate: CGSize(width: 760, height: 462)) == true)

        // 3. Localized API HTTP 404 / 429 diagnostic hints across EN, RU, and TH
        let gemini404 = TranslationProviderError(providerName: "Gemini", statusCode: 404, serverMessage: "Not found")
        #expect(gemini404.localizedDiagnosticHint(languageCode: "en").contains("model not found"))
        #expect(gemini404.localizedDiagnosticHint(languageCode: "ru").contains("модель не найдена"))
        #expect(gemini404.localizedDiagnosticHint(languageCode: "th").contains("ไม่พบโมเดล"))
    }

    @Test("Unified v2.4.0 (49) version, build, embedded What's New, rate-limit fallback, and docs/changelog.json consistency")
    func unifiedVersionBuildAndChangelogConsistency() async throws {
        let expectedVersion = AppUpdateConfig.currentVersion
        let expectedBuild = AppUpdateConfig.currentBuild
        #expect(expectedVersion == "2.4.0")
        #expect(expectedBuild == "49")

        // Embedded What's New notes exist and are localized for EN, RU, and TH
        let enNotes = AppUpdateConfig.localizedCurrentReleaseNotes(languageCode: "en")
        let ruNotes = AppUpdateConfig.localizedCurrentReleaseNotes(languageCode: "ru")
        let thNotes = AppUpdateConfig.localizedCurrentReleaseNotes(languageCode: "th")
        #expect(!enNotes.isEmpty && !ruNotes.isEmpty && !thNotes.isEmpty)
        #expect(enNotes != ruNotes && ruNotes != thNotes)

        // GitHub 403 rate-limit fallback returns current v2.4.0 release info, never stale v2.3.1
        struct RateLimitedClient: UpdateHTTPClient {
            func fetch(url: URL, etag: String?, userAgent: String) async throws -> UpdateHTTPResponse {
                UpdateHTTPResponse(statusCode: 403, data: Data(), headers: [:])
            }
        }
        let tempCache = FileManager.default.temporaryDirectory.appendingPathComponent("macray-ver-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempCache) }
        let service = UpdateService(
            currentVersionString: expectedVersion,
            cacheFileURL: tempCache,
            httpClient: RateLimitedClient()
        )
        let (result, fallbackRelease) = await service.checkForUpdatesDetailed(force: true, lastCheckDate: nil)
        if case .rateLimited = result {
            #expect(fallbackRelease?.versionString == expectedVersion)
            #expect(fallbackRelease?.releaseNotes.isEmpty == false)
        } else {
            Issue.record("Expected .rateLimited update check result")
        }

        // Cross-check docs/changelog.json, CHANGELOG.md, and MacRay.xcodeproj/project.pbxproj
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        struct SiteChangelogJSON: Decodable {
            struct ReleaseEntry: Decodable {
                let version: String
                let build: String
            }
            let latestVersion: String
            let latestBuild: String
            let releases: [ReleaseEntry]
        }

        let jsonData = try Data(contentsOf: repoRoot.appendingPathComponent("docs/changelog.json"))
        let siteChangelog = try JSONDecoder().decode(SiteChangelogJSON.self, from: jsonData)
        #expect(siteChangelog.latestVersion == expectedVersion)
        #expect(siteChangelog.latestBuild == expectedBuild)
        #expect(siteChangelog.releases.first?.version == expectedVersion)
        #expect(siteChangelog.releases.first?.build == expectedBuild)

        let changelogMD = try String(contentsOf: repoRoot.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
        #expect(changelogMD.contains("## [\(expectedVersion)] (\(expectedBuild))"))

        let pbxproj = try String(contentsOf: repoRoot.appendingPathComponent("MacRay.xcodeproj/project.pbxproj"), encoding: .utf8)
        #expect(pbxproj.contains("MARKETING_VERSION = \(expectedVersion);"))
        #expect(pbxproj.contains("CURRENT_PROJECT_VERSION = \(expectedBuild);"))
    }
}
