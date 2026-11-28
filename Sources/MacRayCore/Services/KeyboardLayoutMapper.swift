import Carbon
import Foundation

public struct KeyboardLayoutInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let localizedName: String
    public let languageCode: String

    public init(id: String, localizedName: String, languageCode: String) {
        self.id = id
        self.localizedName = localizedName
        self.languageCode = languageCode
    }

    public var shortBadge: String {
        let base = languageCode.split(separator: "-").first.map(String.init) ?? languageCode
        return base.prefix(2).uppercased()
    }
}

/// Physical key position plus shift state, independent of active language.
public struct KeyStrokeSignature: Hashable, Sendable {
    public let keyCode: UInt16
    public let isShifted: Bool

    public init(keyCode: UInt16, isShifted: Bool) {
        self.keyCode = keyCode
        self.isShifted = isShifted
    }
}

/// Pure, immutable mapping table built dynamically via Carbon `UCKeyTranslate`
/// for a specific keyboard layout (`kTISPropertyUnicodeKeyLayoutData`).
public struct KeyboardLayoutTable: Sendable, Equatable {
    public let layoutID: String
    public let languageCode: String
    public let signatureToCharacter: [KeyStrokeSignature: Character]
    public let characterToSignature: [Character: KeyStrokeSignature]

    public init(
        layoutID: String,
        languageCode: String,
        signatureToCharacter: [KeyStrokeSignature: Character]
    ) {
        self.layoutID = layoutID
        self.languageCode = languageCode
        self.signatureToCharacter = signatureToCharacter

        var reverse: [Character: KeyStrokeSignature] = [:]
        // Prefer deterministic lowest keyCode if two keys emit the same glyph.
        for (sig, char) in signatureToCharacter.sorted(by: { lhs, rhs in
            if lhs.key.keyCode != rhs.key.keyCode { return lhs.key.keyCode < rhs.key.keyCode }
            return !lhs.key.isShifted && rhs.key.isShifted
        }) {
            if reverse[char] == nil {
                reverse[char] = sig
            }
        }
        self.characterToSignature = reverse
    }

    /// Converts text from `self` layout into `target` layout using physical keycode equivalence.
    public func convert(_ text: String, to target: KeyboardLayoutTable) -> String {
        var result = String()
        result.reserveCapacity(text.count)

        for char in text {
            if let sig = characterToSignature[char],
               let mapped = target.signatureToCharacter[sig] {
                result.append(mapped)
            } else {
                result.append(char)
            }
        }
        return result
    }
}

/// Dynamic Carbon `UCKeyTranslate` keyboard layout inspector and bidirectional converter.
/// Follows the RuSwitcher pattern: reads `kTISPropertyUnicodeKeyLayoutData` from live macOS input sources.
public final class KeyboardLayoutMapper: Sendable {
    /// Standard ANSI/ISO hardware keycodes covering letters, numbers, and punctuation.
    public static let printableHardwareKeyCodes: [UInt16] = [
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
        21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 37, 38, 39,
        40, 41, 42, 43, 44, 45, 46, 47, 50,
    ]

    public init() {}

