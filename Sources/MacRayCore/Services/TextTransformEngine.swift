import Foundation

public enum ListContinuationAction: Equatable, Sendable {
    case none
    case insertPrefix(String)
    case clearEmptyItem(charactersToDelete: Int)
}

public enum AutoSwitchDecision: Equatable, Sendable {
    case keepOriginal
    case convert(convertedWord: String, targetLayoutID: String)
}

/// Pure, zero-side-effect text transformation engine for MacRay Module 1.
public struct TextTransformEngine: Sendable {

    /// Post-factum single-character punctuation repair map (RU/EN layout confusion).
    private static let postFactumSymbolMap: [Character: Character] = [
        "№": "#",
        "#": "№",
        "Э": "\"",
        "э": "'",
        "б": ",",
        "ю": ".",
        "Ж": ":",
        "ж": ";",
        "Х": "[",
        "Ъ": "]",
        "\"": "@",
        ";": "$",
        ":": "^",
        "?": "&",
    ]

    /// High-confidence impossible-in-English Latin sequences that frequently correspond to Russian words on EN layout.
    private static let improbableEnglishClusters: [String] = [
        "ghbd", "zdr", "plh", "ghj", "rfr", "xnj", "djn", "njkm", "dct", "yj",
        "lj", "gj", "pyf", "vj;", "e;", "bkb", "cfv", "rjl", "ntrc", "ckjd",
        "hfcr", "ghjuh", "gjbcr", "jnd", "gfhjk", "cgc", "cgfcb",
    ]

    /// Common Russian vowels & Cyrillic indicators.
    private static let cyrillicVowels: Set<Character> = ["а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я"]
    private static let latinVowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    /// High-confidence 2–4 letter Russian words typed on an English keyboard layout (`EN -> RU`)
    /// that must convert immediately on Space/Enter/punctuation (preserving capitalization, e.g. `Ye` -> `Ну`),
    /// even if macOS dictionaries accept archaic/abbreviation forms (`ye`, `vs`, `kb`, `ns`).
    public static let highConfidenceWrongLayoutRussianTokens: Set<String> = [
        "ye", "lf", "yt", "jy", "ns", "vs", "ds", "bp", "jn", "lj", "pf", "yj", "kb",
        "nfr", "rfr", "xnj", "dct", "tcnm",
    ]

    /// Short everyday English words and tech acronyms that must NEVER be falsely converted to Cyrillic.
    public static let protectedShortEnglishTokens: Set<String> = [
        "ok", "no", "in", "on", "to", "at", "by", "or", "an", "as", "is", "it",
        "if", "of", "do", "go", "so", "up", "we", "me", "my", "he", "be", "us",
        "mac", "git", "api", "url", "http", "https", "com", "org", "net", "app",
        "dmg", "ssh", "sql", "json", "yaml", "xml", "css", "html", "ios", "sdk",
        "cli", "cpu", "gpu", "ram", "ssd", "vpn", "dns", "tcp", "udp", "pdf",
        "png", "jpg", "svg", "zip", "tar", "dev", "pro", "max", "air", "yes",
    ]

    public init() {}

    // MARK: - 1. Code Identifier, Anglicism & Mixed-Script Guard

    /// Returns true if a token looks like code, URL, file path, number, or partial mixed-script word (`привtn`)
    /// that must NEVER be auto-switched behind the user's back.
    public func isProtectedToken(_ word: String) -> Bool {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        // Single character words are never auto-switched.
        if trimmed.count < 2 { return true }

        // URLs, emails, paths, flags, hex numbers
        if trimmed.contains("://") || trimmed.contains("@") || trimmed.contains("/") ||
           trimmed.contains("\\") || trimmed.hasPrefix("--") || trimmed.hasPrefix("0x") {
            return true
        }

        // snake_case or kebab-case with digits or underscores
        if trimmed.contains("_") {
            return true
        }

        // Pure digits or digit-heavy tokens
        let digitCount = trimmed.filter(\.isNumber).count
        if digitCount > 0 && digitCount * 2 >= trimmed.count {
            return true
        }

        // Mixed Cyrillic + Latin inside the same token (e.g., partial-word corruption like `привtn`)
        let hasCyrillic = trimmed.unicodeScalars.contains(where: Self.isCyrillicScalar)
        let hasLatin = trimmed.unicodeScalars.contains(where: Self.isLatinScalar)
        if hasCyrillic && hasLatin {
            return true
        }

        // camelCase or PascalCase code identifier (e.g. `myVariable`, `NSWorkspace`, `camelCaseWord`)
        if isCamelCaseIdentifier(trimmed) {
            return true
        }

        return false
    }

