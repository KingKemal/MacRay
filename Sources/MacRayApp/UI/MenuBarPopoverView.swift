import AppKit
import MacRayDesktopKit
import MacRayCore
import SwiftUI
import Translation

public struct TranslatorLanguageOption: Identifiable, Hashable, Sendable {
    public let code: String
    public let flag: String
    public let label: String
    public let shortLabel: String

    public var id: String { code }
    public var menuDisplayTitle: String { "\(flag) \(label)" }

    public static let sourceQuickTabs: [TranslatorLanguageOption] = [
        TranslatorLanguageOption(code: "auto", flag: "✨", label: "Auto", shortLabel: "Auto"),
        TranslatorLanguageOption(code: "ru", flag: "🇷🇺", label: "Русский", shortLabel: "Русский"),
        TranslatorLanguageOption(code: "en", flag: "🇬🇧", label: "English", shortLabel: "English"),
    ]

    public static let targetQuickTabs: [TranslatorLanguageOption] = [
        TranslatorLanguageOption(code: "th", flag: "🇹🇭", label: "ไทย", shortLabel: "ไทย"),
        TranslatorLanguageOption(code: "ru", flag: "🇷🇺", label: "Русский", shortLabel: "Русский"),
        TranslatorLanguageOption(code: "en", flag: "🇬🇧", label: "English", shortLabel: "English"),
    ]

    public static let allSupported: [TranslatorLanguageOption] = [
        TranslatorLanguageOption(code: "th", flag: "🇹🇭", label: "ไทย / Thai", shortLabel: "ไทย"),
        TranslatorLanguageOption(code: "ru", flag: "🇷🇺", label: "Русский", shortLabel: "Русский"),
        TranslatorLanguageOption(code: "en", flag: "🇬🇧", label: "English", shortLabel: "English"),
        TranslatorLanguageOption(code: "de", flag: "🇩🇪", label: "Deutsch", shortLabel: "Deutsch"),
        TranslatorLanguageOption(code: "fr", flag: "🇫🇷", label: "Français", shortLabel: "Français"),
        TranslatorLanguageOption(code: "es", flag: "🇪🇸", label: "Español", shortLabel: "Español"),
        TranslatorLanguageOption(code: "zh-Hans", flag: "🇨🇳", label: "简体中文", shortLabel: "中文"),
        TranslatorLanguageOption(code: "ja", flag: "🇯🇵", label: "日本語", shortLabel: "日本語"),
        TranslatorLanguageOption(code: "ko", flag: "🇰🇷", label: "한국어", shortLabel: "한국어"),
        TranslatorLanguageOption(code: "uk", flag: "🇺🇦", label: "Українська", shortLabel: "Українська"),
        TranslatorLanguageOption(code: "tr", flag: "🇹🇷", label: "Türkçe", shortLabel: "Türkçe"),
        TranslatorLanguageOption(code: "pt", flag: "🇵🇹", label: "Português", shortLabel: "Português"),
        TranslatorLanguageOption(code: "it", flag: "🇮🇹", label: "Italiano", shortLabel: "Italiano"),
        TranslatorLanguageOption(code: "pl", flag: "🇵🇱", label: "Polski", shortLabel: "Polski"),
        TranslatorLanguageOption(code: "ar", flag: "🇸🇦", label: "العربية", shortLabel: "العربية"),
        TranslatorLanguageOption(code: "vi", flag: "🇻🇳", label: "Tiếng Việt", shortLabel: "Tiếng Việt"),
        TranslatorLanguageOption(code: "id", flag: "🇮🇩", label: "Bahasa Indonesia", shortLabel: "Indonesia"),
    ]

    public static func label(for code: String) -> String {
        if code == "auto" { return "Auto" }
        return allSupported.first(where: { $0.code == code })?.shortLabel ?? code.uppercased()
    }
}

private struct SendableTranslationSessionBox: @unchecked Sendable {
    let session: TranslationSession

    nonisolated func prepareAndTranslate(_ text: String) async throws -> String {
        try await session.prepareTranslation()
        guard text.contains("\n") else {
            let response = try await session.translate(text)
            return response.targetText
        }

        // Preserve exact paragraph / multi-line structure for long texts (matching MacRay Mobile)
        let rawLines = text.components(separatedBy: "\n")
        let nonEmptyIndices = rawLines.indices.filter {
            !rawLines[$0].trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard !nonEmptyIndices.isEmpty else {
            return text
        }

        var outputLines = rawLines
        let chunkSize = 32
        var offset = 0
        while offset < nonEmptyIndices.count {
            let end = min(offset + chunkSize, nonEmptyIndices.count)
            let batchIndices = Array(nonEmptyIndices[offset..<end])
            let requests = batchIndices.map { idx in
                TranslationSession.Request(sourceText: rawLines[idx], clientIdentifier: String(idx))
            }
            let responses = try await session.translations(from: requests)
            for response in responses {
                if let idStr = response.clientIdentifier, let lineIdx = Int(idStr), lineIdx < outputLines.count {
                    outputLines[lineIdx] = response.targetText
                }
            }
            offset = end
        }
        return outputLines.joined(separator: "\n")
    }
}

/// Clean, native, dynamically resizable Two-Column Translator & In-Window Settings container
/// anchored inside a native macOS `NSPopover` (with top pointer arrow), featuring Genie-like
/// scale-from-anchor transitions, animated language pills, circular swap control, source engine badge,
/// toggleable history popover, and symmetrical bottom action bars.
public struct MenuBarPopoverView: View {
    @Bindable var state: MacRayAppState

