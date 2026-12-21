import AppKit
import MacRayDesktopKit
import SwiftUI

/// Native AppKit `NSTextView` for the Translator input pane with built-in offline macOS spellchecking,
/// grammar checking, optional autocorrect, atomic in-process auto-switch replacement, standard right-click
/// spelling menu, and a floating Apple Liquid Glass click-to-suggest popover directly above misspelled words.
struct SpellCheckingTextView: NSViewRepresentable {
    @Binding var text: String
    var spellCheckEnabled: Bool
    var autoCorrectEnabled: Bool
    var languageCode: String
    var isDarkMode: Bool
    var onSubmit: () -> Void
    var onSuggestionApplied: () -> Void
    var onResetAutoSwitchBuffer: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.contentView.postsBoundsChangedNotifications = true

        let textView = MacRayTranslatorNSTextView()
        textView.delegate = context.coordinator
        textView.appearance = NSAppearance(named: isDarkMode ? .darkAqua : .aqua)
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 120)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 260, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 14, height: 14)

        textView.applyDynamicAppearanceColors(isDarkOverride: isDarkMode)

        // Keep translation text clean from smart quotes/dashes while enabling native spellchecking
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        NSSpellChecker.shared.automaticallyIdentifiesLanguages = true

        applySpellConfiguration(to: textView)

        textView.string = text
        textView.onSubmitCommandReturn = { [weak coordinator = context.coordinator] in
            coordinator?.dismissSuggestions()
            coordinator?.parent.onSubmit()
        }
        textView.onEscapeWhenBubbleVisible = { [weak coordinator = context.coordinator] in
            coordinator?.handleEscapeKey() ?? false
        }
        textView.onTypingWillBegin = { [weak coordinator = context.coordinator] in
            coordinator?.dismissSuggestions()
        }
        textView.onLeftClickAtIndex = { [weak coordinator = context.coordinator] clickedIndex, selectionLength, underlinedRange in
            coordinator?.handleLeftClick(
                at: clickedIndex,
                selectionLength: selectionLength,
                underlinedRange: underlinedRange
            )
        }
        textView.onTextMutatedExternally = { [weak coordinator = context.coordinator] newString in
            coordinator?.syncExternalTextMutation(newString)
        }

        scrollView.documentView = textView
        context.coordinator.attach(textView: textView, scrollView: scrollView)
        MacRayTranslatorNSTextView.registerActive(textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? MacRayTranslatorNSTextView else { return }
        MacRayTranslatorNSTextView.registerActive(textView)

        let desiredAppearance = NSAppearance(named: isDarkMode ? .darkAqua : .aqua)
        if textView.appearance?.name != desiredAppearance?.name {
            textView.appearance = desiredAppearance
        }
        textView.applyDynamicAppearanceColors(isDarkOverride: isDarkMode)
        applySpellConfiguration(to: textView)

        if textView.string != text {
            context.coordinator.isProgrammaticUpdate = true
            let selected = textView.selectedRange()
            textView.string = text
            textView.applyDynamicAppearanceColors(isDarkOverride: isDarkMode, force: true)
            let newLength = (text as NSString).length
            let clampedLoc = min(selected.location, newLength)
            textView.setSelectedRange(NSRange(location: clampedLoc, length: 0))
            context.coordinator.isProgrammaticUpdate = false
            context.coordinator.dismissSuggestions()
            if spellCheckEnabled && !text.isEmpty {
                textView.checkTextInDocument(nil)
            }
        }
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    private func applySpellConfiguration(to textView: NSTextView) {
        NSSpellChecker.shared.automaticallyIdentifiesLanguages = true
        let continuous = spellCheckEnabled
        let autoCorrect = spellCheckEnabled && autoCorrectEnabled

        if textView.isContinuousSpellCheckingEnabled != continuous {
            textView.isContinuousSpellCheckingEnabled = continuous
        }
        if textView.isGrammarCheckingEnabled != continuous {
            textView.isGrammarCheckingEnabled = continuous
        }
        if textView.isAutomaticSpellingCorrectionEnabled != autoCorrect {
            textView.isAutomaticSpellingCorrectionEnabled = autoCorrect
        }
        if !continuous {
            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            textView.layoutManager?.removeTemporaryAttribute(.spellingState, forCharacterRange: fullRange)
        }
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SpellCheckingTextView
        weak var textView: MacRayTranslatorNSTextView?
        private var observers: [NSObjectProtocol] = []
        private let bubbleController = SpellSuggestionBubbleController()
        var isProgrammaticUpdate: Bool = false

        init(parent: SpellCheckingTextView) {
            self.parent = parent
        }

        func attach(textView: MacRayTranslatorNSTextView, scrollView: NSScrollView) {
            self.textView = textView

            let boundsObs = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.dismissSuggestions()
                }
            }
            let resignObs = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.dismissSuggestions()
                }
            }
            let closeObs = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.dismissSuggestions()
                }
            }
            observers = [boundsObs, resignObs, closeObs]
        }

        func teardown() {
            dismissSuggestions()
            for obs in observers {
                NotificationCenter.default.removeObserver(obs)
            }
            observers.removeAll()
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            // Immediately dismiss any open suggestion bubble the instant editing begins
            dismissSuggestions()
            return true
        }

        func textDidChange(_ notification: Notification) {
            dismissSuggestions()
            guard !isProgrammaticUpdate, let textView else { return }
            if parent.text != textView.string {
                parent.text = textView.string
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isProgrammaticUpdate,
                  parent.spellCheckEnabled,
                  let textView,
                  let window = textView.window,
                  window.isKeyWindow else {
                dismissSuggestions()
                return
            }
            let sel = textView.selectedRange()
            guard sel.length > 0 else { return }

            let nsContent = textView.string as NSString
            guard NSMaxRange(sel) <= nsContent.length else {
                dismissSuggestions()
                return
            }
            let selectedSnippet = nsContent.substring(with: sel).trimmingCharacters(in: .whitespacesAndNewlines)
            // Only show suggestion bubble on single-word selection (dismiss on multi-word drag selections)
            guard !selectedSnippet.isEmpty,
                  selectedSnippet.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
                dismissSuggestions()
                return
            }
            let probeLocation = sel.location + (sel.length / 2)
            let underlined = textView.redUnderlineRange(near: probeLocation)
            showSuggestionsIfMisspelled(at: probeLocation, underlinedRange: underlined, in: textView, window: window)
        }

        func textView(
            _ textView: NSTextView,
            didCheckTextIn range: NSRange,
            types checkingTypes: NSTextCheckingTypes,
            options: [NSSpellChecker.OptionKey: Any] = [:],
            results: [NSTextCheckingResult],
            orthography: NSOrthography,
            wordCount: Int
        ) -> [NSTextCheckingResult] {
            // Whenever macOS autocorrect modifies text, reset CGEventTap's typing buffer so no stale chars remain
            if results.contains(where: { $0.resultType == .correction }) {
                parent.onResetAutoSwitchBuffer()
            }
            return results
        }

        func textDidEndEditing(_ notification: Notification) {
            dismissSuggestions()
        }

        func syncExternalTextMutation(_ updatedText: String) {
            isProgrammaticUpdate = true
            parent.text = updatedText
            isProgrammaticUpdate = false
        }

        func handleEscapeKey() -> Bool {
            guard bubbleController.isVisible else { return false }
            dismissSuggestions()
            return true
        }

        func dismissSuggestions() {
            bubbleController.dismiss()
        }

        func handleLeftClick(at location: Int, selectionLength: Int, underlinedRange: NSRange?) {
            parent.onResetAutoSwitchBuffer()
            guard parent.spellCheckEnabled,
                  let textView,
                  let window = textView.window else {
                dismissSuggestions()
                return
            }
            if selectionLength > 0 {
                let nsContent = textView.string as NSString
                guard location >= 0, location + selectionLength <= nsContent.length else {
                    dismissSuggestions()
                    return
                }
                let selected = nsContent.substring(with: NSRange(location: location, length: selectionLength))
                if selected.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
                    dismissSuggestions()
                    return
                }
            }
            showSuggestionsIfMisspelled(at: location, underlinedRange: underlinedRange, in: textView, window: window)
        }

        private func showSuggestionsIfMisspelled(
            at location: Int,
            underlinedRange: NSRange?,
            in textView: MacRayTranslatorNSTextView,
            window: NSWindow
        ) {
            let content = textView.string
            guard let match = TranslatorSpellHelper.inspectMisspelledWord(
                at: location,
                in: content,
                spellDocumentTag: textView.spellCheckerDocumentTag,
                forcedRange: underlinedRange,
                maxSuggestions: 5
            ) else {
                dismissSuggestions()
                return
            }

            var actualRange = NSRange(location: NSNotFound, length: 0)
            let wordScreenRect = textView.firstRect(forCharacterRange: match.range, actualRange: &actualRange)
            guard wordScreenRect.width > 0 || wordScreenRect.height > 0 else {
                dismissSuggestions()
                return
            }

            bubbleController.show(
                match: match,
                wordScreenRect: wordScreenRect,
                parentWindow: window,
                sourceTextView: textView,
                languageCode: parent.languageCode,
                onSelectGuess: { [weak self] guess in
                    self?.applyGuess(guess, replacing: match.range)
                },
                onLearnWord: { [weak self] in
                    self?.learnWord(match.word)
                },
                onIgnoreWord: { [weak self] in
                    self?.ignoreWord(match.word)
                }
            )
        }

        private func applyGuess(_ replacement: String, replacing range: NSRange) {
            dismissSuggestions()
            guard let textView else { return }
            let currentLength = (textView.string as NSString).length
            guard range.location >= 0, NSMaxRange(range) <= currentLength else { return }

            if textView.shouldChangeText(in: range, replacementString: replacement) {
                textView.textStorage?.replaceCharacters(in: range, with: replacement)
                textView.didChangeText()
                let newCaret = range.location + (replacement as NSString).length
                textView.setSelectedRange(NSRange(location: newCaret, length: 0))
                parent.text = textView.string
                parent.onResetAutoSwitchBuffer()
                HapticFeedback.subtle()
                parent.onSuggestionApplied()
            }
        }

        private func learnWord(_ word: String) {
            dismissSuggestions()
            HapticFeedback.light()
            TranslatorSpellHelper.learnWord(word)
            textView?.checkTextInDocument(nil)
        }

        private func ignoreWord(_ word: String) {
            dismissSuggestions()
            HapticFeedback.light()
            guard let textView else { return }
            TranslatorSpellHelper.ignoreWord(word, inSpellDocumentWithTag: textView.spellCheckerDocumentTag)
            textView.checkTextInDocument(nil)
        }
    }
}

