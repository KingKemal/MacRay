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
    /// Cleanly handles Cyrillic, Latin, hyphenated words (`какая-то`), and apostrophes.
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
            } else if anchor < length && isInnerWordConnector(nsText.character(at: anchor)) {
                if anchor > 0 && isWordCoreUnit(nsText.character(at: anchor - 1)) {
                    anchor -= 1
                } else if anchor + 1 < length && isWordCoreUnit(nsText.character(at: anchor + 1)) {
                    anchor += 1
                } else {
                    return nil
                }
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

    /// Inspects the word at `utf16Location` (or an explicit `forcedRange` read from `NSTextView`'s red underline)
    /// using native `NSSpellChecker.shared`. Reliably supports Russian, English, and hyphenated words (`какая-то`).
    @MainActor
    public static func inspectMisspelledWord(
        at utf16Location: Int,
        in text: String,
        spellDocumentTag: Int,
        forcedRange: NSRange? = nil,
        maxSuggestions: Int = 5
    ) -> SpellSuggestionMatch? {
        let nsText = text as NSString
        let totalLength = nsText.length
        guard totalLength > 0 else { return nil }

        let candidateRange: NSRange
        if let forced = forcedRange, forced.location != NSNotFound, forced.length >= 2, NSMaxRange(forced) <= totalLength {
            candidateRange = forced
        } else if let found = wordRange(at: utf16Location, in: text), found.length >= 2 {
            candidateRange = found
        } else {
            return nil
        }

        let candidateWord = nsText.substring(with: candidateRange)
        let checker = NSSpellChecker.shared
        checker.automaticallyIdentifiesLanguages = true

        let languageCandidates = candidateSpellLanguages(for: candidateWord)
        var targetRange = NSRange(location: NSNotFound, length: 0)
        var matchedLanguage: String?

        if let forced = forcedRange, forced.location != NSNotFound, forced.length >= 2, NSMaxRange(forced) <= totalLength {
            targetRange = forced
            matchedLanguage = languageCandidates.compactMap { $0 }.first
        } else {
            // Check using automatic multilingual detection first (`nil`), then explicit script language fallbacks
            for lang in languageCandidates {
                let docMisspelled = checker.checkSpelling(
                    of: text,
                    startingAt: candidateRange.location,
                    language: lang,
                    wrap: false,
                    inSpellDocumentWithTag: spellDocumentTag,
                    wordCount: nil
                )
                if docMisspelled.location != NSNotFound,
                   docMisspelled.length > 0,
                   docMisspelled.location >= candidateRange.location,
                   NSMaxRange(docMisspelled) <= NSMaxRange(candidateRange) {
                    targetRange = docMisspelled
                    matchedLanguage = lang
                    break
                }

                let localMisspelled = checker.checkSpelling(
                    of: candidateWord,
                    startingAt: 0,
                    language: lang,
                    wrap: false,
                    inSpellDocumentWithTag: spellDocumentTag,
                    wordCount: nil
                )
                if localMisspelled.location != NSNotFound, localMisspelled.length > 0 {
                    targetRange = NSRange(
                        location: candidateRange.location + localMisspelled.location,
                        length: localMisspelled.length
                    )
                    matchedLanguage = lang
                    break
                }
            }
        }

        guard targetRange.location != NSNotFound, targetRange.length > 0, NSMaxRange(targetRange) <= totalLength else {
            return nil
        }

        // If the candidate word is hyphenated (e.g. `какая-тоо`) and checkSpelling flagged only a sub-part,
        // keep targetRange unless the whole hyphenated word has better guesses.
        let misspelledWord = nsText.substring(with: targetRange)
        var rawGuesses: [String] = []

        func collectGuesses(for range: NSRange, in source: String, lang: String?) {
            if let correction = checker.correction(
                forWordRange: range,
                in: source,
                language: lang ?? "",
                inSpellDocumentWithTag: spellDocumentTag
            ), !correction.isEmpty {
                rawGuesses.append(correction)
            }
            if let guesses = checker.guesses(
                forWordRange: range,
                in: source,
                language: lang,
                inSpellDocumentWithTag: spellDocumentTag
            ) {
                rawGuesses.append(contentsOf: guesses)
            }
        }

        // Try matched language + automatic + explicit script languages
        var triedLangs: [String?] = [matchedLanguage] + languageCandidates
        var seenLangKeys = Set<String>()
        triedLangs = triedLangs.filter { lang in
            let key = lang ?? "__auto__"
            return seenLangKeys.insert(key).inserted
        }

        for lang in triedLangs {
            collectGuesses(for: targetRange, in: text, lang: lang)
            if rawGuesses.count >= maxSuggestions { break }
        }

        // Also try isolated word lookup if document lookup returned nothing
        if rawGuesses.isEmpty {
            let localRange = NSRange(location: 0, length: (misspelledWord as NSString).length)
            for lang in triedLangs {
                collectGuesses(for: localRange, in: misspelledWord, lang: lang)
                if rawGuesses.count >= maxSuggestions { break }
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
            language: matchedLanguage,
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

    private static func candidateSpellLanguages(for word: String) -> [String?] {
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
            return [nil, "ru", "ru_RU"]
        }
        if hasLatin && !hasCyrillic {
            return [nil, "en", "en_US"]
        }
        return [nil, "ru", "en"]
    }

    private static func isWordCoreUnit(_ unit: unichar) -> Bool {
        guard let scalar = UnicodeScalar(unit) else { return false }
        return CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar)
    }

    private static func isInnerWordConnector(_ unit: unichar) -> Bool {
        // Straight apostrophe, curly apostrophe, or hyphen inside compound words (`какая-то`, `don't`)
        unit == 0x0027 || unit == 0x2019 || unit == 0x002D
    }
}