    private var colorScheme: ColorScheme {
        state.resolvedSwiftUIColorScheme
    }

    @State private var copiedFeedback: Bool = false
    @State private var debounceTask: Task<Void, Never>?
    @State private var swapRotation: Double = 0
    @State private var isHistoryPopoverPresented: Bool = false
    @State private var savedTranslatorSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    @State private var dragStartSize: NSSize?
    @State private var topDragStartSize: NSSize?
    @State private var isTopEdgeResizeHovered: Bool = false

    @Namespace private var sourceTabNamespace
    @Namespace private var targetTabNamespace

    public init(state: MacRayAppState) {
        self.state = state
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if state.showOnboarding {
                    OnboardingWizardView(state: state)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.985)), removal: .opacity))
                } else if state.isShowingSettingsInWindow {
                    InWindowSettingsView(state: state) {
                        withAnimation(MacRayMotion.panelSpring) {
                            state.isShowingSettingsInWindow = false
                        }
                    }
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .trailing)), removal: .opacity))
                } else {
                    translatorContent
                        .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .leading)), removal: .opacity))
                }
            }
            .animation(MacRayMotion.panelSpring, value: state.isShowingSettingsInWindow)
            .animation(MacRayMotion.panelSpring, value: state.showOnboarding)

            if let toast = state.toastMessage {
                Text(toast)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.84)))
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            topEdgeResizeHandle
        }
        .overlay(alignment: .bottomTrailing) {
            popoverResizeHandle
        }
        .frame(
            minWidth: StatusBarPopoverController.minSize.width,
            idealWidth: StatusBarPopoverController.defaultTranslatorSize.width,
            maxWidth: .infinity,
            minHeight: StatusBarPopoverController.minSize.height,
            idealHeight: StatusBarPopoverController.defaultTranslatorSize.height,
            maxHeight: .infinity
        )
        .clipped()
        .background(LiquidGlassPopoverCanvas())
        .overlay {
            LiquidGlassPopoverBorderOverlay(cornerRadius: state.isFloatingPanelDetached ? 16 : 12)
        }
        .scaleEffect(state.isPopoverContentExpanded ? 1.0 : 0.94, anchor: .top)
        .opacity(state.isPopoverContentExpanded ? 1.0 : 0.0)
        .animation(MacRayMotion.panelSpring, value: state.isPopoverContentExpanded)
        .environment(\.colorScheme, state.resolvedSwiftUIColorScheme)
        .preferredColorScheme(state.resolvedSwiftUIColorScheme)
        .environment(\.layoutDirection, state.localizer.isRightToLeft ? .rightToLeft : .leftToRight)
        .animation(MacRayMotion.textFade, value: state.toastMessage)
        .onExitCommand {
            if isHistoryPopoverPresented {
                isHistoryPopoverPresented = false
            } else if state.isShowingSettingsInWindow {
                withAnimation(MacRayMotion.panelSpring) {
                    state.isShowingSettingsInWindow = false
                }
            } else {
                StatusBarPopoverController.shared.closePopover()
            }
        }
        .onChange(of: state.isShowingSettingsInWindow) { _, showingSettings in
            syncPopoverHeightForMode(showingSettings: showingSettings || state.showOnboarding)
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
        }
        .onChange(of: state.showOnboarding) { _, onboarding in
            syncPopoverHeightForMode(showingSettings: onboarding || state.isShowingSettingsInWindow)
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
        }
        .onChange(of: state.translatorOutputText) { _, newOutput in
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
            StatusBarPopoverController.shared.adjustAutoSizeIfNeeded(
                sourceText: state.translatorSourceText,
                outputText: newOutput,
                isSettingsOrOnboarding: state.isShowingSettingsInWindow || state.showOnboarding,
                isExpandedReadingMode: state.isExpandedReadingMode
            )
        }
        .onChange(of: state.isTranslatingInPopover) { _, _ in
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
        }
        .onChange(of: state.isStreamingAI) { _, _ in
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
        }
        .onChange(of: state.isTranslatorPinned) { _, _ in
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
        }
        .translationTask(state.translationConfiguration) { session in
            let (text, generation) = await MainActor.run {
                (state.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines), state.translationGeneration)
            }
            guard !text.isEmpty else {
                await MainActor.run {
                    if state.translationGeneration == generation {
                        state.isTranslatingInPopover = false
                    }
                }
                return
            }
            let box = SendableTranslationSessionBox(session: session)
            do {
                let translated = try await box.prepareAndTranslate(text)
                await state.handlePopoverTranslationSuccess(
                    sourceText: text,
                    translatedText: translated,
                    source: .appleOffline,
                    generation: generation
                )
            } catch {
                await state.handlePopoverTranslationFailure(
                    sourceText: text,
                    errorMessage: error.localizedDescription,
                    generation: generation
                )
            }
        }
        .onChange(of: state.translatorSourceText) { _, newValue in
            StatusBarPopoverController.shared.syncPopoverBehavior(for: state)
            StatusBarPopoverController.shared.adjustAutoSizeIfNeeded(
                sourceText: newValue,
                outputText: state.translatorOutputText,
                isSettingsOrOnboarding: state.isShowingSettingsInWindow || state.showOnboarding,
                isExpandedReadingMode: state.isExpandedReadingMode
            )
            debounceTask?.cancel()
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                state.clearTranslator()
                return
            }
            let debounceNanoseconds = state.recommendedTypingDebounceNanoseconds(for: trimmed)
            debounceTask = Task {
                try? await Task.sleep(nanoseconds: debounceNanoseconds)
                guard !Task.isCancelled else { return }
                state.triggerPopoverTranslation()
            }
        }
    }

    private func syncPopoverHeightForMode(showingSettings: Bool) {
        let controller = StatusBarPopoverController.shared
        let current = controller.currentSize
        if showingSettings {
            savedTranslatorSize = current
            let target = NSSize(width: max(current.width, 720), height: max(current.height, 520))
            controller.updatePopoverSize(target, animated: true)
        } else {
            controller.updatePopoverSize(savedTranslatorSize, animated: true)
            controller.adjustAutoSizeIfNeeded(
                sourceText: state.translatorSourceText,
                outputText: state.translatorOutputText,
                isSettingsOrOnboarding: false,
                isExpandedReadingMode: state.isExpandedReadingMode
            )
        }
    }

    private var translatorContent: some View {
        VStack(spacing: 0) {
            topLanguageBar
            Rectangle()
                .fill(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme))
                .frame(height: 0.5)
            twoColumnSplitBody
        }
    }

    /// Subtle top-edge vertical drag bar allowing the user to shrink or enlarge window height right from the top.
    private var topEdgeResizeHandle: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(
                    AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme)
                        .opacity(isTopEdgeResizeHovered || topDragStartSize != nil ? 0.55 : 0.0)
                )
                .frame(width: 44, height: 3)
                .animation(MacRayMotion.hoverEase, value: isTopEdgeResizeHovered)
        }
        .frame(width: 140, height: 7)
        .contentShape(Rectangle())
        .onHover { hovering in
            isTopEdgeResizeHovered = hovering
            if hovering {
                NSCursor.resizeUpDown.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture(count: 2) {
            state.resetWindowSizeToCompact()
            savedTranslatorSize = StatusBarPopoverController.defaultTranslatorSize
        }
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    let base = topDragStartSize ?? StatusBarPopoverController.shared.currentSize
                    if topDragStartSize == nil {
                        topDragStartSize = base
                    }
                    let proposed = NSSize(
                        width: base.width,
                        height: base.height + value.translation.height
                    )
                    StatusBarPopoverController.shared.updatePopoverSize(proposed, animated: false)
                    if !state.isShowingSettingsInWindow && !state.showOnboarding {
                        savedTranslatorSize = StatusBarPopoverController.shared.currentSize
                    }
                }
                .onEnded { _ in
                    StatusBarPopoverController.shared.recordUserBaselineSize(StatusBarPopoverController.shared.currentSize)
                    topDragStartSize = nil
                }
        )
        .help(
            state.localizer.languageCode == "ru"
                ? "Потяните вверх/вниз для изменения высоты · двойной клик — компактный размер"
                : "Drag up/down to resize height · double-click to reset compact size"
        )
    }

    /// Subtle interactive resize grip in the bottom-right corner dynamically resizing the native `NSPopover`.
    /// Double-click resets the window smoothly back to compact auto-sizing mode.
    private var popoverResizeHandle: some View {
        Image(systemName: "line.3.horizontal.decrease")
            .font(.system(size: 9, weight: .semibold))
            .rotationEffect(.degrees(-45))
            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme).opacity(0.65))
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                state.resetWindowSizeToCompact()
                savedTranslatorSize = StatusBarPopoverController.defaultTranslatorSize
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let base = dragStartSize ?? StatusBarPopoverController.shared.currentSize
                        if dragStartSize == nil {
                            dragStartSize = base
                        }
                        let proposed = NSSize(
                            width: base.width + value.translation.width,
                            height: base.height + value.translation.height
                        )
                        StatusBarPopoverController.shared.updatePopoverSize(proposed, animated: false)
                        if !state.isShowingSettingsInWindow && !state.showOnboarding {
                            savedTranslatorSize = StatusBarPopoverController.shared.currentSize
                        }
                    }
                    .onEnded { _ in
                        StatusBarPopoverController.shared.recordUserBaselineSize(StatusBarPopoverController.shared.currentSize)
                        dragStartSize = nil
                    }
            )
            .padding(2)
            .help(
                state.localizer.languageCode == "ru"
                    ? "Потяните для изменения размера · двойной клик — сброс к компактному"
                    : "Drag to resize · double-click to reset compact size"
            )
    }

    // MARK: - 1. Clean German-Cockpit Top Bar (Dynamic Active Language Pills + Compact Right Utility Cluster)

    private var visibleSourceTabs: [TranslatorLanguageOption] {
        let codes = TranslatorLanguageLogic.visibleQuickCodes(
            activeCode: state.settings.translationSourceLanguage,
            defaultCodes: TranslatorLanguageLogic.defaultLeftCodes
        )
        return codes.map { code in
            if code == "auto" {
                return TranslatorLanguageOption(code: "auto", flag: "✨", label: "Auto", shortLabel: "Auto")
            }
            return TranslatorLanguageOption.allSupported.first(where: { $0.code == code })
                ?? TranslatorLanguageOption(code: code, flag: "🌐", label: code.uppercased(), shortLabel: code.uppercased())
        }
    }

    private var visibleTargetTabs: [TranslatorLanguageOption] {
        let codes = TranslatorLanguageLogic.visibleQuickCodes(
            activeCode: state.settings.translationTargetLanguage,
            defaultCodes: TranslatorLanguageLogic.defaultRightCodes
        )
        return codes.map { code in
            TranslatorLanguageOption.allSupported.first(where: { $0.code == code })
                ?? TranslatorLanguageOption(code: code, flag: "🌐", label: code.uppercased(), shortLabel: code.uppercased())
        }
    }

    private var topLanguageBar: some View {
        HStack(alignment: .center, spacing: 8) {
            // Left track: Source language pills (`Auto | Русский | English | …`)
            LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(visibleSourceTabs) { tab in
                        let isSelected = state.settings.translationSourceLanguage == tab.code
                        let displayTitle: String = {
                            if tab.code == "auto", isSelected, let detected = state.translatorDetectedSourceCode {
                                let shortCode = String(detected.prefix(2)).uppercased()
                                return "Auto · \(shortCode)"
                            }
                            return tab.shortLabel
                        }()
                        LanguageTabPillView(
                            title: displayTitle,
                            isSelected: isSelected,
                            matchedID: "sourceActivePill",
                            namespace: sourceTabNamespace
                        ) {
                            HapticFeedback.light()
                            withAnimation(MacRayMotion.selectionSpring) {
                                state.settings.translationSourceLanguage = tab.code
                            }
                            state.persistSettings()
                            state.triggerPopoverTranslation(clearStaleOutput: true)
                        }
                    }

                    sourceMoreMenu
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            // Right track: Target language pills (`ไทย | Русский | English | …`)
            LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
                HStack(alignment: .center, spacing: 2) {
                    ForEach(visibleTargetTabs) { tab in
                        let isSelected = state.settings.translationTargetLanguage == tab.code
                        LanguageTabPillView(
                            title: tab.shortLabel,
                            isSelected: isSelected,
                            matchedID: "targetActivePill",
                            namespace: targetTabNamespace
                        ) {
                            HapticFeedback.light()
                            withAnimation(MacRayMotion.selectionSpring) {
                                state.settings.translationTargetLanguage = tab.code
                            }
                            state.persistSettings()
                            state.triggerPopoverTranslation(clearStaleOutput: true)
                        }
                    }

                    targetMoreMenu
                }
            }
            .layoutPriority(1)

            // Sleek Apple Liquid Glass utility capsule (`History | - / + | Theme | Expand | Pin | ⚙`)
            LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
                HStack(alignment: .center, spacing: 1) {
                    if state.settings.translationHistoryEnabled {
                        Button {
                            HapticFeedback.light()
                            isHistoryPopoverPresented.toggle()
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                        .buttonStyle(GlassClusterIconButtonStyle(isActive: isHistoryPopoverPresented))
                        .help(state.t("translator.history"))
                        .popover(isPresented: $isHistoryPopoverPresented, arrowEdge: .bottom) {
                            historyPopoverContent
                        }

                        clusterSeparator
                    }

                    Button {
                        state.stepWindowSize(by: -1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(GlassClusterIconButtonStyle())
                    .keyboardShortcut("-", modifiers: .command)
                    .help(state.localizer.languageCode == "ru" ? "Уменьшить окно (⌘-)" : "Smaller window (⌘-)")
                    .contextMenu {
                        Button(state.localizer.languageCode == "ru" ? "Сбросить к компактному размеру" : "Reset to Compact Size") {
                            state.resetWindowSizeToCompact()
                        }
                    }

                    Button {
                        state.stepWindowSize(by: 1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .buttonStyle(GlassClusterIconButtonStyle())
                    .keyboardShortcut("=", modifiers: .command)
                    .help(state.localizer.languageCode == "ru" ? "Увеличить окно (⌘+)" : "Larger window (⌘+)")
                    .contextMenu {
                        Button(state.localizer.languageCode == "ru" ? "Сбросить к компактному размеру" : "Reset to Compact Size") {
                            state.resetWindowSizeToCompact()
                        }
                    }

                    clusterSeparator

                    Button {
                        withAnimation(MacRayMotion.selectionSpring) {
                            state.cycleThemeMode()
                        }
                    } label: {
                        Image(systemName: state.settings.themeMode.symbolName)
                    }
                    .buttonStyle(GlassClusterIconButtonStyle(isActive: state.settings.themeMode != .system))
                    .help(
                        state.localizer.languageCode == "ru"
                            ? "Тема: \(state.settings.themeMode.localizedTitle(languageCode: "ru")) (нажмите для смены)"
                            : "Theme: \(state.settings.themeMode.localizedTitle(languageCode: "en")) (click to switch)"
                    )

                    clusterSeparator

                    Button {
                        state.toggleExpandedWindow()
                    } label: {
                        Image(systemName: state.isExpandedReadingMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(GlassClusterIconButtonStyle(isActive: state.isExpandedReadingMode))
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                    .help(state.localizer.languageCode == "ru" ? "Развернуть / свернуть окно (⌘⇧F)" : "Expand / restore window (⌘⇧F)")

                    clusterSeparator

                    Button {
                        withAnimation(MacRayMotion.selectionSpring) {
                            if state.isFloatingPanelDetached {
                                state.toggleFloatingDetached()
                            } else {
                                state.toggleTranslatorPin()
                            }
                        }
                    } label: {
                        Image(systemName: (state.isTranslatorPinned || state.isFloatingPanelDetached) ? "pin.fill" : "pin")
                    }
                    .buttonStyle(GlassClusterIconButtonStyle(isActive: state.isTranslatorPinned || state.isFloatingPanelDetached))
                    .help(state.t("translator.pin"))
                    .contextMenu {
                        Button(state.isFloatingPanelDetached ? (state.localizer.languageCode == "ru" ? "Вернуть в поповер" : "Dock to Menu Bar") : (state.localizer.languageCode == "ru" ? "Открепить как окно" : "Detach as Floating Panel")) {
                            state.toggleFloatingDetached()
                        }
                    }

                    clusterSeparator

                    Button {
                        HapticFeedback.light()
                        withAnimation(MacRayMotion.panelSpring) {
                            if state.availableRelease != nil {
                                state.selectedSection = .general
                            }
                            state.isShowingSettingsInWindow = true
                        }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "gearshape")
                            if state.availableRelease != nil {
                                Circle()
                                    .fill(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                                    .frame(width: 7, height: 7)
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1))
                                    .offset(x: 3, y: -3)
                            }
                        }
                    }
                    .buttonStyle(GlassClusterIconButtonStyle())
                    .keyboardShortcut(",", modifiers: .command)
                    .help(
                        state.availableRelease != nil
                            ? (state.localizer.languageCode == "ru" ? "Настройки — доступно обновление!" : "Settings — update available!")
                            : state.t("menubar.action.openSettingsShort")
                    )
                }
            }
            .layoutPriority(2)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: MacRayLayoutMetrics.topBarHeight)
    }

    private var clusterSeparator: some View {
        Rectangle()
            .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.12))
            .frame(width: 0.5, height: 14)
    }

    private var sourceMoreMenu: some View {
        let isOther = !visibleSourceTabs.contains(where: { $0.code == state.settings.translationSourceLanguage })
        return Menu {
            Button("✨ Auto") {
                HapticFeedback.light()
                withAnimation(MacRayMotion.selectionSpring) {
                    state.settings.translationSourceLanguage = "auto"
                }
                state.persistSettings()
                state.triggerPopoverTranslation(clearStaleOutput: true)
            }
            Divider()
            ForEach(TranslatorLanguageOption.allSupported) { lang in
                Button(lang.menuDisplayTitle) {
                    HapticFeedback.light()
                    withAnimation(MacRayMotion.selectionSpring) {
                        state.settings.translationSourceLanguage = lang.code
                    }
                    state.persistSettings()
                    state.triggerPopoverTranslation(clearStaleOutput: true)
                }
            }
        } label: {
            moreMenuPillLabel(
                selectedTitle: isOther ? TranslatorLanguageOption.label(for: state.settings.translationSourceLanguage) : nil,
                matchedID: "sourceActivePill",
                namespace: sourceTabNamespace
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var targetMoreMenu: some View {
        let isOther = !visibleTargetTabs.contains(where: { $0.code == state.settings.translationTargetLanguage })
        return Menu {
            ForEach(TranslatorLanguageOption.allSupported) { lang in
                Button(lang.menuDisplayTitle) {
                    HapticFeedback.light()
                    withAnimation(MacRayMotion.selectionSpring) {
                        state.settings.translationTargetLanguage = lang.code
                    }
                    state.persistSettings()
                    state.triggerPopoverTranslation(clearStaleOutput: true)
                }
            }
        } label: {
            moreMenuPillLabel(
                selectedTitle: isOther ? TranslatorLanguageOption.label(for: state.settings.translationTargetLanguage) : nil,
                matchedID: "targetActivePill",
                namespace: targetTabNamespace
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func moreMenuPillLabel(
        selectedTitle: String?,
        matchedID: String,
        namespace: Namespace.ID
    ) -> some View {
        let isSelected = selectedTitle != nil
        return Group {
            if let selectedTitle {
                Text(selectedTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                    .allowsTightening(true)
                    .padding(.horizontal, 9)
            } else {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .frame(width: 26)
            }
        }
        .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
        .background {
            if isSelected {
                TactileActivePillBackground()
                    .matchedGeometryEffect(id: matchedID, in: namespace)
            }
        }
        .contentShape(Capsule())
    }

    // MARK: - 2. Clean Two-Column Input & Output Panes with Centered ⇄ Swap Button

    private var twoColumnSplitBody: some View {
        let hairlineColor = AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme)

        return VStack(spacing: 0) {
            ZStack(alignment: .center) {
                HStack(spacing: 10) {
                    leftInputTextArea
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.085),
                                    lineWidth: 0.85
                                )
                        }

                    rightOutputTextArea
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.085),
                                    lineWidth: 0.85
                                )
                        }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Floating 36x36 Apple Liquid Glass circular swap lens centered between both Liquid Glass cards
                CircularSwapButton(rotation: swapRotation) {
                    withAnimation(MacRayMotion.swapSpring) {
                        swapRotation += 180
                        state.swapTranslatorLanguages()
                    }
                }
                .help(state.t("translator.swap"))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            toneAndRefinementStrip
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

            Rectangle()
                .fill(hairlineColor)
                .frame(height: 0.5)

            HStack(spacing: 0) {
                leftBottomToolbar
                Rectangle()
                    .fill(hairlineColor)
                    .frame(width: 0.5)
                rightBottomToolbar
            }
            .frame(height: MacRayLayoutMetrics.bottomToolbarHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var toneAndRefinementStrip: some View {
        let langCode = state.localizer.languageCode
        let availability = state.aiControlsAvailability()

        return HStack(spacing: 8) {
            LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
                HStack(spacing: 2) {
                    ForEach(MacRayTranslationStyle.allCases) { style in
                        let isSelected = (state.settings.selectedTranslationStyle == style)
                        Button {
                            state.selectTranslationStyle(style)
                        } label: {
                            Text(style.localizedTitle(languageCode: langCode))
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.white : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .allowsTightening(true)
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .background {
                                    if isSelected {
                                        Capsule().fill(AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                                    }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!availability.canUseStyles)
                        .opacity(availability.canUseStyles ? 1.0 : 0.55)
                    }
                }
            }
            .help(availability.hint ?? (langCode == "ru" ? "Тон перевода (работает с ИИ-провайдером)" : "Translation tone (requires AI provider)"))

            Spacer(minLength: 6)

            LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
                HStack(spacing: 2) {
                    ForEach(MacRayTranslationRefinement.allCases) { refinement in
                        let isSelected = (state.selectedRefinement == refinement)
                        let isLoading = (state.loadingRefinement == refinement)
                        let isCompleted = (state.completedRefinement == refinement)
                        Button {
                            state.triggerRefinement(refinement)
                        } label: {
                            HStack(spacing: 4) {
                                if isLoading {
                                    ProgressView().controlSize(.mini).scaleEffect(0.65)
                                } else if isCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(isSelected ? Color.white : Color.green)
                                }
                                Text(refinement.localizedTitle(languageCode: langCode))
                                    .font(.system(size: 11.5, weight: (isSelected || isLoading) ? .semibold : .medium))
                                    .foregroundStyle(
                                        isSelected
                                            ? Color.white
                                            : (isLoading
                                                ? AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
                                                : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                                    )
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .allowsTightening(true)
                            }
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background {
                                if isSelected {
                                    Capsule().fill(isCompleted ? Color.green : AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme))
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!availability.canUseRefinements && !isSelected)
                        .opacity((availability.canUseRefinements || isSelected) ? 1.0 : 0.50)
                    }
                }
            }
            .help(availability.hint ?? (langCode == "ru" ? "ИИ-доработка перевода (повторный клик снимает режим)" : "AI refinement (click again to reset)"))
        }
        .frame(maxWidth: .infinity)
    }

    private var leftInputTextArea: some View {
        ZStack(alignment: .topTrailing) {
            ZStack(alignment: .topLeading) {
                SpellCheckingTextView(
                    text: $state.translatorSourceText,
                    spellCheckEnabled: state.settings.translatorSpellCheckEnabled,
                    autoCorrectEnabled: state.settings.translatorAutoCorrectEnabled,
                    languageCode: state.localizer.languageCode,
                    isDarkMode: state.isEffectiveDarkMode,
                    onSubmit: {
                        state.triggerPopoverTranslation(finalizeHistory: true, force: true)
                    },
                    onSuggestionApplied: {
                        state.triggerPopoverTranslation()
                    },
                    onResetAutoSwitchBuffer: {
                        state.resetAutoSwitchTypingBuffer()
                    }
                )
                .padding(.trailing, 32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if state.translatorSourceText.isEmpty {
                    Text(state.t("translator.placeholder"))
                        .font(.system(size: 15.5))
                        .foregroundStyle(AppleLiquidGlassTokens.placeholderText(colorScheme: colorScheme))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(.top, 14)
                        .padding(.leading, 19)
                        .padding(.trailing, 36)
                        .allowsHitTesting(false)
                }
            }

            if !state.translatorSourceText.isEmpty {
                Button {
                    HapticFeedback.light()
                    withAnimation(.easeOut(duration: 0.16)) {
                        state.clearTranslator()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(TactileCircularDiscButtonStyle(diameter: 26))
                .padding(.top, 12)
                .padding(.trailing, 14)
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
                .animation(.easeOut(duration: 0.16), value: state.translatorSourceText.isEmpty)
                .help(state.t("translator.clear"))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            colorScheme == .dark
                ? Color(red: 0.08, green: 0.12, blue: 0.21).opacity(0.56)
                : Color.white.opacity(0.86)
        )
    }

    private var rightOutputTextArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                Text(state.translatorOutputText.isEmpty ? state.t("translator.outputPlaceholder") : state.translatorOutputText)
                    .font(.system(size: state.settings.translationTargetLanguage == "th" ? 18 : 17))
                    .lineSpacing(5)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(
                        state.translatorOutputText.isEmpty
                            ? AppleLiquidGlassTokens.placeholderText(colorScheme: colorScheme)
                            : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                    )
                    .opacity(state.isTranslatingInPopover && !state.isStreamingAI && !state.translatorOutputText.isEmpty ? 0.52 : 1.0)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(MacRayMotion.textFade, value: state.translatorOutputText)
                    .animation(MacRayMotion.textFade, value: state.isTranslatingInPopover)
            }

            if let note = state.translatorStatusNote {
                HStack(alignment: .center, spacing: 8) {
                    Text(note)
                        .font(.system(size: 13))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(state.t("onboarding.perm.openSettings")) {
                        PermissionsService.openTranslationLanguageSettings()
                    }
                    .buttonStyle(CleanBorderedButtonStyle())
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if !state.translatorOutputText.isEmpty || state.isTranslatingInPopover {
                HStack(spacing: 8) {
                    translationSourceBadge
                    Spacer(minLength: 0)
                }
                .transition(.opacity)
            }
        }
        .padding(.top, 14)
        .padding(.leading, 22)
        .padding(.trailing, 16)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            colorScheme == .dark
                ? Color(red: 0.05, green: 0.08, blue: 0.15).opacity(0.68)
                : Color(red: 0.96, green: 0.98, blue: 1.00).opacity(0.76)
        )
    }

    private var leftBottomToolbar: some View {
        HStack(alignment: .center, spacing: 8) {
            paneIconButton(systemName: "doc.on.clipboard", tooltip: state.t("translator.pasteClipboard")) {
                state.pasteClipboardIntoTranslator()
            }

            Spacer(minLength: 4)

            Button {
                HapticFeedback.medium()
                state.triggerPopoverTranslation(finalizeHistory: true, force: true)
            } label: {
                Text(state.t("translator.translateNow"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                    .allowsTightening(true)
            }
            .buttonStyle(PrimaryPillButtonStyle(minWidth: 98))
            .disabled(state.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rightBottomToolbar: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                HapticFeedback.medium()
                state.commitCurrentTranslationToHistory()
                state.copyToClipboard(state.translatorOutputText)
                withAnimation(.snappy(duration: 0.20)) {
                    copiedFeedback = true
                }
                Task {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    HapticFeedback.subtle()
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    withAnimation(.easeOut(duration: 0.18)) {
                        copiedFeedback = false
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12.5, weight: .medium))
                    Text(copiedFeedback ? state.t("donation.copiedShort") : state.t("donation.copy"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                        .allowsTightening(true)
                }
            }
            .buttonStyle(CleanBorderedButtonStyle(tint: copiedFeedback ? .green : nil, fullWidth: true))
            .disabled(state.translatorOutputText.isEmpty)

            Button {
                state.pasteTranslationIntoActiveApp()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("\(state.t("translator.pasteIntoApp")) ⌘↩")
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                        .allowsTightening(true)
                }
            }
            .buttonStyle(PrimaryPillButtonStyle(fullWidth: true))
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(state.translatorOutputText.isEmpty)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var translationSourceBadge: some View {
        let source = state.translatorEngineSource
        let fallbackHint = state.translatorFallbackShortHint
        let badgeText = fallbackHint.map { "\(source.badgeTitle) · \($0)" } ?? source.badgeTitle
        let isOfflineFallback = (!source.isAIProvider && fallbackHint != nil)
        let isAIFailover = (source.isAIProvider && fallbackHint != nil)
        let accentTint: Color? = isOfflineFallback ? .orange : (isAIFailover ? .teal : (source.isAIProvider ? .accentColor : nil))
        let dotColor: Color = isOfflineFallback ? .orange : (isAIFailover ? .teal : (source.isAIProvider ? .accentColor : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme).opacity(0.75)))
        let textColor: Color = isOfflineFallback ? .orange : (isAIFailover ? .teal : (source.isAIProvider ? .accentColor : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme)))

        return HStack(spacing: 6) {
            if state.isTranslatingInPopover {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.78)
            } else {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
            }
            Text(state.isTranslatingInPopover && state.translatorOutputText.isEmpty ? state.t("translator.translating") : badgeText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(TactileEngineBadgeBackground(accentColor: accentTint))
        .help(state.translatorFallbackDetail ?? badgeText)
    }

    private var historyPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text(state.t("translator.history"))
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Spacer()
                if !state.translationHistory.isEmpty {
                    Button(state.t("translator.clearHistory")) {
                        state.clearTranslationHistory()
                    }
                    .buttonStyle(CleanBorderedButtonStyle())
                }
            }

            Divider()

            if state.translationHistory.isEmpty {
                Text(state.t("translator.historyEmpty"))
                    .font(.system(size: 13))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(state.translationHistory) { entry in
                            Button {
                                state.translatorSourceText = entry.sourceText
                                state.translatorOutputText = entry.translatedText
                                isHistoryPopoverPresented = false
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(entry.sourceLanguageCode.uppercased()) → \(entry.targetLanguageCode.uppercased()) · \(entry.sourceText)")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                                        .lineLimit(1)
                                    Text(entry.translatedText)
                                        .font(.system(size: entry.targetLanguageCode == "th" ? 15.5 : 14, weight: .medium))
                                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                                        .lineLimit(2)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background {
                                    AppleFrostedGlassSurface(
                                        shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                        rimWidth: 0.75
                                    )
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(14)
        .frame(width: 340)
        .background(LiquidGlassPopoverCanvas())
        .overlay {
            LiquidGlassPopoverBorderOverlay(cornerRadius: 12)
        }
        .environment(\.colorScheme, state.resolvedSwiftUIColorScheme)
        .preferredColorScheme(state.resolvedSwiftUIColorScheme)
    }

    private func paneIconButton(
        systemName: String,
        tooltip: String,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
        }
        .buttonStyle(CleanIconButtonStyle())
        .disabled(isDisabled)
        .help(tooltip)
    }
}

// MARK: - Animated Tactile 3D Language Tab Pill & Circular Center Swap Disc

private struct CircularSwapButton: View {
    let rotation: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 14, weight: .semibold))
                .rotationEffect(.degrees(rotation))
        }
        .buttonStyle(TactileCircularDiscButtonStyle(diameter: 36))
        .focusEffectDisabled()
    }
}

private struct LanguageTabPillView: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let isSelected: Bool
    let matchedID: String
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(
                    isSelected
                        ? Color.white
                        : (isHovered
                            ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                            : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                )
                .lineLimit(1)
                .minimumScaleFactor(0.86)
                .allowsTightening(true)
                .padding(.horizontal, 10)
                .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
                .background {
                    if isSelected {
                        TactileActivePillBackground()
                            .matchedGeometryEffect(id: matchedID, in: namespace)
                    } else if isHovered {
                        TactileHoverPillBackground()
                    }
                }
                .contentShape(Capsule())
                .offset(y: (!isSelected && isHovered) ? -0.5 : 0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovered)
    }
}
