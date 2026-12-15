// Inline selection bar positioning & non-activating overlay mechanics adapted from easy-write (MIT License, Copyright (c) onekapisch)
import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI
import Translation

private final class InlineSelectionFloatingPanel: NSPanel {
    /// Kept `false` by default so opening the popup NEVER steals key focus or clears the selection in the source app.
    /// Temporarily enabled only when the user clicks into the custom-instruction `TextField`.
    var allowsKeyFocus: Bool = false
    override var canBecomeKey: Bool { allowsKeyFocus }
    override var canBecomeMain: Bool { false }
}

@MainActor
public final class InlineSelectionBarController: NSObject, NSWindowDelegate {
    public static let shared = InlineSelectionBarController()

    public static let translateModeSize = NSSize(width: 454, height: 332)
    public static let readingModeSize = NSSize(width: 468, height: 396)

    private var panel: InlineSelectionFloatingPanel?
    private weak var appState: MacRayAppState?
    private var lastAnchorBounds: NSRect?
    private var lastFallbackPoint: CGPoint = .zero
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    public var isVisible: Bool {
        panel?.isVisible == true
    }

    public func panelSize(for mode: InlinePopupMode) -> NSSize {
        mode == .reading ? Self.readingModeSize : Self.translateModeSize
    }

    public func show(target: InlineSelectionReplacer.SelectionTarget?, state: MacRayAppState) {
        self.appState = state
        self.lastAnchorBounds = target?.bounds
        self.lastFallbackPoint = NSEvent.mouseLocation

        let targetSize = panelSize(for: state.inlinePopupMode)
        let screen = screenContaining(bounds: target?.bounds, fallback: lastFallbackPoint) ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = InlineBarPositioner.computeOrigin(
            selectionBounds: target?.bounds,
            panelSize: targetSize,
            screenVisibleFrame: visibleFrame,
            fallbackPoint: lastFallbackPoint
        )
        let frame = NSRect(origin: origin, size: targetSize)

        let p: InlineSelectionFloatingPanel
        if let existing = panel {
            p = existing
        } else {
            let created = InlineSelectionFloatingPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.isFloatingPanel = true
            created.level = .floating
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.isMovableByWindowBackground = true
            created.hidesOnDeactivate = false
            created.isReleasedWhenClosed = false
            created.delegate = self
            panel = created
            p = created
        }

        let isEditable = target?.isEditable ?? false
        let rootView = InlineSelectionBarView(
            state: state,
            target: target,
            onReplace: { [weak self] in
                self?.dismiss()
                state.pasteTranslationIntoActiveApp()
            },
            onCopy: { [weak self] in
                state.copyInlineBarTranslation()
                if !isEditable && state.inlinePopupMode != .reading {
                    self?.dismiss()
                }
            },
            onTryAgain: {
                state.inlineBackTranslationText = nil
                state.triggerPopoverTranslation(finalizeHistory: true, force: true, clearStaleOutput: true)
            },
            onCancelRequest: {
                state.cancelActiveTranslationRequest(reason: "inlineCancelButton")
            },
            onModeChanged: { [weak self] newMode in
                self?.resizeForMode(newMode)
            },
            onRequestPromptFocus: { [weak self] in
                self?.enablePromptKeyFocus()
            },
            onReleasePromptFocus: { [weak self] in
                self?.releasePromptKeyFocus()
            },
            onExpandToFullWindow: { [weak self] in
                self?.dismiss()
                state.isShowingSettingsInWindow = false
                StatusBarPopoverController.shared.showPopover(state: state)
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )

        let hosting = NSHostingController(rootView: rootView)
        hosting.view.wantsLayer = true
        hosting.view.layer?.cornerRadius = 16
        hosting.view.layer?.masksToBounds = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentViewController = hosting

        let concrete = NSAppearance(named: state.isEffectiveDarkMode ? .darkAqua : .aqua)
        p.appearance = concrete
        hosting.view.appearance = concrete

        // Explicitly keep key focus in the source application on show.
        p.allowsKeyFocus = false
        p.setFrame(frame, display: true, animate: false)
        p.alphaValue = 0.0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            p.animator().alphaValue = 1.0
        }

        state.setInlineOverlayKeyIntercept(true)
        installEventMonitors()
    }

    public func enablePromptKeyFocus() {
        guard let panel, panel.isVisible else { return }
        panel.allowsKeyFocus = true
        panel.makeKey()
    }

    public func releasePromptKeyFocus() {
        guard let panel else { return }
        panel.allowsKeyFocus = false
        if panel.isKeyWindow {
            panel.resignKey()
        }
    }