    /// Enumerates all currently enabled macOS keyboard layouts on the main thread (TIS requirement).
    @MainActor
    public func installedKeyboardLayouts() -> [KeyboardLayoutInfo] {
        let filter: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: kCFBooleanTrue as Any,
        ]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }

        var results: [KeyboardLayoutInfo] = []
        for source in list {
            guard let id = Self.stringProperty(source, key: kTISPropertyInputSourceID),
                  let name = Self.stringProperty(source, key: kTISPropertyLocalizedName) else {
                continue
            }
            let language = Self.firstLanguage(source) ?? "en"
            results.append(KeyboardLayoutInfo(id: id, localizedName: name, languageCode: language))
        }
        return results
    }

    @MainActor
    public func currentInputSourceInfo() -> KeyboardLayoutInfo? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let id = Self.stringProperty(source, key: kTISPropertyInputSourceID),
              let name = Self.stringProperty(source, key: kTISPropertyLocalizedName) else {
            return nil
        }
        return KeyboardLayoutInfo(id: id, localizedName: name, languageCode: Self.firstLanguage(source) ?? "en")
    }

    @MainActor
    @discardableResult
    public func selectLayout(byID layoutID: String, fallbackLanguageCode: String? = nil) -> Bool {
        let filter: [CFString: Any] = [
            kTISPropertyInputSourceID: layoutID,
        ]
        if let list = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource],
           let source = list.first {
            return TISSelectInputSource(source) == noErr
        }
        guard let fallbackLanguageCode else { return false }
        let normalized = fallbackLanguageCode.lowercased()
        if let match = installedKeyboardLayouts().first(where: {
            $0.languageCode.lowercased() == normalized ||
            $0.languageCode.lowercased().hasPrefix(normalized + "-")
        }) {
            return selectLayout(byID: match.id, fallbackLanguageCode: nil)
        }
        return false
    }

    /// Builds a live `KeyboardLayoutTable` using `UCKeyTranslate` for an installed input source ID.
    @MainActor
    public func buildTable(forLayoutID layoutID: String) -> KeyboardLayoutTable? {
        let filter: [CFString: Any] = [
            kTISPropertyInputSourceID: layoutID,
        ]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource],
              let source = list.first else {
            return nil
        }
        return buildTable(from: source)
    }

    @MainActor
    public func buildTable(forLanguageCode languageCode: String) -> KeyboardLayoutTable? {
        let layouts = installedKeyboardLayouts()
        let normalizedTarget = languageCode.lowercased()
        guard let match = layouts.first(where: {
            $0.languageCode.lowercased() == normalizedTarget ||
            $0.languageCode.lowercased().hasPrefix(normalizedTarget + "-")
        }) else {
            return nil
        }
        return buildTable(forLayoutID: match.id)
    }

    @MainActor
    public func buildTable(from source: TISInputSource) -> KeyboardLayoutTable? {
        guard let id = Self.stringProperty(source, key: kTISPropertyInputSourceID),
              let rawPtr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(rawPtr).takeUnretainedValue() as Data
        let language = Self.firstLanguage(source) ?? "en"
        return Self.buildTable(layoutID: id, languageCode: language, uchrData: layoutData)
    }

    /// Pure `UCKeyTranslate` decoder that operates on any valid `UCKeyboardLayout` (`uchr`) buffer.
    public static func buildTable(
        layoutID: String,
        languageCode: String,
        uchrData: Data
    ) -> KeyboardLayoutTable? {
        guard !uchrData.isEmpty else { return nil }
        var map: [KeyStrokeSignature: Character] = [:]
        let keyboardType = UInt32(LMGetKbdType())

        uchrData.withUnsafeBytes { rawBuffer in
            guard let layoutPtr = rawBuffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else {
                return
            }
            for keyCode in printableHardwareKeyCodes {
                for isShifted in [false, true] {
                    let modifierKeyState: UInt32 = isShifted ? UInt32(shiftKey >> 8) & 0xFF : 0
                    var deadKeyState: UInt32 = 0
                    var actualLength: Int = 0
                    var unicodeChars = [UniChar](repeating: 0, count: 4)

                    let status = UCKeyTranslate(
                        layoutPtr,
                        keyCode,
                        UInt16(kUCKeyActionDisplay),
                        modifierKeyState,
                        keyboardType,
                        OptionBits(kUCKeyTranslateNoDeadKeysBit),
                        &deadKeyState,
                        unicodeChars.count,
                        &actualLength,
                        &unicodeChars
                    )

                    if status == noErr && actualLength == 1 {
                        let str = String(utf16CodeUnits: unicodeChars, count: actualLength)
                        if let ch = str.first {
                            map[KeyStrokeSignature(keyCode: keyCode, isShifted: isShifted)] = ch
                        }
                    }
                }
            }
        }

        guard !map.isEmpty else { return nil }
        return KeyboardLayoutTable(layoutID: layoutID, languageCode: languageCode, signatureToCharacter: map)
    }

    /// Built-in reference ANSI US English table (matches standard Apple `com.apple.keylayout.ABC`).
    /// Used as a reliable fallback when a paired layout is not currently enabled in System Settings or in headless tests.
    public static let referenceUSLayout: KeyboardLayoutTable = {
        let pairs: [(UInt16, Character, Character)] = [
            (0, "a", "A"), (1, "s", "S"), (2, "d", "D"), (3, "f", "F"), (4, "h", "H"),
            (5, "g", "G"), (6, "z", "Z"), (7, "x", "X"), (8, "c", "C"), (9, "v", "V"),
            (11, "b", "B"), (12, "q", "Q"), (13, "w", "W"), (14, "e", "E"), (15, "r", "R"),
            (16, "y", "Y"), (17, "t", "T"), (18, "1", "!"), (19, "2", "@"), (20, "3", "#"),
            (21, "4", "$"), (22, "6", "^"), (23, "5", "%"), (24, "=", "+"), (25, "9", "("),
            (26, "7", "&"), (27, "-", "_"), (28, "8", "*"), (29, "0", ")"), (30, "]", "}"),
            (31, "o", "O"), (32, "u", "U"), (33, "[", "{"), (34, "i", "I"), (35, "p", "P"),
            (37, "l", "L"), (38, "j", "J"), (39, "'", "\""), (40, "k", "K"), (41, ";", ":"),
            (42, "\\", "|"), (43, ",", "<"), (44, "/", "?"), (45, "n", "N"), (46, "m", "M"),
            (47, ".", ">"), (50, "`", "~"),
        ]
        var map: [KeyStrokeSignature: Character] = [:]
        for (code, lower, upper) in pairs {
            map[KeyStrokeSignature(keyCode: code, isShifted: false)] = lower
            map[KeyStrokeSignature(keyCode: code, isShifted: true)] = upper
        }
        return KeyboardLayoutTable(layoutID: "com.apple.keylayout.ABC", languageCode: "en", signatureToCharacter: map)
    }()

    /// Built-in reference Russian - PC / Apple standard ЙЦУКЕН table.
    public static let referenceRussianLayout: KeyboardLayoutTable = {
        let pairs: [(UInt16, Character, Character)] = [
            (0, "ф", "Ф"), (1, "ы", "Ы"), (2, "в", "В"), (3, "а", "А"), (4, "р", "Р"),
            (5, "п", "П"), (6, "я", "Я"), (7, "ч", "Ч"), (8, "с", "С"), (9, "м", "М"),
            (11, "и", "И"), (12, "й", "Й"), (13, "ц", "Ц"), (14, "у", "У"), (15, "к", "К"),
            (16, "н", "Н"), (17, "е", "Е"), (18, "1", "!"), (19, "2", "\""), (20, "3", "№"),
            (21, "4", "%"), (22, "6", ","), (23, "5", ":"), (24, "=", "+"), (25, "9", "("),
            (26, "7", "."), (27, "-", "_"), (28, "8", ";"), (29, "0", ")"), (30, "ъ", "Ъ"),
            (31, "щ", "Щ"), (32, "г", "Г"), (33, "х", "Х"), (34, "ш", "Ш"), (35, "з", "З"),
            (37, "д", "Д"), (38, "о", "О"), (39, "э", "Э"), (40, "л", "Л"), (41, "ж", "Ж"),
            (42, "ё", "Ё"), (43, "б", "Б"), (44, ".", ","), (45, "т", "Т"), (46, "ь", "Ь"),
            (47, "ю", "Ю"), (50, "]", "["),
        ]
        var map: [KeyStrokeSignature: Character] = [:]
        for (code, lower, upper) in pairs {
            map[KeyStrokeSignature(keyCode: code, isShifted: false)] = lower
            map[KeyStrokeSignature(keyCode: code, isShifted: true)] = upper
        }
        return KeyboardLayoutTable(layoutID: "com.apple.keylayout.Russian", languageCode: "ru", signatureToCharacter: map)
    }()

    @MainActor
    private static func stringProperty(_ source: TISInputSource, key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    @MainActor
    private static func firstLanguage(_ source: TISInputSource) -> String? {
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return nil }
        let languages = Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String]
        return languages?.first
    }
}
