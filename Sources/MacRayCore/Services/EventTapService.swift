import AppKit
import ApplicationServices
import Carbon
import CoreGraphics
import Foundation
import os

public enum MacRaySyntheticEventTag {
    /// ASCII "MCRY" (`0x4D435259`) attached to `eventSourceUserData` on every synthetic event
    /// so the CGEventTap callback immediately ignores our own output and never enters an infinite loop.
    public static let value: Int64 = 0x4D435259
}

public enum HotkeyAction: Sendable, Equatable {
    case convertLastWordOrSelection
    case postFactumSymbolFix
    case cycleSelectionCase
    case quickAddWordToDictionary
    case openTranslatorPopover
    case openInlineSelectionBar
    case openInlineReadMode
    case runInlineFixAction
    case runInlineShorterAction
    case inlineOverlayConfirm
    case inlineOverlayEscape
}

public struct KeyTapConfigSnapshot: Sendable {
    public var isMasterEnabled: Bool
    public var switcherMode: SwitcherMode
    public var stickyShiftCorrectionEnabled: Bool
    public var postFactumSymbolFixEnabled: Bool
    public var caseCyclerEnabled: Bool
    public var listAutoContinuationEnabled: Bool
    public var protectCodeIdentifiers: Bool
    public var convertWordHotkey: HotkeyBinding
    public var symbolFixHotkey: HotkeyBinding
    public var caseCycleHotkey: HotkeyBinding
    public var quickAddDictionaryHotkey: HotkeyBinding
    public var translateHotkey: HotkeyBinding
    public var inlineBarHotkey: HotkeyBinding
    public var inlineReadHotkey: HotkeyBinding
    public var inlineFixHotkey: HotkeyBinding
    public var inlineShorterHotkey: HotkeyBinding

    public init(from settings: MacRaySettings) {
        self.isMasterEnabled = settings.isMasterEnabled
        self.switcherMode = settings.switcherMode
        self.stickyShiftCorrectionEnabled = settings.stickyShiftCorrectionEnabled
        self.postFactumSymbolFixEnabled = settings.postFactumSymbolFixEnabled
        self.caseCyclerEnabled = settings.caseCyclerEnabled
        self.listAutoContinuationEnabled = settings.listAutoContinuationEnabled
        self.protectCodeIdentifiers = settings.protectCodeIdentifiers
        self.convertWordHotkey = settings.convertWordHotkey
        self.symbolFixHotkey = settings.symbolFixHotkey
        self.caseCycleHotkey = settings.caseCycleHotkey
        self.quickAddDictionaryHotkey = settings.quickAddDictionaryHotkey
        self.translateHotkey = settings.translateHotkey
        self.inlineBarHotkey = settings.inlineBarHotkey
        self.inlineReadHotkey = settings.inlineReadHotkey
        self.inlineFixHotkey = settings.inlineFixHotkey
        self.inlineShorterHotkey = settings.inlineShorterHotkey
    }
}

/// Pure, synchronous state machine for in-memory word & line tracking (NEVER persisted to disk).
/// Tracks exact word boundaries, backspace edits, cursor resets on mouse clicks, arrow keys, and Cmd shortcuts.
public struct VolatileTypingBuffer: Sendable {
    private(set) public var currentWord: String = ""
    private(set) public var currentLine: String = ""
    private(set) public var lastCommittedWord: String = ""
    private(set) public var lastBoundaryCharacter: Character?
    private(set) public var lastConversionOriginal: String?
    private(set) public var lastConversionResult: String?

    private static let maxWordLength = 128
    private static let maxLineLength = 512

    public init() {}

    public mutating func clearAll() {
        currentWord.removeAll(keepingCapacity: false)
        currentLine.removeAll(keepingCapacity: false)
        lastCommittedWord.removeAll(keepingCapacity: false)
        lastBoundaryCharacter = nil
        clearConversionRevertState()
    }

    public mutating func clearConversionRevertState() {
        lastConversionOriginal = nil
        lastConversionResult = nil
    }

    public mutating func appendCharacter(_ char: Character) {
        if char == "\n" || char == "\r" {
            if !currentWord.isEmpty {
                lastCommittedWord = currentWord
                lastBoundaryCharacter = "\n"
            }
            currentWord = ""
            currentLine = ""
            return
        }

        if char.isWhitespace || Self.isHardWordBoundaryPunctuation(char) {
            if !currentWord.isEmpty {
                lastCommittedWord = currentWord
                lastBoundaryCharacter = char
            }
            currentWord = ""
            appendToLine(char)
            return
        }

        if currentWord.count >= Self.maxWordLength {
            currentWord.removeFirst()
        }
        currentWord.append(char)
        lastBoundaryCharacter = nil
        appendToLine(char)
        clearConversionRevertState()
    }

    public mutating func handleBackspace() {
        if !currentWord.isEmpty {
            currentWord.removeLast()
            if !currentLine.isEmpty {
                currentLine.removeLast()
            }
            clearConversionRevertState()
        } else {
            // User pressed Backspace after a Space/punctuation boundary flushed the previous word:
            // cleanly reset the active word buffer instead of resurrecting stale committed characters
            // that could merge with new typing or miscount backspaces.
            currentWord.removeAll(keepingCapacity: false)
            lastCommittedWord.removeAll(keepingCapacity: false)
            lastBoundaryCharacter = nil
            if !currentLine.isEmpty {
                currentLine.removeLast()
            }
            clearConversionRevertState()
        }
    }