    public func resizeForMode(_ mode: InlinePopupMode) {
        guard let panel, panel.isVisible else { return }
        let targetSize = panelSize(for: mode)
        guard panel.frame.size != targetSize else { return }
        let currentTopLeft = CGPoint(x: panel.frame.minX, y: panel.frame.maxY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(currentTopLeft) }) ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        var newOrigin = CGPoint(
            x: panel.frame.minX - (targetSize.width - panel.frame.width) * 0.5,
            y: panel.frame.maxY - targetSize.height
        )
        let minX = visibleFrame.minX + 12
        let maxX = max(minX, visibleFrame.maxX - targetSize.width - 12)
        let minY = visibleFrame.minY + 12
        let maxY = max(minY, visibleFrame.maxY - targetSize.height - 12)
        newOrigin.x = round(min(max(newOrigin.x, minX), maxX))
        newOrigin.y = round(min(max(newOrigin.y, minY), maxY))

        let newFrame = NSRect(origin: newOrigin, size: targetSize)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(newFrame, display: true)
        }
    }

    public func applyAppearance(_ appearance: NSAppearance?, animated: Bool) {
        guard let panel else { return }
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && panel.isVisible, let layer = panel.contentView?.layer {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: "macray.inlineBarThemeFade")
        }
        panel.appearance = appearance
        panel.contentView?.appearance = appearance
        panel.contentView?.needsDisplay = true
    }

    public func dismiss() {
        removeEventMonitors()
        appState?.setInlineOverlayKeyIntercept(false)
        guard let panel else { return }
        panel.allowsKeyFocus = false
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func screenContaining(bounds: NSRect?, fallback: CGPoint) -> NSScreen? {
        if let bounds, (bounds.width > 0 || bounds.height > 0) {
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            if let matched = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return matched
            }
        }
        return NSScreen.screens.first(where: { $0.frame.contains(fallback) })
    }

    private func installEventMonitors() {
        removeEventMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                if !panel.frame.contains(NSEvent.mouseLocation) {
                    self.dismiss()
                }
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.keyCode == 53 { // Escape
                if self.appState?.isAnyTranslationRequestActive == true {
                    self.appState?.cancelActiveTranslationRequest(reason: "localEscape")
                } else {
                    self.dismiss()
                }
                return nil
            }
            if (event.keyCode == 36 || event.keyCode == 76) && mods == .command { // ⌘↩
                self.appState?.confirmInlineBarPrimaryAction()
                return nil
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}

/// Non-activating Apple Liquid Glass inline popup for translation, tone/refinement actions, custom instructions,
/// and Reading / Back-Translation meaning verification.
struct InlineSelectionBarView: View {
    @Bindable var state: MacRayAppState
    let target: InlineSelectionReplacer.SelectionTarget?
    let onReplace: () -> Void
    let onCopy: () -> Void
    let onTryAgain: () -> Void
    let onCancelRequest: () -> Void
    let onModeChanged: (InlinePopupMode) -> Void
    let onRequestPromptFocus: () -> Void
    let onReleasePromptFocus: () -> Void
    let onExpandToFullWindow: () -> Void
    let onDismiss: () -> Void

    @State private var copiedFeedback: Bool = false
    @State private var copiedOriginalFeedback: Bool = false
    @State private var customInstructionText: String = ""
    @FocusState private var isPromptFocused: Bool

    private var colorScheme: ColorScheme { state.resolvedSwiftUIColorScheme }
    private var isRU: Bool { state.localizer.languageCode == "ru" }
    private var isEditableTarget: Bool { target?.isEditable == true }
    private var isReadingMode: Bool { state.inlinePopupMode == .reading }
    private var isGenerating: Bool {
        state.isTranslatingInPopover || state.isStreamingAI || state.loadingRefinement != nil
    }
    private var currentSize: NSSize {
        InlineSelectionBarController.shared.panelSize(for: state.inlinePopupMode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            quickChipsRow
            customPromptRow
            if isReadingMode {
                readingModeCard
            } else {
                outputCard
            }
            footerActionsRow
        }
        .padding(12)
        .frame(width: currentSize.width, height: currentSize.height)
        .background(LiquidGlassPopoverCanvas())
        .overlay(LiquidGlassPopoverBorderOverlay(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .environment(\.colorScheme, colorScheme)
        .preferredColorScheme(colorScheme)
        .translationTask(state.translationConfiguration) { session in
            let (rawText, capturedGen) = await MainActor.run {
                (state.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines), state.translationGeneration)
            }
            guard !rawText.isEmpty else { return }
            let box = SendableTranslationSessionBox(session: session)
            do {
                let resultText = try await box.prepareAndTranslate(rawText)
                await state.handlePopoverTranslationSuccess(
                    sourceText: rawText,
                    translatedText: resultText,
                    source: .appleOffline,
                    generation: capturedGen
                )
            } catch {
                await state.handlePopoverTranslationFailure(
                    sourceText: rawText,
                    errorMessage: error.localizedDescription,
                    generation: capturedGen
                )
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: isReadingMode ? "book.pages" : "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))

            Text(target?.appName ?? "MacRay")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                .lineLimit(1)

            if !isEditableTarget {
                Text(isRU ? "Чтение" : "Read-only")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.orange.opacity(0.14)))
            }

            languageSelectorPill

            Spacer(minLength: 4)

            modeTogglePill

            Button {
                onExpandToFullWindow()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(CleanIconButtonStyle(diameter: 24))
            .help(
                isRU
                    ? "Открыть полное окно (\(state.settings.translateHotkey.displayString))"
                    : "Open full window (\(state.settings.translateHotkey.displayString))"
            )

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
            }
            .buttonStyle(CleanIconButtonStyle(diameter: 24))
            .help(isRU ? "Закрыть (Esc)" : "Close (Esc)")
        }
    }

    private var languageSelectorPill: some View {
        let srcCode = (state.translatorDetectedSourceCode ?? state.settings.translationSourceLanguage).uppercased()
        let dstCode = state.settings.translationTargetLanguage.uppercased()

        return HStack(spacing: 3) {
            Text(srcCode)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

            Button {
                state.inlineBackTranslationText = nil
                state.swapTranslatorLanguages()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                    .padding(.horizontal, 2)
            }
            .buttonStyle(.plain)
            .help(isRU ? "Поменять языки местами" : "Swap languages")

            Menu {
                ForEach(TranslatorLanguageOption.allSupported) { option in
                    Button {
                        state.selectTranslatorTargetLanguage(option.code)
                    } label: {
                        if state.settings.translationTargetLanguage == option.code {
                            Label(option.menuDisplayTitle, systemImage: "checkmark")
                        } else {
                            Text(option.menuDisplayTitle)
                        }
                    }
                }
            } label: {
                HStack(spacing: 2) {
                    Text(dstCode)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule().fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
        )
    }

    private var modeTogglePill: some View {
        let readShortcut = state.settings.inlineReadHotkey.displayString
        return Button {
            HapticFeedback.light()
            let nextMode: InlinePopupMode = isReadingMode ? .translateAndAct : .reading
            withAnimation(MacRayMotion.selectionSpring) {
                state.inlinePopupMode = nextMode
            }
            onModeChanged(nextMode)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isReadingMode ? "text.bubble" : "book.pages")
                    .font(.system(size: 10, weight: .semibold))
                Text(isReadingMode ? (isRU ? "Действия" : "Actions") : (isRU ? "Чтение" : "Read"))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(
                isReadingMode
                    ? Color.white
                    : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
            )
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(
                Capsule().fill(
                    isReadingMode
                        ? AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
                        : (colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.06))
                )
            )
        }
        .buttonStyle(.plain)
        .help(
            isRU
                ? "Режим чтения и проверки смысла (\(readShortcut))"
                : "Reading & back-translation mode (\(readShortcut))"
        )
    }

    private var customPromptRow: some View {
        let trimmed = customInstructionText.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 6) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

            TextField(
                isRU ? "Своя инструкция (Enter)…" : "Custom instruction (Enter)…",
                text: $customInstructionText
            )
            .textFieldStyle(.plain)
            .font(.system(size: 11.5))
            .focused($isPromptFocused)
            .onSubmit {
                guard !trimmed.isEmpty else { return }
                if isGenerating {
                    onCancelRequest()
                }
                state.inlineBackTranslationText = nil
                state.triggerCustomInstruction(trimmed)
                isPromptFocused = false
                onReleasePromptFocus()
            }

            if isGenerating {
                Button {
                    onCancelRequest()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help(isRU ? "Остановить запрос (Esc)" : "Stop request (Esc)")
            } else if !trimmed.isEmpty {
                Button {
                    state.inlineBackTranslationText = nil
                    state.triggerCustomInstruction(trimmed)
                    isPromptFocused = false
                    onReleasePromptFocus()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                }
                .buttonStyle(.plain)
                .help(isRU ? "Выполнить (Enter)" : "Run (Enter)")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture().onEnded {
                onRequestPromptFocus()
                isPromptFocused = true
            }
        )
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isPromptFocused
                        ? AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme).opacity(0.65)
                        : AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme),
                    lineWidth: isPromptFocused ? 1.0 : 0.8
                )
        )
    }

    private func shortcutBadge(for refinement: MacRayTranslationRefinement) -> String? {
        switch refinement {
        case .shorter:
            return state.settings.inlineShorterHotkey.displayString
        case .fix:
            return state.settings.inlineFixHotkey.displayString
        case .simpler:
            return nil
        }
    }

    private var quickChipsRow: some View {
        let availability = state.aiControlsAvailability()
        let lang = state.localizer.languageCode
        let styles = Array(MacRayTranslationStyle.allCases.enumerated())
        let refinements = Array(MacRayTranslationRefinement.allCases.enumerated())

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(styles, id: \.element.id) { _, style in
                    let isSelected = (state.settings.selectedTranslationStyle == style)
                    Button {
                        state.inlineBackTranslationText = nil
                        withAnimation(MacRayMotion.selectionSpring) {
                            state.selectTranslationStyle(style)
                        }
                    } label: {
                        Text(style.localizedTitle(languageCode: lang))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(
                                isSelected
                                    ? Color.white
                                    : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(availability.canUseStyles ? 0.86 : 0.5)
                            )
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(
                                    isSelected
                                        ? AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
                                        : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .help(style.localizedTitle(languageCode: lang))
                    .disabled(!availability.canUseStyles)
                }

                Rectangle()
                    .fill(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme))
                    .frame(width: 1, height: 14)
                    .padding(.horizontal, 2)

                ForEach(refinements, id: \.element.id) { _, ref in
                    let isSelected = (state.selectedRefinement == ref)
                    let isLoading = (state.loadingRefinement == ref)
                    let assignedShortcut = shortcutBadge(for: ref)
                    Button {
                        state.inlineBackTranslationText = nil
                        withAnimation(MacRayMotion.selectionSpring) {
                            state.triggerRefinement(ref)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if isLoading {
                                ProgressView().controlSize(.mini).scaleEffect(0.58)
                            }
                            Text(ref.localizedTitle(languageCode: lang))
                                .font(.system(size: 11, weight: (isSelected || isLoading) ? .semibold : .medium))
                                .appleIntelligenceTextGlow(isLoading)
                            if let assignedShortcut {
                                Text(assignedShortcut)
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .opacity(isSelected ? 0.90 : 0.55)
                            }
                        }
                        .foregroundStyle(
                            isSelected
                                ? Color.white
                                : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(availability.canUseRefinements ? 0.86 : 0.45)
                        )
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(
                                isSelected
                                    ? Color.green
                                    : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .help(
                        assignedShortcut != nil
                            ? "\(ref.localizedTitle(languageCode: lang)) (\(assignedShortcut!))"
                            : ref.localizedTitle(languageCode: lang)
                    )
                    .disabled(!availability.canUseRefinements && !isSelected)
                }
            }
        }
    }

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView {
                Text(
                    state.translatorOutputText.isEmpty
                        ? (isGenerating ? state.t("translator.translating") : (state.translatorStatusNote ?? state.t("translator.outputPlaceholder")))
                        : state.translatorOutputText
                )
                .font(.system(size: 14.5, weight: .regular))
                .lineSpacing(3.5)
                .foregroundStyle(
                    state.translatorOutputText.isEmpty
                        ? AppleLiquidGlassTokens.placeholderText(colorScheme: colorScheme)
                        : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                )
                .appleIntelligenceTextGlow(isGenerating)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(MacRayMotion.textFade, value: state.translatorOutputText)
            }

            engineMetaFooter
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? AppleLiquidGlassTokens.darkCardSurface.opacity(0.76)
                        : AppleLiquidGlassTokens.softLightCardSurface.opacity(0.88)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme), lineWidth: 0.75)
        )
    }

    /// Dedicated Reading & Back-Translation Card showing Original, Translation, and Meaning Verification.
    private var readingModeCard: some View {
        let srcLang = TranslatorLanguageOption.label(for: state.translatorDetectedSourceCode ?? state.settings.translationSourceLanguage)
        let dstLang = TranslatorLanguageOption.label(for: state.settings.translationTargetLanguage)
        let hasOutput = !state.translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 7) {
            // 1. Original text block
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(isRU ? "Оригинал · \(srcLang)" : "Original · \(srcLang)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    Spacer()
                    Button {
                        let orig = state.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !orig.isEmpty else { return }
                        HapticFeedback.light()
                        Task { await state.clipboardService.copyPlainText(orig) }
                        copiedOriginalFeedback = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { copiedOriginalFeedback = false }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: copiedOriginalFeedback ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(copiedOriginalFeedback ? (isRU ? "Ок" : "OK") : (isRU ? "Копия" : "Copy"))
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(copiedOriginalFeedback ? .green : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }
                    .buttonStyle(.plain)
                }

                ScrollView {
                    Text(state.translatorSourceText)
                        .font(.system(size: 12.5))
                        .lineSpacing(2)
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(0.82))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 54)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.035))
            )

            // 2. Translation & optional back-translation verification
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(isRU ? "Перевод · \(dstLang)" : "Translation · \(dstLang)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))

                    Spacer()

                    Button {
                        state.triggerInlineBackTranslation()
                    } label: {
                        HStack(spacing: 4) {
                            if state.isGeneratingBackTranslation {
                                ProgressView().controlSize(.mini).scaleEffect(0.55)
                            } else {
                                Image(systemName: "arrow.uturn.backward.circle")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(isRU ? "Обратный перевод" : "Back-translate")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme).opacity(0.13))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasOutput || isGenerating)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(
                            state.translatorOutputText.isEmpty
                                ? (isGenerating ? state.t("translator.translating") : (state.translatorStatusNote ?? state.t("translator.outputPlaceholder")))
                                : state.translatorOutputText
                        )
                        .font(.system(size: 14, weight: .regular))
                        .lineSpacing(3)
                        .foregroundStyle(
                            state.translatorOutputText.isEmpty
                                ? AppleLiquidGlassTokens.placeholderText(colorScheme: colorScheme)
                                : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        )
                        .appleIntelligenceTextGlow(isGenerating)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if state.isGeneratingBackTranslation || (state.inlineBackTranslationText?.isEmpty == false) {
                            Divider()
                                .overlay(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(isRU ? "Обратный смысл (\(srcLang)):" : "Back-translation (\(srcLang)):")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                                Text(
                                    state.inlineBackTranslationText
                                        ?? (isRU ? "Проверяю обратный перевод…" : "Checking back-translation…")
                                )
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                                .appleIntelligenceTextGlow(state.isGeneratingBackTranslation)
                                .textSelection(.enabled)
                            }
                        }
                    }
                }

                engineMetaFooter
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        colorScheme == .dark
                            ? AppleLiquidGlassTokens.darkCardSurface.opacity(0.76)
                            : AppleLiquidGlassTokens.softLightCardSurface.opacity(0.90)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme), lineWidth: 0.75)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var engineMetaFooter: some View {
        HStack(spacing: 6) {
            if isGenerating {
                ProgressView().controlSize(.mini).scaleEffect(0.68)
            } else {
                Circle()
                    .fill(state.translatorEngineSource.isAIProvider ? Color.accentColor : Color.secondary)
                    .frame(width: 6, height: 6)
            }
            Text(state.translatorEngineSource.badgeTitle)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .appleIntelligenceTextGlow(isGenerating)

            if let hint = state.translatorFallbackShortHint, !hint.isEmpty {
                Text("· \(hint)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private var footerActionsRow: some View {
        let hasOutput = !state.translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let anyBusy = isGenerating || state.isGeneratingBackTranslation

        return HStack(spacing: 6) {
            if isEditableTarget {
                Button {
                    onReplace()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.insert")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(isRU ? "Заменить ⌘↩" : "Replace ⌘↩")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(PrimaryPillButtonStyle(fullWidth: true, height: 30))
                .disabled(!hasOutput || isGenerating)

                Button {
                    onCopy()
                    copiedFeedback = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { copiedFeedback = false }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                        Text(copiedFeedback ? (isRU ? "Скопировано" : "Copied") : (isRU ? "Копировать" : "Copy"))
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(CleanBorderedButtonStyle(tint: copiedFeedback ? .green : nil, fullWidth: false, height: 30))
                .disabled(!hasOutput)
            } else {
                Button {
                    onCopy()
                    copiedFeedback = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { copiedFeedback = false }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(copiedFeedback ? (isRU ? "Скопировано ✓" : "Copied ✓") : (isRU ? "Копировать ⌘↩" : "Copy ⌘↩"))
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(PrimaryPillButtonStyle(fullWidth: true, height: 30))
                .disabled(!hasOutput)
            }

            if anyBusy {
                Button {
                    onCancelRequest()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 11, weight: .semibold))
                        Text(isRU ? "Стоп" : "Stop")
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(CleanBorderedButtonStyle(tint: .orange, fullWidth: false, height: 30))
                .help(isRU ? "Отменить активный запрос (Esc)" : "Cancel active request (Esc)")
            } else {
                Button {
                    onTryAgain()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                        Text(isRU ? "Ещё раз" : "Try again")
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(CleanBorderedButtonStyle(fullWidth: false, height: 30))
            }
        }
    }
}