    private func isCamelCaseIdentifier(_ token: String) -> Bool {
        let chars = Array(token)
        guard chars.count >= 3 else { return false }
        // Internal uppercase after a lowercase character (e.g. `macRay`, `myFunc`, `iPhone`)
        for idx in 1..<chars.count {
            if chars[idx].isUppercase && chars[idx - 1].isLowercase {
                return true
            }
        }
        // Prefix acronym + word like `NSWorkspace` or `CGEventTap` (two+ uppercase followed by uppercase+lowercase)
        if chars.count >= 4,
           chars[0].isUppercase && chars[1].isUppercase && chars[2].isUppercase && chars[3].isLowercase {
            return true
        }
        return false
    }

    // MARK: - 2. On-Demand Bidirectional Conversion (Option A) & Live Auto-Switch (Aggressive)

    public func convertWord(
        _ word: String,
        primaryTable: KeyboardLayoutTable,
        secondaryTable: KeyboardLayoutTable
    ) -> (converted: String, targetLayoutID: String) {
        let hasCyrillic = word.unicodeScalars.contains(where: Self.isCyrillicScalar)
        let primaryIsRussian = primaryTable.languageCode.lowercased().hasPrefix("ru")

        if hasCyrillic {
            let source = primaryIsRussian ? primaryTable : secondaryTable
            let target = primaryIsRussian ? secondaryTable : primaryTable
            return (source.convert(word, to: target), target.layoutID)
        } else {
            let source = primaryIsRussian ? secondaryTable : primaryTable
            let target = primaryIsRussian ? primaryTable : secondaryTable
            return (source.convert(word, to: target), target.layoutID)
        }
    }

    /// Evaluates whether a freshly completed word should be automatically converted in **Live Auto-Switch Mode**.
    /// Combines fast-path heuristics with optional dictionary/NSSpellChecker validation (`isValidEN` / `isValidRU`)
    /// so everyday Russian <-> English words are detected instantaneously with near-100% accuracy.
    public func evaluateLiveAutoSwitch(
        word: String,
        mode: SwitcherMode,
        protectCodeIdentifiers: Bool,
        isInProtectedDictionary: Bool,
        primaryTable: KeyboardLayoutTable,
        secondaryTable: KeyboardLayoutTable,
        isValidOriginalInCurrentLanguage: Bool? = nil,
        isValidConvertedInTargetLanguage: Bool? = nil
    ) -> AutoSwitchDecision {
        guard mode == .liveAutoSwitch else { return .keepOriginal }
        guard !isInProtectedDictionary else { return .keepOriginal }
        if protectCodeIdentifiers && isProtectedToken(word) {
            return .keepOriginal
        }
        guard word.count >= 2 else { return .keepOriginal }

        // Guard genuine short English words & tech acronyms against false conversion
        if Self.protectedShortEnglishTokens.contains(word.lowercased()) {
            return .keepOriginal
        }

        let hasCyrillic = word.unicodeScalars.contains(where: Self.isCyrillicScalar)
        let hasLatin = word.unicodeScalars.contains(where: Self.isLatinScalar)

        // Never auto-switch if mixed script (partial word corruption guard like `привtn`)
        if hasCyrillic && hasLatin { return .keepOriginal }

        let (converted, targetLayoutID) = convertWord(
            word,
            primaryTable: primaryTable,
            secondaryTable: secondaryTable
        )
        guard converted != word else { return .keepOriginal }

        // High-confidence 2-letter and short Russian words typed on EN layout (`ye` -> `ну`, `lf` -> `да`, `yt` -> `не`, etc.)
        if hasLatin && !hasCyrillic && Self.highConfidenceWrongLayoutRussianTokens.contains(word.lowercased()) {
            return .convert(convertedWord: converted, targetLayoutID: targetLayoutID)
        }

        // Highest-confidence signal: native macOS NSSpellChecker confirms the typed word is NOT valid
        // in its current language AND the converted word IS a real dictionary word in the target language!
        if let validOrig = isValidOriginalInCurrentLanguage,
           let validConv = isValidConvertedInTargetLanguage {
            if !validOrig && validConv {
                return .convert(convertedWord: converted, targetLayoutID: targetLayoutID)
            }
            // If the original word is already a valid word in its own language, never mangle it!
            if validOrig {
                return .keepOriginal
            }
        }

        guard word.count >= 3 else { return .keepOriginal }

        if hasLatin {
            if shouldSwitchLatinToRussian(original: word, converted: converted) {
                return .convert(convertedWord: converted, targetLayoutID: targetLayoutID)
            }
        } else if hasCyrillic {
            if shouldSwitchRussianToLatin(original: word, converted: converted) {
                return .convert(convertedWord: converted, targetLayoutID: targetLayoutID)
            }
        }

        return .keepOriginal
    }