    public mutating func recordWordReplacement(original: String, replacement: String, hadBoundary: Character? = nil) {
        lastConversionOriginal = original
        lastConversionResult = replacement
        lastCommittedWord = replacement
        lastBoundaryCharacter = hadBoundary
        currentWord = hadBoundary == nil ? replacement : ""
    }

    public func activeOrLastWord() -> String {
        !currentWord.isEmpty ? currentWord : lastCommittedWord
    }

    /// Characters that always terminate a word on BOTH EN and RU layouts (note: `,`, `.`, `;`, `'`, `[`, `]`
    /// are intentionally EXCLUDED because on an EN layout they represent Russian letters `б`, `ю`, `ж`, `э`, `х`, `ъ`!).
    /// `/` is included so typing `/word` resets the buffer cleanly and never leaves a leading character behind.
    public static func isHardWordBoundaryPunctuation(_ char: Character) -> Bool {
        char == "!" || char == "?" || char == ")" || char == "(" || char == "\t"
            || char == "/" || char == "\\" || char == "=" || char == "+" || char == "|"
    }

    /// Exact UTF-16 backspace count needed to delete `word` plus optional trailing `boundaryChar`.
    public static func backspaceCountForReplacement(word: String, boundaryChar: Character?) -> Int {
        word.utf16.count + (boundaryChar.map { String($0).utf16.count } ?? 0)
    }

    private mutating func appendToLine(_ char: Character) {
        if currentLine.count >= Self.maxLineLength {
            currentLine.removeFirst()
        }
        currentLine.append(char)
    }
}

/// Low-latency C-callback bridge holding the CFMachPort safely for `tapDisabledByTimeout` recovery.
final class EventTapCallbackBridge: @unchecked Sendable {
    struct TapHandles: @unchecked Sendable {
        var tapPort: CFMachPort?
        var runLoopSource: CFRunLoopSource?
    }

    struct State: Sendable {
        var handles: TapHandles = TapHandles()
        var config: KeyTapConfigSnapshot
        var rightOptionPressedAlone: Bool = false
        var inlineOverlayActive: Bool = false
    }

    let lock: OSAllocatedUnfairLock<State>
    let secureInputGuard: any SecureInputChecking
    let onEvent: @Sendable (IncomingTapEvent) -> Void
    let onHotkey: @Sendable (HotkeyAction) -> Void

    init(
        config: KeyTapConfigSnapshot,
        secureInputGuard: any SecureInputChecking,
        onEvent: @escaping @Sendable (IncomingTapEvent) -> Void,
        onHotkey: @escaping @Sendable (HotkeyAction) -> Void
    ) {
        self.lock = OSAllocatedUnfairLock(initialState: State(handles: TapHandles(), config: config))
        self.secureInputGuard = secureInputGuard
        self.onEvent = onEvent
        self.onHotkey = onHotkey
    }

    func updateConfig(_ config: KeyTapConfigSnapshot) {
        lock.withLock { $0.config = config }
    }

    func updateInlineOverlayActive(_ active: Bool) {
        lock.withLock { $0.inlineOverlayActive = active }
    }

    func setTapHandles(_ handles: TapHandles) {
        lock.withLock { $0.handles = handles }
    }

    func takeTapHandles() -> TapHandles {
        lock.withLock { state in
            let current = state.handles
            state.handles = TapHandles()
            return current
        }
    }