// MARK: - Custom NSTextView Subclass (Exact Click Hit-Testing & Atomic In-Process Auto-Switch Replace)

@MainActor
final class MacRayTranslatorNSTextView: NSTextView {
    private static weak var activeInstance: MacRayTranslatorNSTextView?

    static func registerActive(_ instance: MacRayTranslatorNSTextView) {
        activeInstance = instance
    }

    /// Performs an atomic, race-free replacement directly inside MacRay's focused `NSTextView`
    /// when `CGEventTap` auto-switches a word typed inside MacRay itself (eliminates `dможет` artifacts).
    static func replaceInActiveEditor(deleteUTF16Count: Int, replacement: String) -> Bool {
        guard let textView = activeInstance,
              let window = textView.window,
              window.isVisible,
              window.firstResponder === textView else {
            return false
        }
        let sel = textView.selectedRange()
        guard sel.length == 0, deleteUTF16Count > 0, sel.location >= deleteUTF16Count else {
            return false
        }
        let replaceRange = NSRange(location: sel.location - deleteUTF16Count, length: deleteUTF16Count)
        let currentLength = (textView.string as NSString).length
        guard NSMaxRange(replaceRange) <= currentLength else { return false }

        if textView.shouldChangeText(in: replaceRange, replacementString: replacement) {
            textView.textStorage?.replaceCharacters(in: replaceRange, with: replacement)
            textView.didChangeText()
            let nextCaret = replaceRange.location + (replacement as NSString).length
            textView.setSelectedRange(NSRange(location: nextCaret, length: 0))
            textView.onTextMutatedExternally?(textView.string)
            return true
        }
        return false
    }

