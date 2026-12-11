// Inline selection bar positioning & workflow adapted from easy-write (MIT License, Copyright (c) onekapisch)
import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI
import Translation

/// Pure screen-clamped geometry helper for placing the compact inline Liquid Glass bar
/// right below (or above) the captured Accessibility selection bounds.
public enum InlineBarPositioner {
    public static func computeOrigin(
        selectionBounds: CGRect?,
        panelSize: CGSize,
        screenVisibleFrame: CGRect,
        fallbackPoint: CGPoint,
        gap: CGFloat = 10,
        margin: CGFloat = 12
    ) -> CGPoint {
        let preferredX: CGFloat
        let preferredY: CGFloat

        if let bounds = selectionBounds {
            preferredX = bounds.midX - panelSize.width * 0.5
            let belowY = bounds.minY - panelSize.height - gap
            let aboveY = bounds.maxY + gap
            if belowY >= screenVisibleFrame.minY + margin {
                preferredY = belowY
            } else if aboveY + panelSize.height <= screenVisibleFrame.maxY - margin {
                preferredY = aboveY
            } else {
                preferredY = belowY
            }
        } else {
            preferredX = fallbackPoint.x - panelSize.width * 0.5
            preferredY = fallbackPoint.y - panelSize.height - gap
        }

        let minX = screenVisibleFrame.minX + margin
        let maxX = max(minX, screenVisibleFrame.maxX - panelSize.width - margin)
        let minY = screenVisibleFrame.minY + margin
        let maxY = max(minY, screenVisibleFrame.maxY - panelSize.height - margin)

        return CGPoint(
            x: round(min(max(preferredX, minX), maxX)),
            y: round(min(max(preferredY, minY), maxY))
        )
    }
}

private final class InlineSelectionFloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
public final class InlineSelectionBarController: NSObject, NSWindowDelegate {
    public static let shared = InlineSelectionBarController()

    private var panel: InlineSelectionFloatingPanel?
    private weak var appState: MacRayAppState?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private let defaultSize = NSSize(width: 428, height: 304)

    public var isVisible: Bool {
        panel?.isVisible == true
    }

