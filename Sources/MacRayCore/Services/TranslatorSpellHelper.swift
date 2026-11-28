import AppKit
import Foundation
import NaturalLanguage

/// Represents a misspelled word detected by macOS's built-in `NSSpellChecker`
/// together with its UTF-16 character range and ranked replacement guesses.
public struct SpellSuggestionMatch: Equatable, Sendable {
    public let word: String
    public let range: NSRange
    public let language: String?
    public let guesses: [String]

    public init(word: String, range: NSRange, language: String?, guesses: [String]) {
        self.word = word
        self.range = range
        self.language = language
        self.guesses = guesses
    }
}

/// Offline, 100% free native macOS spellcheck & word-suggestion helper for the Translator input pane.
/// Uses Apple's built-in `NSSpellChecker` with automatic multilingual identification (Russian, English, etc.).
public enum TranslatorSpellHelper {
    /// Returns the UTF-16 range of the word at or immediately preceding `utf16Location`.
    public static func wordRange(at utf16Location: Int, in text: String) -> NSRange? {
        let nsText = text as NSString
        let length = nsText.length
        guard length > 0, utf16Location >= 0, utf16Location <= length else {
            return nil
        }

        var anchor = utf16Location
        if anchor == length || !isWordCoreUnit(nsText.character(at: anchor)) {
            if anchor > 0 && isWordCoreUnit(nsText.character(at: anchor - 1)) {
                anchor -= 1
            } else {
                return nil
            }
        }

        var start = anchor
        while start > 0 {
            let prevUnit = nsText.character(at: start - 1)
            if isWordCoreUnit(prevUnit) {
                start -= 1
            } else if isInnerWordConnector(prevUnit), start >= 2, isWordCoreUnit(nsText.character(at: start - 2)) {
                start -= 1
            } else {
                break
            }
        }

        var end = anchor + 1
        while end < length {
            let unit = nsText.character(at: end)
            if isWordCoreUnit(unit) {
                end += 1
            } else if isInnerWordConnector(unit), end + 1 < length, isWordCoreUnit(nsText.character(at: end + 1)) {
                end += 1
            } else {
                break
            }
        }

        let range = NSRange(location: start, length: end - start)
        return range.length > 0 ? range : nil
    }

    /// Pure UTF-16 safe replacement helper used both in UI replacement and unit tests.
    public static func applyReplacement(_ replacement: String, in text: String, range: NSRange) -> String? {
        let nsText = text as NSString
        guard range.location >= 0, range.length >= 0, NSMaxRange(range) <= nsText.length else {
            return nil
        }
        return nsText.replacingCharacters(in: range, with: replacement)
    }