    var onSubmitCommandReturn: (() -> Void)?
    var onEscapeWhenBubbleVisible: (() -> Bool)?
    var onTypingWillBegin: (() -> Void)?
    var onLeftClickAtIndex: ((Int, Int, NSRange?) -> Void)?
    var onTextMutatedExternally: ((String) -> Void)?

    /// Immediately refreshes dynamic system colors on macOS Light/Dark theme changes
    /// (never leaves stale resolved CGColor/NSColor text attributes behind).
    /// Uses crisp deep charcoal ink (`#171A21`) in Light Mode and native `.labelColor` in Dark Mode.
    private var lastAppliedIsDark: Bool?

    func applyDynamicAppearanceColors(isDarkOverride: Bool? = nil, force: Bool = false) {
        let isDark = isDarkOverride ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        if !force, lastAppliedIsDark == isDark {
            return
        }
        lastAppliedIsDark = isDark

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4
        let font = NSFont.systemFont(ofSize: 15.5, weight: .regular)
        let inkColor: NSColor = isDark
            ? .labelColor
            : NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 1.0)

        drawsBackground = false
        backgroundColor = .clear
        self.font = font
        textColor = inkColor
        insertionPointColor = .controlAccentColor
        defaultParagraphStyle = paragraphStyle
        typingAttributes = [
            .font: font,
            .foregroundColor: inkColor,
            .paragraphStyle: paragraphStyle,
        ]
        if let storage = textStorage, storage.length > 0 {
            let fullRange = NSRange(location: 0, length: storage.length)
            storage.addAttribute(.foregroundColor, value: inkColor, range: fullRange)
        }
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyDynamicAppearanceColors()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command && (event.keyCode == 36 || event.keyCode == 76) {
            onSubmitCommandReturn?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, onEscapeWhenBubbleVisible?() == true {
            return
        }
        onTypingWillBegin?()
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        let clickPoint = convert(event.locationInWindow, from: nil)
        let clickedIndex = characterIndexForInsertion(at: clickPoint)
        super.mouseDown(with: event)

        let selection = selectedRange()
        let effectiveIndex = selection.length == 0 ? clickedIndex : selection.location
        let underlinedRange = redUnderlineRange(near: effectiveIndex)
        onLeftClickAtIndex?(effectiveIndex, selection.length, underlinedRange)
    }

