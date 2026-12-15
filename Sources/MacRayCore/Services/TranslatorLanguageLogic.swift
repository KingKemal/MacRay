import Foundation
import NaturalLanguage

/// Result of swapping translator source/target languages and moving output text into input.
public struct TranslatorSwapResult: Equatable, Sendable {
    public let newSourceLanguage: String
    public let newTargetLanguage: String
    public let newSourceText: String
    public let newOutputText: String

    public init(
        newSourceLanguage: String,
        newTargetLanguage: String,
        newSourceText: String,
        newOutputText: String
    ) {
        self.newSourceLanguage = newSourceLanguage
        self.newTargetLanguage = newTargetLanguage
        self.newSourceText = newSourceText
        self.newOutputText = newOutputText
    }
}

/// Pure, testable logic for language swap transitions and dynamic quick-pill promotion
/// so the currently selected source/target language is ALWAYS visible and selected in the header bar.
public enum TranslatorLanguageLogic {
    public static let defaultLeftCodes: [String] = ["auto", "ru", "en"]
    public static let defaultRightCodes: [String] = ["th", "ru", "en"]

    /// Computes swapped source/target languages and text cleanly, preventing stale source pills
    /// (e.g., swapping `ru -> th` ALWAYS makes left = `th` and right = `ru`, even if left was `"auto"`).
    public static func computeSwap(
        sourceLanguage: String,
        targetLanguage: String,
        detectedSourceCode: String?,
        sourceText: String,
        outputText: String
    ) -> TranslatorSwapResult {
        var resolvedSource: String
        if sourceLanguage == "auto" {
            if let detected = detectedSourceCode, !detected.isEmpty, detected != "auto" {
                resolvedSource = detected
            } else {
                let fallback = targetLanguage == "ru" ? "en" : "ru"
                resolvedSource = TranslationRouterService.detectLanguageCode(for: sourceText, fallback: fallback)
            }
        } else {
            resolvedSource = sourceLanguage
        }

        let newSource = targetLanguage
        var newTarget = resolvedSource
        if newTarget == newSource {
            newTarget = newSource == "ru" ? "en" : "ru"
        }

        let trimmedOutput = outputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextSourceText = trimmedOutput.isEmpty ? sourceText : outputText
        let nextOutputText = trimmedOutput.isEmpty ? outputText : ""

        return TranslatorSwapResult(
            newSourceLanguage: newSource,
            newTargetLanguage: newTarget,
            newSourceText: nextSourceText,
            newOutputText: nextOutputText
        )
    }

    /// Returns the ordered quick-tab language codes for the left (source) header.
    /// If `activeCode` is not in the default 3 tabs (e.g., `"th"` after swapping `ru <-> th`),
    /// it is dynamically promoted into the visible pill row so the active pill is always visible.
    public static func visibleQuickCodes(
        activeCode: String,
        defaultCodes: [String]
    ) -> [String] {
        guard !defaultCodes.isEmpty else { return [activeCode] }
        if defaultCodes.contains(activeCode) {
            return defaultCodes
        }
        var result = defaultCodes
        result[result.count - 1] = activeCode
        return result
    }

    /// Detects whether pasted/typed text clearly belongs to the currently selected **target** language
    /// while the **source** language is manually locked to a different language (e.g. left=`ru`, right=`th`,
    /// user pastes Thai text `สวัสดีครับ`). When confidence >= `confidenceThreshold` (0.75), returns
    /// flipped `(newSource, newTarget, didFlip: true)` so the output pane never echoes untranslated text.
    public static func resolveAutoFlipIfTargetLanguagePasted(
        text: String,
        sourceLanguage: String,
        targetLanguage: String,
        confidenceThreshold: Double = 0.75
    ) -> (newSource: String, newTarget: String, didFlip: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              sourceLanguage != "auto",
              sourceLanguage != targetLanguage else {
            return (sourceLanguage, targetLanguage, false)
        }

        let (detectedCode, confidence) = detectLanguageWithConfidence(for: trimmed)
        guard let detectedCode,
              confidence >= confidenceThreshold,
              detectedCode == targetLanguage else {
            return (sourceLanguage, targetLanguage, false)
        }

        return (targetLanguage, sourceLanguage, true)
    }

    /// When `sourceLanguage == "auto"` and the user's input text is reliably detected as ALREADY being in `targetLanguage`
    /// (e.g., `Auto -> RU` and user types Russian, or `Auto -> EN` and user types English), picks the natural opposite
    /// target language so MacRay performs real bidirectional translation instead of echoing the input unchanged.
    public static func resolveBidirectionalTargetWhenAutoMatchesTarget(
        text: String,
        detectedSource: String,
        currentTarget: String,
        primaryLanguageCode: String = "en",
        secondaryLanguageCode: String = "ru",
        previousCounterpartCode: String? = nil,
        confidenceThreshold: Double = 0.65
    ) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, detectedSource == currentTarget else {
            return nil
        }

