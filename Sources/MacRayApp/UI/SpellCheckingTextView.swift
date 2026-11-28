import AppKit
import MacRayCore
import SwiftUI

/// Native AppKit `NSTextView` for the Translator input pane with built-in offline macOS spellchecking,
/// grammar checking, optional autocorrect, standard right-click spelling menu, and a floating
/// click-to-suggest popover bubble directly above any clicked misspelled word.
struct SpellCheckingTextView: NSViewRepresentable {
    @Binding var text: String
    var spellCheckEnabled: Bool
    var autoCorrectEnabled: Bool
    var languageCode: String
    var onSubmit: () -> Void
    var onSuggestionApplied: () -> Void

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

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4
        let font = NSFont.systemFont(ofSize: 15.5, weight: .regular)
        textView.font = font
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.typingAttributes = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle,
        ]
        textView.defaultParagraphStyle = paragraphStyle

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
        textView.onLeftClickFinished = { [weak coordinator = context.coordinator] location, length in
            coordinator?.handleLeftClickAt(location: location, selectionLength: length)
        }

        scrollView.documentView = textView
        context.coordinator.attach(textView: textView, scrollView: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? MacRayTranslatorNSTextView else { return }

        applySpellConfiguration(to: textView)

        if textView.string != text {
            context.coordinator.isProgrammaticUpdate = true
            let selected = textView.selectedRange()
            textView.string = text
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
            // Clear existing red underlines immediately when user turns off spellchecking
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

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView else { return }
            dismissSuggestions()
            if parent.text != textView.string {
                parent.text = textView.string
            }
        }

        func textDidEndEditing(_ notification: Notification) {
            dismissSuggestions()
        }

        func handleEscapeKey() -> Bool {
            guard bubbleController.isVisible else { return false }
            dismissSuggestions()
            return true
        }

        func dismissSuggestions() {
            bubbleController.dismiss()
        }

        func handleLeftClickAt(location: Int, selectionLength: Int) {
            guard parent.spellCheckEnabled,
                  selectionLength == 0,
                  let textView,
                  let window = textView.window else {
                dismissSuggestions()
                return
            }

            let content = textView.string
            guard let match = TranslatorSpellHelper.inspectMisspelledWord(
                at: location,
                in: content,
                spellDocumentTag: textView.spellCheckerDocumentTag,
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

            // Preserve native macOS Undo stack via shouldChangeText / didChangeText
            if textView.shouldChangeText(in: range, replacementString: replacement) {
                textView.textStorage?.replaceCharacters(in: range, with: replacement)
                textView.didChangeText()
                let newCaret = range.location + (replacement as NSString).length
                textView.setSelectedRange(NSRange(location: newCaret, length: 0))
                parent.text = textView.string
                HapticFeedback.subtle()
                parent.onSuggestionApplied()
            }
        }

        private func learnWord(_ word: String) {
            dismissSuggestions()
            TranslatorSpellHelper.learnWord(word)
            textView?.checkTextInDocument(nil)
        }

        private func ignoreWord(_ word: String) {
            dismissSuggestions()
            guard let textView else { return }
            TranslatorSpellHelper.ignoreWord(word, inSpellDocumentWithTag: textView.spellCheckerDocumentTag)
            textView.checkTextInDocument(nil)
        }
    }
}

// MARK: - Custom NSTextView Subclass

final class MacRayTranslatorNSTextView: NSTextView {
    var onSubmitCommandReturn: (() -> Void)?
    var onEscapeWhenBubbleVisible: (() -> Bool)?
    var onTypingWillBegin: (() -> Void)?
    var onLeftClickFinished: ((Int, Int) -> Void)?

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
        super.mouseDown(with: event)
        let selection = selectedRange()
        onLeftClickFinished?(selection.location, selection.length)
    }
}

// MARK: - Floating "Suggestions Above Word" Bubble Panel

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
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
        panel.contentView = hostingView

        // Position directly above the clicked misspelled word, clamped to visible screen frame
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
                    // TextView's own mouseDown will either show new suggestions or dismiss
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
        HStack(alignment: .center, spacing: 4) {
            ForEach(guesses, id: \.self) { guess in
                Button {
                    onSelectGuess(guess)
                } label: {
                    Text(guess)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(hoveredGuess == guess ? Color.white : Color.primary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(hoveredGuess == guess ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .onHover { hoveredGuess = $0 ? guess : (hoveredGuess == guess ? nil : hoveredGuess) }
            }

            Divider()
                .frame(height: 16)
                .padding(.horizontal, 2)

            Button(action: onLearnWord) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(hoveredAction == "learn" ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(hoveredAction == "learn" ? Color.accentColor.opacity(0.12) : Color.clear)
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
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(hoveredAction == "ignore" ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { hoveredAction = $0 ? "ignore" : (hoveredAction == "ignore" ? nil : hoveredAction) }
            .help(ignoreTooltip)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.75), lineWidth: 1)
                )
        )
    }
}