    /// Reads the exact red-underlined `.spellingState` range drawn by macOS's `NSLayoutManager`
    /// at or immediately before `index`, guaranteeing click-to-suggest works on every red-underlined word.
    func redUnderlineRange(near index: Int) -> NSRange? {
        guard let layoutManager else { return nil }
        let totalLength = (string as NSString).length
        guard totalLength > 0 else { return nil }

        let probeIndices = [index, index - 1].filter { $0 >= 0 && $0 < totalLength }
        for probe in probeIndices {
            var effective = NSRange(location: NSNotFound, length: 0)
            if let state = layoutManager.temporaryAttribute(.spellingState, atCharacterIndex: probe, effectiveRange: &effective) as? Int,
               state != 0,
               effective.location != NSNotFound,
               effective.length > 0 {
                return effective
            }
        }
        return nil
    }
}

// MARK: - Floating Apple Liquid Glass "Suggestions Above Word" Popover

@MainActor
final class SpellSuggestionBubbleController {
    private var panel: NSPanel?
    private weak var parentWindow: NSWindow?
    private var outsideClickMonitor: Any?

    var isVisible: Bool {
        panel?.isVisible == true
    }

    func show(
        match: SpellSuggestionMatch,
        wordScreenRect: NSRect,
        parentWindow: NSWindow,
        sourceTextView: NSTextView,
        languageCode: String,
        onSelectGuess: @escaping (String) -> Void,
        onLearnWord: @escaping () -> Void,
        onIgnoreWord: @escaping () -> Void
    ) {
        dismiss()

        let contentView = SpellSuggestionBubbleView(
            guesses: match.guesses,
            languageCode: languageCode,
            onSelectGuess: onSelectGuess,
            onLearnWord: onLearnWord,
            onIgnoreWord: onIgnoreWord
        )
        let hostingView = NSHostingView(rootView: contentView)
        hostingView.layoutSubtreeIfNeeded()
        let size = hostingView.fittingSize
        guard size.width > 0, size.height > 0 else { return }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.appearance = parentWindow.appearance
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
        panel.contentView = hostingView

        let screenFrame = (parentWindow.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let verticalGap: CGFloat = 6
        var originX = wordScreenRect.midX - (size.width / 2)
        originX = max(screenFrame.minX + 8, min(originX, screenFrame.maxX - size.width - 8))

        var originY = wordScreenRect.maxY + verticalGap
        if originY + size.height > screenFrame.maxY - 8 {
            originY = max(screenFrame.minY + 8, wordScreenRect.minY - size.height - verticalGap)
        }

        panel.setFrame(NSRect(origin: NSPoint(x: round(originX), y: round(originY)), size: size), display: true)
        parentWindow.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)

        self.panel = panel
        self.parentWindow = parentWindow

        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak panel, weak sourceTextView] event in
            guard let self, let panel else { return event }
            if event.window == panel {
                return event
            }
            if let sourceTextView, event.window == sourceTextView.window {
                let pt = sourceTextView.convert(event.locationInWindow, from: nil)
                if sourceTextView.bounds.contains(pt) {
                    return event
                }
            }
            self.dismiss()
            return event
        }
    }

    func dismiss() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        if let panel {
            if let parentWindow {
                parentWindow.removeChildWindow(panel)
            }
            panel.orderOut(nil)
            self.panel = nil
        }
        parentWindow = nil
    }
}