    public func show(target: InlineSelectionReplacer.SelectionTarget, state: MacRayAppState) {
        self.appState = state

        let screen = screenContaining(bounds: target.bounds) ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = InlineBarPositioner.computeOrigin(
            selectionBounds: target.bounds,
            panelSize: defaultSize,
            screenVisibleFrame: visibleFrame,
            fallbackPoint: NSEvent.mouseLocation
        )
        let frame = NSRect(origin: origin, size: defaultSize)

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

        let rootView = InlineSelectionBarView(
            state: state,
            target: target,
            onReplace: { [weak self] in
                self?.dismiss()
                state.pasteTranslationIntoActiveApp()
            },
            onCopy: { [weak self] in
                state.copyInlineBarTranslation()
                if !target.isEditable {
                    self?.dismiss()
                }
            },
            onTryAgain: {
                state.triggerPopoverTranslation(finalizeHistory: true, force: true, clearStaleOutput: true)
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
        p.setFrame(frame, display: true, animate: false)
        p.alphaValue = 0.0
        p.orderFrontRegardless()
        p.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            p.animator().alphaValue = 1.0
        }

        installEventMonitors()
    }

    public func applyAppearance(_ appearance: NSAppearance?, animated: Bool) {
        guard let panel else { return }
        if animated && panel.isVisible, let layer = panel.contentView?.layer {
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
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
    }

    private func screenContaining(bounds: NSRect?) -> NSScreen? {
        guard let bounds else { return nil }
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        return NSScreen.screens.first(where: { $0.frame.contains(center) })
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
            if event.keyCode == 53 { // Escape
                self?.dismiss()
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

/// Compact Apple Liquid Glass inline bar shown right next to the user's selected text.
/// Provides quick tone/refinement chips, streaming `AppleIntelligenceTextGlow`, and
/// `Replace (⌘↩)` / `Copy` / `Try again` (or Read-only mode when `target.isEditable == false`).
struct InlineSelectionBarView: View {
    @Bindable var state: MacRayAppState
    let target: InlineSelectionReplacer.SelectionTarget
    let onReplace: () -> Void
    let onCopy: () -> Void
    let onTryAgain: () -> Void
    let onExpandToFullWindow: () -> Void
    let onDismiss: () -> Void

    @State private var copiedFeedback: Bool = false
    @State private var customInstructionText: String = ""

    private var colorScheme: ColorScheme { state.resolvedSwiftUIColorScheme }
    private var isRU: Bool { state.localizer.languageCode == "ru" }
    private var isGenerating: Bool {
        state.isTranslatingInPopover || state.isStreamingAI || state.loadingRefinement != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            quickChipsRow
            customPromptRow
            outputCard
            footerActionsRow
        }
        .padding(12)
        .frame(width: 428, height: 304)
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
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))

            Text(target.appName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                .lineLimit(1)

            if !target.isEditable {
                Text(isRU ? "Только чтение" : "Read-only")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.orange.opacity(0.14)))
            }

            let srcLabel = (state.translatorDetectedSourceCode ?? state.settings.translationSourceLanguage).uppercased()
            let dstLabel = state.settings.translationTargetLanguage.uppercased()
            Text("\(srcLabel) → \(dstLabel)")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                )

            Spacer(minLength: 4)

            Button {
                onExpandToFullWindow()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .buttonStyle(CleanIconButtonStyle(diameter: 24))
            .help(isRU ? "Открыть в полном окне переводчика" : "Open full translator window")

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

    private var customPromptRow: some View {
        let trimmed = customInstructionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isCustomLoading = (state.activeRefinementID == "custom" && isGenerating)
        return HStack(spacing: 6) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            TextField(
                isRU ? "Своя инструкция (например: короче, вежливее)…" : "Custom prompt (e.g. shorter, more polite)…",
                text: $customInstructionText
            )
            .textFieldStyle(.plain)
            .font(.system(size: 11.5))
            .onSubmit {
                guard !trimmed.isEmpty, !isGenerating else { return }
                state.triggerCustomInstruction(trimmed)
            }
            if !trimmed.isEmpty {
                Button {
                    guard !isGenerating else { return }
                    state.triggerCustomInstruction(trimmed)
                } label: {
                    Image(systemName: isCustomLoading ? "hourglass" : "arrow.up.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                }
                .buttonStyle(.plain)
                .disabled(isGenerating)
                .help(isRU ? "Выполнить (Return)" : "Run (Return)")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme), lineWidth: 0.8)
        )
    }

    private var quickChipsRow: some View {
        let availability = state.aiControlsAvailability()
        let lang = state.localizer.languageCode
        let styles = Array(MacRayTranslationStyle.allCases.enumerated())
        let refinements = Array(MacRayTranslationRefinement.allCases.enumerated())
        let styleCount = styles.count

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(styles, id: \.element.id) { index, style in
                    let isSelected = (state.settings.selectedTranslationStyle == style)
                    let digit = index + 1
                    Button {
                        withAnimation(MacRayMotion.selectionSpring) {
                            state.selectTranslationStyle(style)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(style.localizedTitle(languageCode: lang))
                                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            if digit <= 9 {
                                Text("\(digit)")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .opacity(isSelected ? 0.85 : 0.48)
                            }
                        }
                        .foregroundStyle(
                            isSelected
                                ? Color.white
                                : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(availability.canUseStyles ? 0.86 : 0.5)
                        )
                        .padding(.horizontal, 9)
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
                    .keyboardShortcut(digit <= 9 ? KeyEquivalent(Character("\(digit)")) : KeyEquivalent("0"), modifiers: digit <= 9 ? .command : [])
                    .help(digit <= 9 ? "\(style.localizedTitle(languageCode: lang)) (⌘\(digit))" : style.localizedTitle(languageCode: lang))
                    .disabled(!availability.canUseStyles)
                }

                Rectangle()
                    .fill(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme))
                    .frame(width: 1, height: 14)
                    .padding(.horizontal, 2)

                ForEach(refinements, id: \.element.id) { index, ref in
                    let isSelected = (state.selectedRefinement == ref)
                    let isLoading = (state.loadingRefinement == ref)
                    let digit = styleCount + index + 1
                    Button {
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
                            if digit <= 9 {
                                Text("\(digit)")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .opacity(isSelected ? 0.85 : 0.48)
                            }
                        }
                        .foregroundStyle(
                            isSelected
                                ? Color.white
                                : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(availability.canUseRefinements ? 0.86 : 0.45)
                        )
                        .padding(.horizontal, 9)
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
                    .keyboardShortcut(digit <= 9 ? KeyEquivalent(Character("\(digit)")) : KeyEquivalent("0"), modifiers: digit <= 9 ? .command : [])
                    .help(digit <= 9 ? "\(ref.localizedTitle(languageCode: lang)) (⌘\(digit))" : ref.localizedTitle(languageCode: lang))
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
                        ? (isGenerating ? state.t("translator.translating") : state.t("translator.outputPlaceholder"))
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

            HStack(spacing: 6) {
                if isGenerating {
                    ProgressView().controlSize(.mini).scaleEffect(0.7)
                } else {
                    Circle()
                        .fill(state.translatorEngineSource.isAIProvider ? Color.accentColor : Color.secondary)
                        .frame(width: 6, height: 6)
                }
                Text(state.translatorEngineSource.badgeTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .appleIntelligenceTextGlow(isGenerating)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme), lineWidth: 0.75)
        )
    }

    private var footerActionsRow: some View {
        let hasOutput = !state.translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return HStack(spacing: 6) {
            if target.isEditable {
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
                .keyboardShortcut(.return, modifiers: .command)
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
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(isRU ? "Копировать ⌘↩" : "Copy ⌘↩")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(PrimaryPillButtonStyle(fullWidth: true, height: 30))
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!hasOutput)
            }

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
            .disabled(isGenerating)
        }
    }
}