    /// Evaluates live auto-switching while smartly distinguishing English punctuation keys that represent
    /// Russian letters (`,eltn` → `будет`, `nfr;t` → `также`, `[jhjij` → `хорошо`, `.,rf` → `юбка`,
    /// `cj;fktyb.` → `сожалению`) from genuine trailing sentence punctuation (`ghbdtn,` → `привет,`).
    public func evaluateLiveAutoSwitchSmart(
        word: String,
        mode: SwitcherMode,
        protectCodeIdentifiers: Bool,
        isInProtectedDictionary: Bool,
        primaryTable: KeyboardLayoutTable,
        secondaryTable: KeyboardLayoutTable,
        isValidOriginalFull: Bool?,
        isValidConvertedFull: Bool?,
        isValidOriginalStem: Bool? = nil,
        isValidConvertedStem: Bool? = nil
    ) -> AutoSwitchDecision {
        // 0. High-confidence 2-letter/short Russian whitelist with trailing sentence punctuation (e.g. `ye,` -> `ну,`,
        // `Lf,` -> `Да,`, `yj,` -> `но,`) must ALWAYS preserve trailing `,` / `.` rather than letting `,` convert into `б` (`нуб`/`даб`).
        if let last = word.last, (last == "," || last == "."), word.count >= 3 {
            let stem = String(word.dropLast())
            let stemHasLatin = stem.unicodeScalars.contains(where: Self.isLatinScalar)
            let stemHasCyrillic = stem.unicodeScalars.contains(where: Self.isCyrillicScalar)
            if stemHasLatin && !stemHasCyrillic && Self.highConfidenceWrongLayoutRussianTokens.contains(stem.lowercased()) {
                let stemDecision = evaluateLiveAutoSwitch(
                    word: stem,
                    mode: mode,
                    protectCodeIdentifiers: protectCodeIdentifiers,
                    isInProtectedDictionary: isInProtectedDictionary,
                    primaryTable: primaryTable,
                    secondaryTable: secondaryTable,
                    isValidOriginalInCurrentLanguage: isValidOriginalStem,
                    isValidConvertedInTargetLanguage: isValidConvertedStem
                )
                if case let .convert(convertedStem, targetLayoutID) = stemDecision {
                    return .convert(convertedWord: convertedStem + String(last), targetLayoutID: targetLayoutID)
                }
            }
        }

        // 1. Dictionary-confirmed full token first (handles `,eltn` -> `будет`, `nfr;t` -> `также`,
        // `[jhjij` -> `хорошо`, `.,rf` -> `юбка`, `cj;fktyb.` -> `сожалению`).
        if isValidOriginalFull == false && isValidConvertedFull == true {
            return evaluateLiveAutoSwitch(
                word: word,
                mode: mode,
                protectCodeIdentifiers: protectCodeIdentifiers,
                isInProtectedDictionary: isInProtectedDictionary,
                primaryTable: primaryTable,
                secondaryTable: secondaryTable,
                isValidOriginalInCurrentLanguage: isValidOriginalFull,
                isValidConvertedInTargetLanguage: isValidConvertedFull
            )
        }

        // 2. If word ends with trailing `,` or `.` (e.g. `ghbdtn,` -> `привет,`) and full conversion (`приветб`)
        // is NOT a valid word while the stem (`привет`) IS valid, convert the stem and preserve trailing punctuation!
        if let last = word.last, (last == "," || last == "."), word.count >= 3,
           isValidConvertedFull != true,
           isValidOriginalStem == false && isValidConvertedStem == true {
            let stem = String(word.dropLast())
            let stemDecision = evaluateLiveAutoSwitch(
                word: stem,
                mode: mode,
                protectCodeIdentifiers: protectCodeIdentifiers,
                isInProtectedDictionary: isInProtectedDictionary,
                primaryTable: primaryTable,
                secondaryTable: secondaryTable,
                isValidOriginalInCurrentLanguage: isValidOriginalStem,
                isValidConvertedInTargetLanguage: isValidConvertedStem
            )
            if case let .convert(convertedStem, targetLayoutID) = stemDecision {
                return .convert(convertedWord: convertedStem + String(last), targetLayoutID: targetLayoutID)
            }
        }

        // 3. Heuristic fallback on full token (then stem if trailing `,`/`.`)
        let fullDecision = evaluateLiveAutoSwitch(
            word: word,
            mode: mode,
            protectCodeIdentifiers: protectCodeIdentifiers,
            isInProtectedDictionary: isInProtectedDictionary,
            primaryTable: primaryTable,
            secondaryTable: secondaryTable,
            isValidOriginalInCurrentLanguage: isValidOriginalFull,
            isValidConvertedInTargetLanguage: isValidConvertedFull
        )
        if case .convert = fullDecision {
            return fullDecision
        }

        if let last = word.last, (last == "," || last == "."), word.count >= 3 {
            let stem = String(word.dropLast())
            let stemDecision = evaluateLiveAutoSwitch(
                word: stem,
                mode: mode,
                protectCodeIdentifiers: protectCodeIdentifiers,
                isInProtectedDictionary: isInProtectedDictionary,
                primaryTable: primaryTable,
                secondaryTable: secondaryTable,
                isValidOriginalInCurrentLanguage: isValidOriginalStem,
                isValidConvertedInTargetLanguage: isValidConvertedStem
            )
            if case let .convert(convertedStem, targetLayoutID) = stemDecision {
                return .convert(convertedWord: convertedStem + String(last), targetLayoutID: targetLayoutID)
            }
        }

        return .keepOriginal
    }