        let (confidentCode, confidence) = detectLanguageWithConfidence(for: trimmed)
        let isReliablySame: Bool = {
            if let confidentCode, confidentCode == currentTarget, confidence >= confidenceThreshold {
                return true
            }
            // Short single-word Cyrillic or Thai tokens (e.g. "Привет", "попа") are 100% unambiguous by script
            if currentTarget == "ru" && trimmed.unicodeScalars.contains(where: { (0x0400...0x04FF).contains($0.value) }) {
                return true
            }
            if currentTarget == "th" && trimmed.unicodeScalars.contains(where: { (0x0E00...0x0E7F).contains($0.value) }) {
                return true
            }
            if currentTarget == "en" && trimmed.count >= 2 && trimmed.unicodeScalars.allSatisfy({ $0.isASCII }) {
                return true
            }
            return false
        }()

        guard isReliablySame else { return nil }

        if let prev = previousCounterpartCode,
           !prev.isEmpty,
           prev != "auto",
           prev != currentTarget {
            return prev
        }

        if currentTarget == secondaryLanguageCode && primaryLanguageCode != currentTarget {
            return primaryLanguageCode
        }
        if currentTarget == primaryLanguageCode && secondaryLanguageCode != currentTarget {
            return secondaryLanguageCode
        }
        return currentTarget == "ru" ? "en" : "ru"
    }

    /// Resolves manual source/target tab selection so picking the same language on both sides (e.g. `RU -> RU` or `EN -> EN`)
    /// automatically swaps the opposite side to the previous language (or complementary `primary`/`secondary` language).
    public static func resolveLanguageTabSelection(
        newSource: String? = nil,
        newTarget: String? = nil,
        currentSource: String,
        currentTarget: String,
        primaryLanguageCode: String = "en",
        secondaryLanguageCode: String = "ru"
    ) -> (source: String, target: String) {
        if let src = newSource {
            guard src != "auto", src == currentTarget else {
                return (src, currentTarget)
            }
            if currentSource != "auto" && currentSource != src {
                return (src, currentSource)
            }
            let fallbackTarget: String = {
                if src == secondaryLanguageCode && primaryLanguageCode != src { return primaryLanguageCode }
                if src == primaryLanguageCode && secondaryLanguageCode != src { return secondaryLanguageCode }
                return src == "ru" ? "en" : "ru"
            }()
            return (src, fallbackTarget)
        }

        if let dst = newTarget {
            guard currentSource != "auto", currentSource == dst else {
                return (currentSource, dst)
            }
            if currentTarget != dst {
                return (currentTarget, dst)
            }
            let fallbackSource: String = {
                if dst == secondaryLanguageCode && primaryLanguageCode != dst { return primaryLanguageCode }
                if dst == primaryLanguageCode && secondaryLanguageCode != dst { return secondaryLanguageCode }
                return dst == "ru" ? "en" : "ru"
            }()
            return (fallbackSource, dst)
        }

        return (currentSource, currentTarget)
    }

    /// Combines unambiguous script-ratio detection (for short Thai/Cyrillic/CJK/Arabic phrases)
    /// with Apple's `NLLanguageRecognizer` hypothesis probability.
    public static func detectLanguageWithConfidence(for text: String) -> (code: String?, confidence: Double) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, 0) }

        var totalLetters = 0
        var thaiCount = 0
        var cyrillicCount = 0
        for scalar in trimmed.unicodeScalars where CharacterSet.letters.contains(scalar) {
            totalLetters += 1
            if (0x0E00...0x0E7F).contains(scalar.value) {
                thaiCount += 1
            } else if (0x0400...0x04FF).contains(scalar.value) {
                cyrillicCount += 1
            }
        }

        if totalLetters >= 2 {
            let thaiRatio = Double(thaiCount) / Double(totalLetters)
            if thaiRatio >= 0.75 {
                return ("th", thaiRatio)
            }
            let cyrillicRatio = Double(cyrillicCount) / Double(totalLetters)
            if cyrillicRatio >= 0.75 {
                return ("ru", cyrillicRatio)
            }
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 1)
        guard let (lang, probability) = hypotheses.first else {
            return (nil, 0)
        }
        let code: String
        switch lang {
        case .simplifiedChinese: code = "zh-Hans"
        default: code = lang.rawValue
        }
        return (code, probability)
    }
}