    /// Inspects the word at `utf16Location` using native `NSSpellChecker.shared`.
    /// Returns a `SpellSuggestionMatch` only when the word is misspelled and at least one guess exists.
    @MainActor
    public static func inspectMisspelledWord(
        at utf16Location: Int,
        in text: String,
        spellDocumentTag: Int,
        maxSuggestions: Int = 5
    ) -> SpellSuggestionMatch? {
        guard let candidateRange = wordRange(at: utf16Location, in: text),
              candidateRange.length >= 2 else {
            return nil
        }

        let nsText = text as NSString
        let candidateWord = nsText.substring(with: candidateRange)
        let checker = NSSpellChecker.shared
        checker.automaticallyIdentifiesLanguages = true

        let preferredLang = preferredSpellLanguage(for: candidateWord)

        // 1. Check spelling in full document context first (handles grammar & surrounding script naturally)
        var targetRange = checker.checkSpelling(
            of: text,
            startingAt: candidateRange.location,
            language: preferredLang,
            wrap: false,
            inSpellDocumentWithTag: spellDocumentTag,
            wordCount: nil
        )

        let overlapsCandidate = targetRange.location != NSNotFound
            && targetRange.location >= candidateRange.location
            && NSMaxRange(targetRange) <= NSMaxRange(candidateRange)
            && utf16Location >= targetRange.location
            && utf16Location <= NSMaxRange(targetRange)

        // 2. Fallback: check the isolated word directly (prevents mixed-language sentence masking)
        if !overlapsCandidate {
            let localMisspelled = checker.checkSpelling(
                of: candidateWord,
                startingAt: 0,
                language: preferredLang,
                wrap: false,
                inSpellDocumentWithTag: spellDocumentTag,
                wordCount: nil
            )
            guard localMisspelled.location != NSNotFound, localMisspelled.length > 0 else {
                return nil
            }
            targetRange = NSRange(
                location: candidateRange.location + localMisspelled.location,
                length: localMisspelled.length
            )
            guard utf16Location >= targetRange.location && utf16Location <= NSMaxRange(targetRange) else {
                return nil
            }
        }

        let misspelledWord = nsText.substring(with: targetRange)
        var rawGuesses: [String] = []

        if let guesses = checker.guesses(
            forWordRange: targetRange,
            in: text,
            language: preferredLang,
            inSpellDocumentWithTag: spellDocumentTag
        ) {
            rawGuesses.append(contentsOf: guesses)
        }

        if rawGuesses.isEmpty, preferredLang != nil {
            if let fallbackGuesses = checker.guesses(
                forWordRange: targetRange,
                in: text,
                language: nil,
                inSpellDocumentWithTag: spellDocumentTag
            ) {
                rawGuesses.append(contentsOf: fallbackGuesses)
            }
        }

        if rawGuesses.isEmpty {
            let localRange = NSRange(location: 0, length: (misspelledWord as NSString).length)
            if let wordGuesses = checker.guesses(
                forWordRange: localRange,
                in: misspelledWord,
                language: preferredLang,
                inSpellDocumentWithTag: spellDocumentTag
            ) {
                rawGuesses.append(contentsOf: wordGuesses)
            }
        }

        var uniqueGuesses: [String] = []
        var seen = Set<String>()
        seen.insert(misspelledWord)
        for guess in rawGuesses {
            let cleaned = guess.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty, !seen.contains(cleaned) else { continue }
            seen.insert(cleaned)
            uniqueGuesses.append(cleaned)
            if uniqueGuesses.count >= maxSuggestions {
                break
            }
        }

        guard !uniqueGuesses.isEmpty else {
            return nil
        }

        return SpellSuggestionMatch(
            word: misspelledWord,
            range: targetRange,
            language: preferredLang,
            guesses: uniqueGuesses
        )
    }

    @MainActor
    public static func learnWord(_ word: String) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSSpellChecker.shared.learnWord(trimmed)
    }

    @MainActor
    public static func ignoreWord(_ word: String, inSpellDocumentWithTag tag: Int) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSSpellChecker.shared.ignoreWord(trimmed, inSpellDocumentWithTag: tag)
    }

    private static func preferredSpellLanguage(for word: String) -> String? {
        var hasCyrillic = false
        var hasLatin = false
        for scalar in word.unicodeScalars {
            if (0x0400...0x04FF).contains(scalar.value) {
                hasCyrillic = true
            } else if (0x0041...0x007A).contains(scalar.value) {
                hasLatin = true
            }
        }
        if hasCyrillic && !hasLatin {
            return "ru"
        }
        if hasLatin && !hasCyrillic {
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(word)
            if let dominant = recognizer.dominantLanguage, dominant == .english {
                return "en"
            }
            return "en"
        }
        return nil
    }

    private static func isWordCoreUnit(_ unit: unichar) -> Bool {
        guard let scalar = UnicodeScalar(unit) else { return false }
        return CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar)
    }

    private static func isInnerWordConnector(_ unit: unichar) -> Bool {
        // Straight apostrophe, curly apostrophe, or hyphen inside compound words
        unit == 0x0027 || unit == 0x2019 || unit == 0x002D
    }
}