    private func shouldSwitchLatinToRussian(original: String, converted: String) -> Bool {
        let lowerOrig = original.lowercased()
        let lowerConv = converted.lowercased()

        // If the converted Russian word is in our known Russian vocabulary, switch immediately!
        if DictionaryStore.builtInProtectedWords.contains(lowerConv) {
            return true
        }

        // Non-letter punctuation mixed into a Latin word that maps cleanly to Russian letters (e.g., `,` -> `б`, `.` -> `ю`, `;` -> `ж`, `[` -> `х`, `]` -> `ъ`, `'` -> `э`)
        let origHasPunctInsideLetters = lowerOrig.contains(where: { ",.;'[]`".contains($0) })
        let convIsPureCyrillic = lowerConv.allSatisfy { ch in
            ch.unicodeScalars.allSatisfy(Self.isCyrillicScalar)
        }
        if origHasPunctInsideLetters && convIsPureCyrillic && lowerConv.contains(where: { Self.cyrillicVowels.contains($0) }) {
            return true
        }

        // Known improbable English clusters (like `ghbdtn` -> `привет`, `rfr` -> `как`)
        if Self.improbableEnglishClusters.contains(where: { lowerOrig.hasPrefix($0) }) && convIsPureCyrillic {
            return true
        }

        // Zero English vowels in a >= 4-letter Latin word whose Cyrillic conversion has a normal vowel ratio
        let origLetters = lowerOrig.filter(\.isLetter)
        let origVowels = origLetters.filter { Self.latinVowels.contains($0) }.count
        let convVowels = lowerConv.filter { Self.cyrillicVowels.contains($0) }.count
        if origLetters.count >= 4 && origVowels == 0 && convIsPureCyrillic && convVowels >= 1 {
            return true
        }

        return false
    }