    func handleCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // 1. Automatically re-enable tap if macOS disabled it due to timeout or user input,
        // and reset transient state so no stale keystrokes survive a tap pause.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let handles = lock.withLock { state -> TapHandles in
                state.rightOptionPressedAlone = false
                return state.handles
            }
            if let port = handles.tapPort {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            onEvent(.clearBufferForFocusChange)
            return Unmanaged.passUnretained(event)
        }

        // 2. Immediately bypass all our own synthetic events to prevent infinite feedback loops.
        if event.getIntegerValueField(.eventSourceUserData) == MacRaySyntheticEventTag.value {
            return Unmanaged.passUnretained(event)
        }

        // 3. Snapshot config & inline overlay state.
        let (config, inlineOverlayActive) = lock.withLock { ($0.config, $0.inlineOverlayActive) }
        if !config.isMasterEnabled && !inlineOverlayActive {
            return Unmanaged.passUnretained(event)
        }

        // 4. Strictly bypass all interception inside secure/password fields.
        if secureInputGuard.currentSnapshot().isProtectedPasswordContext {
            onEvent(.clearBufferForSecureInput)
            return Unmanaged.passUnretained(event)
        }

        // 5. Mouse click invalidates current word tracking (caret moved).
        if type == .leftMouseDown || type == .rightMouseDown {
            lock.withLock { $0.rightOptionPressedAlone = false }
            onEvent(.clearBufferForFocusChange)
            return Unmanaged.passUnretained(event)
        }

        // 5b. Support standalone Right Option (`keyCode == 61`) tap on clean release without interfering with Option+Key combos.
        if type == .flagsChanged {
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags
            let otherModifiers: CGEventFlags = [.maskCommand, .maskControl, .maskShift]
            if keyCode == 61 { // kVK_RightOption
                let isOptionDown = flags.contains(.maskAlternate)
                if isOptionDown && flags.intersection(otherModifiers).isEmpty {
                    lock.withLock { $0.rightOptionPressedAlone = true }
                } else if !isOptionDown {
                    let shouldFire = lock.withLock { state -> Bool in
                        let armed = state.rightOptionPressedAlone
                        state.rightOptionPressedAlone = false
                        return armed
                    }
                    if shouldFire,
                       let matchedAction = Self.matchHotkey(keyCode: 61, modifiers: [.rightOptionOnly], config: config) {
                        onHotkey(matchedAction)
                    }
                }
            } else {
                lock.withLock { $0.rightOptionPressedAlone = false }
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        // Any regular keyDown cancels a pending standalone Right Option tap so Option+Key shortcuts still work normally.
        lock.withLock { $0.rightOptionPressedAlone = false }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let modifiers = Self.extractModifiers(from: flags)

        // 5c. When the non-activating Liquid Glass inline bar is open, intercept ⌘↩ (Replace/Copy)
        // and Esc (Cancel/Dismiss) cleanly so focus stays in the source app without triggering app send shortcuts.
        if inlineOverlayActive {
            if keyCode == 53 && modifiers.isEmpty { // Escape
                onHotkey(.inlineOverlayEscape)
                return nil
            }
            if (keyCode == 36 || keyCode == 76) && modifiers == [.command] { // ⌘↩
                onHotkey(.inlineOverlayConfirm)
                return nil
            }
        }

        guard config.isMasterEnabled else {
            return Unmanaged.passUnretained(event)
        }

        // 6. Check global MacRay hotkeys first and consume the triggering keyDown.
        if let matchedAction = Self.matchHotkey(keyCode: keyCode, modifiers: modifiers, config: config) {
            onHotkey(matchedAction)
            return nil
        }

        // 7. Ignore Command/Control app shortcuts (e.g. Cmd+A, Cmd+C, Cmd+V, Cmd+X, Cmd+Z) and reset buffer.
        if flags.contains(.maskCommand) || flags.contains(.maskControl) {
            onEvent(.clearBufferForFocusChange)
            return Unmanaged.passUnretained(event)
        }

        // 8. Forward printable character or navigation/backspace/return to FIFO actor stream.
        if keyCode == 51 { // kVK_Delete (Backspace)
            onEvent(.backspace)
            return Unmanaged.passUnretained(event)
        }
        if keyCode == 117 { // kVK_ForwardDelete
            onEvent(.clearBufferForFocusChange)
            return Unmanaged.passUnretained(event)
        }
        if keyCode == 36 || keyCode == 76 { // Return / Enter
            onEvent(.returnKey)
            return Unmanaged.passUnretained(event)
        }
        if keyCode == 48 { // Tab (word boundary)
            onEvent(.character("\t"))
            return Unmanaged.passUnretained(event)
        }
        if [123, 124, 125, 126, 53, 115, 119, 116, 121].contains(keyCode) { // Arrows, Escape, Home, End, PgUp, PgDn
            onEvent(.clearBufferForFocusChange)
            return Unmanaged.passUnretained(event)
        }

        var unicodeLength: Int = 0
        var unicodeBuffer = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &unicodeLength, unicodeString: &unicodeBuffer)
        if unicodeLength > 0 {
            let text = String(utf16CodeUnits: unicodeBuffer, count: unicodeLength)
            if let char = text.first {
                onEvent(.character(char))
            }
        }

        return Unmanaged.passUnretained(event)
    }

    static func extractModifiers(from flags: CGEventFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.maskCommand) { result.insert(.command) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskControl) { result.insert(.control) }
        if flags.contains(.maskShift) { result.insert(.shift) }
        return result
    }

    static func matchHotkey(keyCode: UInt16, modifiers: KeyModifiers, config: KeyTapConfigSnapshot) -> HotkeyAction? {
        func matches(_ binding: HotkeyBinding) -> Bool {
            binding.keyCode == keyCode && binding.modifiers == modifiers
        }
        if matches(config.convertWordHotkey) { return .convertLastWordOrSelection }
        if config.postFactumSymbolFixEnabled && matches(config.symbolFixHotkey) { return .postFactumSymbolFix }
        if config.caseCyclerEnabled && matches(config.caseCycleHotkey) { return .cycleSelectionCase }
        if matches(config.quickAddDictionaryHotkey) { return .quickAddWordToDictionary }
        if matches(config.inlineBarHotkey) { return .openInlineSelectionBar }
        if matches(config.inlineReadHotkey) { return .openInlineReadMode }
        if matches(config.inlineFixHotkey) { return .runInlineFixAction }
        if matches(config.inlineShorterHotkey) { return .runInlineShorterAction }
        if matches(config.translateHotkey) { return .openTranslatorPopover }
        return nil
    }
}

public enum IncomingTapEvent: Sendable {
    case character(Character)
    case backspace
    case returnKey
    case clearBufferForSecureInput
    case clearBufferForFocusChange
}