private struct SpellSuggestionBubbleView: View {
    @Environment(\.colorScheme) private var colorScheme
    let guesses: [String]
    let languageCode: String
    let onSelectGuess: (String) -> Void
    let onLearnWord: () -> Void
    let onIgnoreWord: () -> Void

    @State private var hoveredGuess: String?
    @State private var hoveredAction: String?

    private var learnTooltip: String {
        if languageCode.hasPrefix("ru") { return "Запомнить слово" }
        if languageCode.hasPrefix("th") { return "จดจำคำนี้" }
        return "Learn Spelling"
    }

    private var ignoreTooltip: String {
        if languageCode.hasPrefix("ru") { return "Пропустить" }
        if languageCode.hasPrefix("th") { return "ข้ามคำนี้" }
        return "Ignore Spelling"
    }

    var body: some View {
        let blue = AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
        HStack(alignment: .center, spacing: 4) {
            ForEach(guesses, id: \.self) { guess in
                Button {
                    onSelectGuess(guess)
                } label: {
                    Text(guess)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(
                            hoveredGuess == guess
                                ? Color.white
                                : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background {
                            Capsule()
                                .fill(
                                    hoveredGuess == guess
                                        ? blue
                                        : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
                                )
                        }
                }
                .buttonStyle(.plain)
                .onHover { hoveredGuess = $0 ? guess : (hoveredGuess == guess ? nil : hoveredGuess) }
            }

            Divider()
                .frame(height: 15)
                .opacity(0.55)
                .padding(.horizontal, 2)

            Button(action: onLearnWord) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(hoveredAction == "learn" ? blue : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(hoveredAction == "learn" ? blue.opacity(0.14) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { hoveredAction = $0 ? "learn" : (hoveredAction == "learn" ? nil : hoveredAction) }
            .help(learnTooltip)

            Button(action: onIgnoreWord) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(hoveredAction == "ignore" ? Color.primary : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(hoveredAction == "ignore" ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { hoveredAction = $0 ? "ignore" : (hoveredAction == "ignore" ? nil : hoveredAction) }
            .help(ignoreTooltip)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            AppleFrostedGlassSurface(shape: Capsule(), rimWidth: 0.75)
        }
    }
}