    private func shouldSwitchRussianToLatin(original: String, converted: String) -> Bool {
        let lowerConv = converted.lowercased()
        if DictionaryStore.builtInProtectedWords.contains(lowerConv) {
            return true
        }
        // Only switch Cyrillic -> Latin when converted word is clean ASCII letters with English vowels
        // and the original Cyrillic has impossible clusters (like `руддщ` -> `hello` has `ддщ` or 0 Cyrillic vowels).
        let convIsPureLatin = lowerConv.allSatisfy { $0.isASCII && $0.isLetter }
        guard convIsPureLatin else { return false }

        let lowerOrig = original.lowercased()
        let origVowels = lowerOrig.filter { Self.cyrillicVowels.contains($0) }.count
        let convVowels = lowerConv.filter { Self.latinVowels.contains($0) }.count
        if lowerOrig.count >= 4 && origVowels == 0 && convVowels >= 1 {
            return true
        }
        let impossibleCyrillic = ["ддщ", "щкд", "цщк", "ьфс", "гьш", "шзр", "пше"]
        if impossibleCyrillic.contains(where: { lowerOrig.contains($0) }) && convVowels >= 1 {
            return true
        }
        return false
    }

    // MARK: - 3. Post-Factum Symbol Fix

    /// Fixes a single mistyped layout symbol (e.g., `№` -> `#`, `Э` -> `"`, `б` -> `,`).
    public func fixPostFactumSymbol(_ char: Character) -> Character? {
        Self.postFactumSymbolMap[char]
    }

    /// Fixes the last character of a string if it matches a known mistyped layout symbol.
    public func fixTrailingSymbol(in text: String) -> String? {
        guard let last = text.last, let fixed = fixPostFactumSymbol(last) else {
            return nil
        }
        return String(text.dropLast()) + String(fixed)
    }

    // MARK: - 4. Sticky Shift Correction (`ПРивет` -> `Привет`)

    /// Fixes accidental double capital letters at the start of a word (`ПРивет` -> `Привет`, `THis` -> `This`),
    /// even when surrounded by punctuation (e.g. `ПРивет,` -> `Привет,`).
    /// Preserves all-caps acronyms (`USA`, `API`, `СССР`), two-letter abbreviations (`РФ`, `PR`),
    /// and known mixed-case brand/code tokens (`macOS`, `iPhone`, `NSWindow`).
    public func fixStickyShift(in word: String) -> String? {
        let edgePunctuation = CharacterSet(charactersIn: ".,!?:;()[]{}\"'«»…")
        var scalars = Array(word.unicodeScalars)
        guard !scalars.isEmpty else { return nil }

        var leading = ""
        while let first = scalars.first, edgePunctuation.contains(first) {
            leading.unicodeScalars.append(first)
            scalars.removeFirst()
        }
        var trailing = ""
        while let last = scalars.last, edgePunctuation.contains(last) {
            trailing.unicodeScalars.insert(last, at: trailing.unicodeScalars.startIndex)
            scalars.removeLast()
        }

        let core = String(String.UnicodeScalarView(scalars))
        let chars = Array(core)
        guard chars.count >= 3 else { return nil }

        // Must start with two uppercase letters followed by at least one lowercase letter.
        guard chars[0].isLetter && chars[0].isUppercase,
              chars[1].isLetter && chars[1].isUppercase,
              chars[2].isLetter && chars[2].isLowercase else {
            return nil
        }

        // Rest of core word must be lowercase letters (or hyphen/apostrophe) so we never break `NSWindow` or `URLSession`.
        let tail = chars[2...]
        guard tail.allSatisfy({ ($0.isLetter && $0.isLowercase) || $0 == "-" || $0 == "'" }) else {
            return nil
        }

        let fixedSecond = String(chars[1]).lowercased()
        return leading + String(chars[0]) + fixedSecond + String(chars[2...]) + trailing
    }