/// Actor-isolated `CGEventTap` controller with strict FIFO event ordering,
/// hybrid paced-backspace + safe clipboard/Unicode replacement pipeline,
/// system-dictionary-backed Smart Auto-Switch, and anti-loop synthetic tagging (`0x4D435259`).
public actor EventTapService {
    public private(set) var isRunning: Bool = false
    public private(set) var isInSecureField: Bool = false

    private var config: KeyTapConfigSnapshot
    private var buffer = VolatileTypingBuffer()
    private var bridge: EventTapCallbackBridge?
    private var eventStreamContinuation: AsyncStream<IncomingTapEvent>.Continuation?
    private var eventConsumerTask: Task<Void, Never>?

    private var primaryTable: KeyboardLayoutTable = KeyboardLayoutMapper.referenceUSLayout
    private var secondaryTable: KeyboardLayoutTable = KeyboardLayoutMapper.referenceRussianLayout

    private let transformEngine = TextTransformEngine()
    private let secureInputGuard: any SecureInputChecking
    private let clipboardService: ClipboardService
    private let dictionaryStore: DictionaryStore
    private let perAppLayoutService: PerAppLayoutService
    private let layoutMapper: KeyboardLayoutMapper

    private var isSynthesizingReplacement: Bool = false
    private var lastAutoSwitchTimestamp: Date = .distantPast
    private var hotkeyHandler: (@Sendable (HotkeyAction, String) async -> Void)?
    private var secureStateObserver: (@Sendable (Bool) async -> Void)?
    private var inProcessTextReplacer: (@Sendable (Int, String) async -> Bool)?

    public init(
        settings: MacRaySettings,
        secureInputGuard: any SecureInputChecking = SystemSecureInputGuard(),
        clipboardService: ClipboardService,
        dictionaryStore: DictionaryStore,
        perAppLayoutService: PerAppLayoutService,
        layoutMapper: KeyboardLayoutMapper = KeyboardLayoutMapper()
    ) {
        self.config = KeyTapConfigSnapshot(from: settings)
        self.secureInputGuard = secureInputGuard
        self.clipboardService = clipboardService
        self.dictionaryStore = dictionaryStore
        self.perAppLayoutService = perAppLayoutService
        self.layoutMapper = layoutMapper
    }

    public func setHotkeyHandler(_ handler: @escaping @Sendable (HotkeyAction, String) async -> Void) {
        self.hotkeyHandler = handler
    }

    public func setSecureStateObserver(_ observer: @escaping @Sendable (Bool) async -> Void) {
        self.secureStateObserver = observer
    }

    /// Optional atomic in-process text replacer used when MacRay's own `NSTextView` is focused,
    /// eliminating any timing race between synthetic CGEvent backspaces and macOS spellcheck/autocorrect.
    public func setInProcessTextReplacer(_ replacer: @escaping @Sendable (Int, String) async -> Bool) {
        self.inProcessTextReplacer = replacer
    }

    /// Resets the typing buffer when the user manually changes keyboard layout (ignoring our own recent auto-switches).
    public func handleExternalInputSourceChanged() {
        if Date().timeIntervalSince(lastAutoSwitchTimestamp) > 0.35 {
            buffer.clearAll()
        }
    }

    public func updateSettings(_ settings: MacRaySettings) {
        let snapshot = KeyTapConfigSnapshot(from: settings)
        self.config = snapshot
        bridge?.updateConfig(snapshot)
    }

    public func setInlineOverlayActive(_ active: Bool) {
        bridge?.updateInlineOverlayActive(active)
    }

    public func refreshLayoutTables(primaryLang: String, secondaryLang: String) async {
        let (pTable, sTable) = await MainActor.run {
            let p = layoutMapper.buildTable(forLanguageCode: primaryLang) ?? KeyboardLayoutMapper.referenceUSLayout
            let s = layoutMapper.buildTable(forLanguageCode: secondaryLang) ?? KeyboardLayoutMapper.referenceRussianLayout
            return (p, s)
        }
        self.primaryTable = pTable
        self.secondaryTable = sTable
    }

    public func currentWordSnapshot() -> String {
        buffer.activeOrLastWord()
    }

    public func resetTypingBuffer() {
        buffer.clearAll()
    }

    /// Starts the `.cghidEventTap` listener and strict FIFO consumer stream if Accessibility permission is granted.
    @discardableResult
    public func start() async -> Bool {
        guard !isRunning else { return true }
        guard AXIsProcessTrusted() else { return false }

        // Strict FIFO AsyncStream guarantees fast keystrokes are NEVER reordered!
        let (stream, continuation) = AsyncStream<IncomingTapEvent>.makeStream(bufferingPolicy: .unbounded)
        self.eventStreamContinuation = continuation
        self.eventConsumerTask = Task { [weak self] in
            for await event in stream {
                guard let self, !Task.isCancelled else { break }
                await self.processIncomingEvent(event)
            }
        }

        let bridge = EventTapCallbackBridge(
            config: config,
            secureInputGuard: secureInputGuard,
            onEvent: { event in
                continuation.yield(event)
            },
            onHotkey: { [weak self] action in
                Task { await self?.processHotkey(action) }
            }
        )

        let eventMask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue)

        let userInfo = Unmanaged.passRetained(bridge).toOpaque()
        let callback: CGEventTapCallBack = { proxy, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let bridgeInstance = Unmanaged<EventTapCallbackBridge>.fromOpaque(refcon).takeUnretainedValue()
            return bridgeInstance.handleCallback(proxy: proxy, type: type, event: event)
        }

        let created = await MainActor.run { () -> Bool in
            guard let port = CGEvent.tapCreate(
                tap: .cghidEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: eventMask,
                callback: callback,
                userInfo: userInfo
            ) else {
                Unmanaged<EventTapCallbackBridge>.fromOpaque(userInfo).release()
                return false
            }

            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
            bridge.setTapHandles(.init(tapPort: port, runLoopSource: source))
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            return true
        }

        if created {
            self.bridge = bridge
            self.isRunning = true
        } else {
            continuation.finish()
            eventConsumerTask?.cancel()
            eventStreamContinuation = nil
            eventConsumerTask = nil
        }
        return created
    }

    public func stop() async {
        guard isRunning, let currentBridge = bridge else { return }
        self.bridge = nil
        self.isRunning = false
        eventStreamContinuation?.finish()
        eventStreamContinuation = nil
        eventConsumerTask?.cancel()
        eventConsumerTask = nil
        buffer.clearAll()

        await MainActor.run {
            let handles = currentBridge.takeTapHandles()
            if let port = handles.tapPort {
                CGEvent.tapEnable(tap: port, enable: false)
                CFMachPortInvalidate(port)
            }
            if let source = handles.runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            // Balance the passRetained from start().
            Unmanaged.passUnretained(currentBridge).release()
        }
    }

    // MARK: - Strict FIFO Event Handling

    private func processIncomingEvent(_ event: IncomingTapEvent) async {
        switch event {
        case .clearBufferForSecureInput:
            buffer.clearAll()
            if !isInSecureField {
                isInSecureField = true
                await secureStateObserver?(true)
            }
            return

        case .clearBufferForFocusChange:
            buffer.clearAll()
            if isInSecureField {
                isInSecureField = false
                await secureStateObserver?(false)
            }
            return

        case .backspace:
            buffer.handleBackspace()
            return

        case .returnKey:
            if SystemSecureInputGuard.isIMECompositionActive() {
                buffer.clearAll()
                return
            }
            let wordBeforeReturn = buffer.currentWord
            let line = buffer.currentLine
            buffer.appendCharacter("\n")

            if !wordBeforeReturn.isEmpty {
                let converted = await handleWordCompleted(wordBeforeReturn, boundaryChar: "\n")
                if converted { return }
            }
            if config.listAutoContinuationEnabled {
                await handleListAutoContinuation(for: line)
            }
            return

        case .character(let char):
            if isInSecureField {
                isInSecureField = false
                await secureStateObserver?(false)
            }
            if SystemSecureInputGuard.isIMECompositionActive() {
                buffer.clearAll()
                return
            }
            let wordBeforeBoundary = buffer.currentWord
            buffer.appendCharacter(char)

            if (char == " " || char == "\t" || VolatileTypingBuffer.isHardWordBoundaryPunctuation(char)),
               !wordBeforeBoundary.isEmpty {
                _ = await handleWordCompleted(wordBeforeBoundary, boundaryChar: char)
            }
        }
    }

    /// Processes a freshly completed word on Space, Return, Tab, or hard punctuation (`!`, `?`, `)`).
    /// Returns true if a replacement was performed.
    @discardableResult
    private func handleWordCompleted(_ word: String, boundaryChar: Character) async -> Bool {
        guard !isSynthesizingReplacement else { return false }
        guard !secureInputGuard.currentSnapshot().isProtectedPasswordContext,
              !SystemSecureInputGuard.isIMECompositionActive() else {
            buffer.clearAll()
            return false
        }

        let frontmost = await MainActor.run { PerAppLayoutService.queryFrontmostApplication() }
        let policy = await perAppLayoutService.policy(for: frontmost?.bundleIdentifier)
        let deleteCount = VolatileTypingBuffer.backspaceCountForReplacement(word: word, boundaryChar: boundaryChar)

        // 0. Exact standalone abbreviation normalization ("ии" -> "ИИ", without quotes)
        if word == "ии" {
            let boundaryText = boundaryChar == "\n" ? "\n" : String(boundaryChar)
            let replaced = await replacePrecedingCharacters(
                deleteUTF16Count: deleteCount,
                with: "ИИ" + boundaryText
            )
            if replaced {
                buffer.recordWordReplacement(original: word, replacement: "ИИ", hadBoundary: boundaryChar)
                return true
            }
            return false
        }

        // 1. Sticky Shift Correction (`ПРивет` -> `Привет`)
        if config.stickyShiftCorrectionEnabled,
           let fixed = transformEngine.fixStickyShift(in: word) {
            let replaced = await replacePrecedingCharacters(
                deleteUTF16Count: deleteCount,
                with: fixed + String(boundaryChar)
            )
            if replaced {
                buffer.recordWordReplacement(original: word, replacement: fixed, hadBoundary: boundaryChar)
                return true
            }
            return false
        }

        // 2. Smart Auto-Switch (Live mode, ON by default like KeyRay) backed by system dictionary + code whitelist!
        if config.switcherMode == .liveAutoSwitch && policy.allowAutoSwitch {
            let inDictionary = await dictionaryStore.contains(word)
            let isProtected = config.protectCodeIdentifiers && transformEngine.isProtectedToken(word)

            let normalizedLower = word.lowercased()
            let isProtectedAbbr = normalizedLower == "ии"
            if !inDictionary && !isProtected && !isProtectedAbbr && word.count >= 2 {
                let (candidateConverted, _) = transformEngine.convertWord(
                    word,
                    primaryTable: primaryTable,
                    secondaryTable: secondaryTable
                )

                var validOrigFull: Bool? = nil
                var validConvFull: Bool? = nil
                var validOrigStem: Bool? = nil
                var validConvStem: Bool? = nil

                let hasCyrillic = word.unicodeScalars.contains(where: TextTransformEngine.isCyrillicScalar)
                let origLang = hasCyrillic ? "ru" : "en"
                let targetLang = hasCyrillic ? "en" : "ru"

                let hasStemCheck: Bool
                let stem: String
                let stemConverted: String
                if candidateConverted != word || (word.last.map { $0 == "," || $0 == "." } ?? false && word.count >= 3) {
                    let checkStem = (word.last.map { $0 == "," || $0 == "." } ?? false && word.count >= 3)
                    stem = checkStem ? String(word.dropLast()) : ""
                    stemConverted = checkStem
                        ? transformEngine.convertWord(stem, primaryTable: primaryTable, secondaryTable: secondaryTable).0
                        : ""
                    hasStemCheck = checkStem && stemConverted != stem
                } else {
                    stem = ""
                    stemConverted = ""
                    hasStemCheck = false
                }

                if candidateConverted != word || hasStemCheck {
                    let checks = await MainActor.run { () -> (Bool?, Bool?, Bool?, Bool?) in
                        var origFull: Bool? = nil
                        var convFull: Bool? = nil
                        if candidateConverted != word {
                            let knownOrig = Self.isKnownSystemWord(word, language: origLang)
                            origFull = knownOrig
                            convFull = knownOrig ? false : Self.isKnownSystemWord(candidateConverted, language: targetLang)
                        }

                        var origStem: Bool? = nil
                        var convStem: Bool? = nil
                        if convFull != true && hasStemCheck {
                            let knownStem = Self.isKnownSystemWord(stem, language: origLang)
                            origStem = knownStem
                            convStem = knownStem ? false : Self.isKnownSystemWord(stemConverted, language: targetLang)
                        }
                        return (origFull, convFull, origStem, convStem)
                    }
                    validOrigFull = checks.0
                    validConvFull = checks.1
                    validOrigStem = checks.2
                    validConvStem = checks.3
                }

                let decision = transformEngine.evaluateLiveAutoSwitchSmart(
                    word: word,
                    mode: config.switcherMode,
                    protectCodeIdentifiers: config.protectCodeIdentifiers,
                    isInProtectedDictionary: inDictionary,
                    primaryTable: primaryTable,
                    secondaryTable: secondaryTable,
                    isValidOriginalFull: validOrigFull,
                    isValidConvertedFull: validConvFull,
                    isValidOriginalStem: validOrigStem,
                    isValidConvertedStem: validConvStem
                )
                if case let .convert(converted, targetLayoutID) = decision {
                    let boundaryText = boundaryChar == "\n" ? "\n" : String(boundaryChar)
                    let targetLangCode = (targetLayoutID == primaryTable.layoutID) ? primaryTable.languageCode : secondaryTable.languageCode
                    lastAutoSwitchTimestamp = Date()
                    let replaced = await replacePrecedingCharacters(
                        deleteUTF16Count: deleteCount,
                        with: converted + boundaryText
                    )
                    if replaced {
                        await MainActor.run {
                            _ = layoutMapper.selectLayout(byID: targetLayoutID, fallbackLanguageCode: targetLangCode)
                        }
                        buffer.recordWordReplacement(original: word, replacement: converted, hadBoundary: boundaryChar)
                        return true
                    }
                }
            }
        }

        return false
    }

    /// Queries macOS's built-in system dictionary purely to verify layout auto-switch candidates.
    @MainActor
    private static func isKnownSystemWord(_ word: String, language: String) -> Bool {
        let trimmed = word.trimmingCharacters(in: CharacterSet.letters.inverted)
        guard trimmed.count >= 2 else { return false }
        let range = NSSpellChecker.shared.checkSpelling(
            of: trimmed,
            startingAt: 0,
            language: language,
            wrap: false,
            inSpellDocumentWithTag: 0,
            wordCount: nil
        )
        return range.location == NSNotFound
    }

    private func handleListAutoContinuation(for line: String) async {
        let action = transformEngine.evaluateListContinuation(currentLine: line)
        switch action {
        case .none:
            return
        case .insertPrefix(let prefix):
            let stripped = prefix.hasPrefix("\n") ? String(prefix.dropFirst()) : prefix
            await insertTextSafely(stripped)
        case .clearEmptyItem(let charsToDelete):
            await sendPacedBackspaces(count: charsToDelete + 1)
        }
    }

    private func processHotkey(_ action: HotkeyAction) async {
        guard !secureInputGuard.currentSnapshot().isProtectedPasswordContext else {
            buffer.clearAll()
            return
        }

        switch action {
        case .convertLastWordOrSelection:
            guard !SystemSecureInputGuard.isIMECompositionActive() else {
                buffer.clearAll()
                return
            }
            await convertLastWordOrSelection()
        case .postFactumSymbolFix:
            guard !SystemSecureInputGuard.isIMECompositionActive() else {
                buffer.clearAll()
                return
            }
            await fixTrailingSymbol()
        case .cycleSelectionCase:
            guard !SystemSecureInputGuard.isIMECompositionActive() else {
                buffer.clearAll()
                return
            }
            await cycleSelectedTextCase()
        case .quickAddWordToDictionary:
            let word = buffer.activeOrLastWord()
            await hotkeyHandler?(action, word)
        case .openTranslatorPopover:
            let selected = await captureSelectedTextIfAny() ?? buffer.activeOrLastWord()
            await hotkeyHandler?(action, selected)
        case .openInlineSelectionBar, .openInlineReadMode, .runInlineFixAction, .runInlineShorterAction, .inlineOverlayConfirm, .inlineOverlayEscape:
            await hotkeyHandler?(action, "")
        }
    }

    // MARK: - On-Demand Text Operations

    public func convertLastWordOrSelection() async {
        // First check if user has selected text
        if let selected = await captureSelectedTextIfAny(), !selected.isEmpty {
            let (converted, targetLayoutID) = transformEngine.convertWord(
                selected,
                primaryTable: primaryTable,
                secondaryTable: secondaryTable
            )
            let targetLangCode = (targetLayoutID == primaryTable.layoutID) ? primaryTable.languageCode : secondaryTable.languageCode
            await pasteTextPreservingClipboard(converted)
            await MainActor.run { _ = layoutMapper.selectLayout(byID: targetLayoutID, fallbackLanguageCode: targetLangCode) }
            buffer.recordWordReplacement(original: selected, replacement: converted, hadBoundary: nil)
            return
        }

        // Revert previous conversion if user pressed the hotkey a second time
        if let orig = buffer.lastConversionOriginal,
           let res = buffer.lastConversionResult,
           buffer.activeOrLastWord() == res {
            let boundaryText = buffer.lastBoundaryCharacter.map(String.init) ?? ""
            let (_, revertLayoutID) = transformEngine.convertWord(
                res,
                primaryTable: primaryTable,
                secondaryTable: secondaryTable
            )
            let revertLangCode = (revertLayoutID == primaryTable.layoutID) ? primaryTable.languageCode : secondaryTable.languageCode
            await replacePrecedingCharacters(
                deleteUTF16Count: res.utf16.count + boundaryText.utf16.count,
                with: orig + boundaryText
            )
            await MainActor.run { _ = layoutMapper.selectLayout(byID: revertLayoutID, fallbackLanguageCode: revertLangCode) }
            buffer.recordWordReplacement(original: res, replacement: orig, hadBoundary: buffer.lastBoundaryCharacter)
            return
        }

        let targetWord = buffer.activeOrLastWord()
        guard !targetWord.isEmpty else { return }

        let (converted, targetLayoutID) = transformEngine.convertWord(
            targetWord,
            primaryTable: primaryTable,
            secondaryTable: secondaryTable
        )
        guard converted != targetWord else { return }

        let boundaryText = buffer.currentWord.isEmpty ? (buffer.lastBoundaryCharacter.map(String.init) ?? " ") : ""
        let targetLangCode = (targetLayoutID == primaryTable.layoutID) ? primaryTable.languageCode : secondaryTable.languageCode
        await replacePrecedingCharacters(
            deleteUTF16Count: targetWord.utf16.count + boundaryText.utf16.count,
            with: converted + boundaryText
        )
        await MainActor.run { _ = layoutMapper.selectLayout(byID: targetLayoutID, fallbackLanguageCode: targetLangCode) }
        buffer.recordWordReplacement(original: targetWord, replacement: converted, hadBoundary: boundaryText.first)
    }

    public func fixTrailingSymbol() async {
        guard let lastChar = buffer.currentLine.last,
              let replacement = transformEngine.fixPostFactumSymbol(lastChar) else {
            return
        }
        await replacePrecedingCharacters(
            deleteUTF16Count: String(lastChar).utf16.count,
            with: String(replacement)
        )
        buffer.handleBackspace()
        buffer.appendCharacter(replacement)
    }

    public func cycleSelectedTextCase() async {
        guard let selected = await captureSelectedTextIfAny(), !selected.isEmpty else { return }
        let cycled = transformEngine.cycleCase(of: selected)
        await pasteTextPreservingClipboard(cycled)
    }

    /// Public helper used by the Two-Column Translator and global hotkeys.
    /// Optionally activates `targetApp` first and waits ~90 ms for focus restoration before pasting,
    /// then preserves the original clipboard for 400 ms so Electron/browsers finish reading paste data.
    @discardableResult
    public func activateAppAndPaste(_ text: String, targetApp: NSRunningApplication?) async -> Bool {
        guard !text.isEmpty else { return false }
        guard AXIsProcessTrusted() else { return false }

        if let targetApp, !targetApp.isTerminated {
            await MainActor.run {
                _ = targetApp.activate(options: [])
            }
            try? await Task.sleep(nanoseconds: 90_000_000)
        }

        guard !secureInputGuard.currentSnapshot().isProtectedPasswordContext else { return false }
        await pasteTextPreservingClipboard(text)
        return true
    }

    public func insertTextSafely(_ text: String) async {
        guard !secureInputGuard.currentSnapshot().isProtectedPasswordContext else { return }
        await pasteTextPreservingClipboard(text)
    }

    // MARK: - Hybrid Reliable Replacement Pipeline (Paced UTF-16 Backspaces + 400 ms Clipboard Paste / Unicode Fallback)

    @discardableResult
    private func replacePrecedingCharacters(deleteUTF16Count: Int, with replacement: String) async -> Bool {
        guard !isSynthesizingReplacement else { return false }
        isSynthesizingReplacement = true
        defer { isSynthesizingReplacement = false }

        // If MacRay's own NSTextView is the active editor, perform atomic in-process replacement
        // so synthetic CGEvent backspaces can never race with macOS spellcheck or drop a leading character.
        let isMacRayFrontmost = await MainActor.run {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
        }
        if isMacRayFrontmost, let replacer = inProcessTextReplacer {
            // Yield briefly so the triggering boundary keyDown finishes entering NSTextView before atomic replace
            try? await Task.sleep(nanoseconds: 12_000_000)
            if await replacer(deleteUTF16Count, replacement) {
                return true
            }
        }

        if deleteUTF16Count > 0 {
            await sendPacedBackspaces(count: deleteUTF16Count, spacingNanoseconds: isMacRayFrontmost ? 3_500_000 : 3_200_000)
            // Brief settle pause so Electron/Chromium/Telegram/NSTextView finish applying deletes before Cmd+V arrives.
            try? await Task.sleep(nanoseconds: isMacRayFrontmost ? 35_000_000 : 40_000_000)
        }

        // Clipboard paste with 400 ms preservation is universally reliable across Safari, Chrome, Telegram, WhatsApp, Notes, and Xcode.
        if !replacement.isEmpty {
            await pasteTextPreservingClipboard(replacement)
        }
        return true
    }

    public func captureSelectedTextIfAny() async -> String? {
        guard !secureInputGuard.currentSnapshot().isProtectedPasswordContext else { return nil }
        // Fast, zero-clipboard Accessibility capture (supports WebKit / Safari / Apple Mail text markers)
        if let axText = await MainActor.run(body: { InlineSelectionReplacer.shared.captureSelection()?.text }),
           !axText.isEmpty {
            return axText
        }
        // Fallback for custom canvas / non-AX apps via preserved-clipboard Cmd+C
        return await clipboardService.withPreservedClipboard(restoreDelayNanoseconds: 80_000_000) { backend in
            let sentinel = "__MACRAY_EMPTY_\(UUID().uuidString)__"
            let sentinelChangeCount = await backend.writePlainText(sentinel)
            Self.postTaggedKeyCombo(virtualKey: 8, flags: .maskCommand) // Cmd+C
            try? await Task.sleep(nanoseconds: 75_000_000)
            let newChangeCount = await backend.currentChangeCount()
            guard newChangeCount != sentinelChangeCount else { return nil }
            let text = await backend.readPlainText()
            return text == sentinel ? nil : text
        }
    }

    private func pasteTextPreservingClipboard(_ text: String) async {
        // 400 ms restore delay guarantees Electron/Chromium/WhatsApp/Telegram read the pasted text
        // before the original clipboard contents are restored!
        await clipboardService.withPreservedClipboard(restoreDelayNanoseconds: 400_000_000) { backend in
            _ = await backend.writePlainText(text)
            try? await Task.sleep(nanoseconds: 12_000_000)
            Self.postTaggedKeyCombo(virtualKey: 9, flags: .maskCommand) // Cmd+V
        }
    }

    /// Sends paced `kVK_Delete` so browsers, Telegram, WhatsApp, and Xcode never drop deletes.
    private func sendPacedBackspaces(count: Int, spacingNanoseconds: UInt64 = 2_200_000) async {
        for _ in 0..<count {
            Self.postTaggedKeyCombo(virtualKey: 51, flags: [])
            try? await Task.sleep(nanoseconds: spacingNanoseconds)
        }
    }

    /// Direct Unicode fallback injector via `CGEvent.keyboardSetUnicodeString` tagged with `0x4D435259`.
    public static func postTaggedUnicodeString(_ text: String) {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        let utf16 = Array(text.utf16)
        guard !utf16.isEmpty else { return }
        let chunkSize = 20
        var offset = 0
        while offset < utf16.count {
            let end = min(offset + chunkSize, utf16.count)
            var slice = Array(utf16[offset..<end])
            if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
               let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                down.flags = []
                up.flags = []
                down.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                up.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                down.setIntegerValueField(.eventSourceUserData, value: MacRaySyntheticEventTag.value)
                up.setIntegerValueField(.eventSourceUserData, value: MacRaySyntheticEventTag.value)
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }
            offset = end
        }
    }

    /// Posts a paired keyDown + keyUp event tagged with `MacRaySyntheticEventTag.value` (`0x4D435259`)
    /// and explicit clean modifier flags so no modifier key can ever get stuck.
    public static func postTaggedKeyCombo(virtualKey: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false) else {
            return
        }
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.setIntegerValueField(.eventSourceUserData, value: MacRaySyntheticEventTag.value)
        keyUp.setIntegerValueField(.eventSourceUserData, value: MacRaySyntheticEventTag.value)

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
