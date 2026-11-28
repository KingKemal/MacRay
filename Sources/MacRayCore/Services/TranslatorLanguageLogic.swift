import Foundation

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
}