    // MARK: - 5. Case Cycler (`lowercase` -> `UPPERCASE` -> `Title Case`)

    public func cycleCase(of text: String, locale: Locale = .current) -> String {
        guard !text.isEmpty else { return text }

        let lower = text.lowercased(with: locale)
        let upper = text.uppercased(with: locale)
        let title = toTitleCase(text, locale: locale)

        if text == lower && lower != upper {
            return upper
        } else if text == upper && upper != title {
            return title
        } else {
            return lower
        }
    }

    public func toTitleCase(_ text: String, locale: Locale = .current) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        var shouldCapitalizeNext = true

        for char in text {
            if char.isLetter {
                if shouldCapitalizeNext {
                    result.append(String(char).uppercased(with: locale))
                    shouldCapitalizeNext = false
                } else {
                    result.append(String(char).lowercased(with: locale))
                }
            } else {
                result.append(char)
                if char.isWhitespace || char == "-" || char == "/" || char == "(" {
                    shouldCapitalizeNext = true
                }
            }
        }
        return result
    }

    // MARK: - 6. List Auto-Continuation (`1. `, `- `, `* `)

    public func evaluateListContinuation(currentLine: String) -> ListContinuationAction {
        // Capture leading indentation
        let indent = String(currentLine.prefix(while: { $0 == " " || $0 == "\t" }))
        let trimmed = String(currentLine.dropFirst(indent.count))

        // Unordered list: `- ` or `* `
        for bullet in ["- ", "* "] {
            if trimmed.hasPrefix(bullet) {
                let body = trimmed.dropFirst(bullet.count).trimmingCharacters(in: .whitespaces)
                if body.isEmpty {
                    return .clearEmptyItem(charactersToDelete: indent.count + bullet.count)
                }
                return .insertPrefix("\n" + indent + bullet)
            }
        }

        // Ordered list: `1. `, `2. `, ...
        let digits = trimmed.prefix(while: \.isNumber)
        if !digits.isEmpty, let number = Int(digits) {
            let afterDigits = trimmed.dropFirst(digits.count)
            if afterDigits.hasPrefix(". ") {
                let body = afterDigits.dropFirst(2).trimmingCharacters(in: .whitespaces)
                if body.isEmpty {
                    return .clearEmptyItem(charactersToDelete: indent.count + digits.count + 2)
                }
                return .insertPrefix("\n" + indent + "\(number + 1). ")
            }
        }

        return .none
    }

    // MARK: - 7. Deterministic Punctuation & Typography Cleanup

    public func polishPunctuationAndSpacing(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }

        let isRussian = text.unicodeScalars.contains(where: Self.isCyrillicScalar)
        text = text.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\s+([,.;:!?])"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"([,.;:!?])([\p{L}])"#, with: "$1 $2", options: .regularExpression)
        text = text.replacingOccurrences(of: #" -+ "#, with: " — ", options: .regularExpression)
        if isRussian {
            text = text.replacingOccurrences(of: #""([^"]+)""#, with: "«$1»", options: .regularExpression)
        }

        let words = text.split(separator: " ", omittingEmptySubsequences: false).map { token -> String in
            let str = String(token)
            return fixStickyShift(in: str) ?? str
        }
        text = words.joined(separator: " ")

        var result = ""
        result.reserveCapacity(text.count)
        var capitalizeNext = true
        for char in text {
            if capitalizeNext && char.isLetter {
                result.append(String(char).uppercased())
                capitalizeNext = false
            } else {
                result.append(char)
                if char == "." || char == "!" || char == "?" || char == "\n" {
                    capitalizeNext = true
                }
            }
        }
        return result
    }

    // MARK: - Unicode Helpers

    public static func isCyrillicScalar(_ scalar: Unicode.Scalar) -> Bool {
        (0x0400...0x04FF).contains(scalar.value) || (0x0500...0x052F).contains(scalar.value)
    }

    public static func isLatinScalar(_ scalar: Unicode.Scalar) -> Bool {
        (0x0041...0x005A).contains(scalar.value) || (0x0061...0x007A).contains(scalar.value)
    }
}
