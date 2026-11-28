import AppKit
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
        let response = try await session.translate(text)
        return response.targetText
    }
}

/// Clean, native, dynamically resizable Two-Column Translator & In-Window Settings container
/// anchored inside a native macOS `NSPopover` (with top pointer arrow), featuring Genie-like
/// scale-from-anchor transitions, animated language pills, circular swap control, source engine badge,
/// toggleable history popover, and symmetrical bottom action bars.
public struct MenuBarPopoverView: View {
    @Bindable var state: MacRayAppState

    @State private var copiedFeedback: Bool = false
    @State private var debounceTask: Task<Void, Never>?
    @State private var swapRotation: Double = 0
    @State private var clearButtonHovered: Bool = false
    @State private var isHistoryPopoverPresented: Bool = false
    @State private var savedTranslatorSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    @State private var dragStartSize: NSSize?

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
                        withAnimation(.snappy(duration: 0.24)) {
                            state.isShowingSettingsInWindow = false
                        }
                    }
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .trailing)), removal: .opacity))
                } else {
                    translatorContent
                        .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .leading)), removal: .opacity))
                }
            }
            .animation(.snappy(duration: 0.24), value: state.isShowingSettingsInWindow)
            .animation(.snappy(duration: 0.24), value: state.showOnboarding)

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
        .background(Color(nsColor: .windowBackgroundColor))
        .scaleEffect(state.isPopoverContentExpanded ? 1.0 : 0.93, anchor: .top)
        .opacity(state.isPopoverContentExpanded ? 1.0 : 0.0)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: state.isPopoverContentExpanded)
        .environment(\.layoutDirection, state.localizer.isRightToLeft ? .rightToLeft : .leftToRight)
        .animation(.easeInOut(duration: 0.20), value: state.toastMessage)
        .onChange(of: state.isShowingSettingsInWindow) { _, showingSettings in
            syncPopoverHeightForMode(showingSettings: showingSettings || state.showOnboarding)
        }
        .onChange(of: state.showOnboarding) { _, onboarding in
            syncPopoverHeightForMode(showingSettings: onboarding || state.isShowingSettingsInWindow)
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
            debounceTask?.cancel()
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                state.clearTranslator()
                return
            }
            debounceTask = Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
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
            let target = NSSize(width: max(current.width, 680), height: max(current.height, 520))
            controller.updatePopoverSize(target, animated: true)
        } else {
            controller.updatePopoverSize(savedTranslatorSize, animated: true)
        }
    }

    private var translatorContent: some View {
        VStack(spacing: 0) {
            topLanguageBar
            Divider()
            twoColumnSplitBody
        }
    }

    /// Subtle interactive resize grip in the bottom-right corner dynamically resizing the native `NSPopover`.
    private var popoverResizeHandle: some View {
        Image(systemName: "line.3.horizontal.decrease")
            .font(.system(size: 9, weight: .semibold))
            .rotationEffect(.degrees(-45))
            .foregroundStyle(Color.secondary.opacity(0.5))
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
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
                        dragStartSize = nil
                    }
            )
            .padding(2)
            .help(state.localizer.languageCode == "ru" ? "Потяните, чтобы изменить размер" : "Drag to resize")
    }

    // MARK: - 1. Clean Symmetrical Top Language Bar (No Swap Button Here)

    private var topLanguageBar: some View {
        HStack(alignment: .center, spacing: 0) {
            // Left header: Auto · Русский · English · •••
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .center, spacing: 6) {
                    ForEach(TranslatorLanguageOption.sourceQuickTabs) { tab in
                        let isSelected = state.settings.translationSourceLanguage == tab.code
                        let displayTitle: String = {
                            if tab.code == "auto", isSelected, let detected = state.translatorDetectedSourceCode {
                                return "Auto · \(TranslatorLanguageOption.label(for: detected))"
                            }
                            return tab.shortLabel
                        }()
                        LanguageTabPillView(
                            title: displayTitle,
                            isSelected: isSelected,
                            matchedID: "sourceActivePill",
                            namespace: sourceTabNamespace
                        ) {
                            withAnimation(.snappy(duration: 0.22)) {
                                state.settings.translationSourceLanguage = tab.code
                            }
                            state.persistSettings()
                            state.triggerPopoverTranslation()
                        }
                    }

                    sourceMoreMenu
                }
                .padding(.vertical, 2)
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
                .frame(height: 22)
                .opacity(0.6)

            // Right header: ไทย · Русский · English · •••
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .center, spacing: 6) {
                    ForEach(TranslatorLanguageOption.targetQuickTabs) { tab in
                        let isSelected = state.settings.translationTargetLanguage == tab.code
                        LanguageTabPillView(
                            title: tab.shortLabel,
                            isSelected: isSelected,
                            matchedID: "targetActivePill",
                            namespace: targetTabNamespace
                        ) {
                            withAnimation(.snappy(duration: 0.22)) {
                                state.settings.translationTargetLanguage = tab.code
                            }
                            state.persistSettings()
                            state.triggerPopoverTranslation()
                        }
                    }

                    targetMoreMenu
                }
                .padding(.vertical, 2)
            }
            .padding(.leading, 14)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: MacRayLayoutMetrics.topBarHeight)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var sourceMoreMenu: some View {
        let isOther = !TranslatorLanguageOption.sourceQuickTabs.contains(where: { $0.code == state.settings.translationSourceLanguage })
        return Menu {
            Button("✨ Auto") {
                withAnimation(.snappy(duration: 0.22)) {
                    state.settings.translationSourceLanguage = "auto"
                }
                state.persistSettings()
                state.triggerPopoverTranslation()
            }
            Divider()
            ForEach(TranslatorLanguageOption.allSupported) { lang in
                Button(lang.menuDisplayTitle) {
                    withAnimation(.snappy(duration: 0.22)) {
                        state.settings.translationSourceLanguage = lang.code
                    }
                    state.persistSettings()
                    state.triggerPopoverTranslation()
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
        let isOther = !TranslatorLanguageOption.targetQuickTabs.contains(where: { $0.code == state.settings.translationTargetLanguage })
        return Menu {
            ForEach(TranslatorLanguageOption.allSupported) { lang in
                Button(lang.menuDisplayTitle) {
                    withAnimation(.snappy(duration: 0.22)) {
                        state.settings.translationTargetLanguage = lang.code
                    }
                    state.persistSettings()
                    state.triggerPopoverTranslation()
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
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(.horizontal, 10)
            } else {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30)
            }
        }
        .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                    )
                    .matchedGeometryEffect(id: matchedID, in: namespace)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous))
    }

    // MARK: - 2. Clean Two-Column Input & Output Panes with Centered ⇄ Swap Button

    private var twoColumnSplitBody: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .center) {
                HStack(spacing: 0) {
                    leftInputTextArea
                    Divider()
                    rightOutputTextArea
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Circular Swap button ⇄ vertically centered directly on the vertical divider between text areas
                CircularSwapButton(rotation: swapRotation) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                        swapRotation += 180
                        state.swapTranslatorLanguages()
                    }
                }
                .help(state.t("translator.swap"))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.6)

            HStack(spacing: 0) {
                leftBottomToolbar
                Divider()
                rightBottomToolbar
            }
            .frame(height: MacRayLayoutMetrics.bottomToolbarHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var leftInputTextArea: some View {
        ZStack(alignment: .topTrailing) {
            ZStack(alignment: .topLeading) {
                SpellCheckingTextView(
                    text: $state.translatorSourceText,
                    spellCheckEnabled: state.settings.translatorSpellCheckEnabled,
                    autoCorrectEnabled: state.settings.translatorAutoCorrectEnabled,
                    languageCode: state.localizer.languageCode,
                    onSubmit: {
                        state.triggerPopoverTranslation()
                    },
                    onSuggestionApplied: {
                        state.triggerPopoverTranslation()
                    }
                )
                .padding(.trailing, 30)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if state.translatorSourceText.isEmpty {
                    Text(state.t("translator.placeholder"))
                        .font(.system(size: 15.5))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 14)
                        .padding(.leading, 19)
                        .padding(.trailing, 44)
                        .allowsHitTesting(false)
                }
            }

            if !state.translatorSourceText.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        state.clearTranslator()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(clearButtonHovered ? Color.primary : Color.secondary)
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(Color(nsColor: .controlBackgroundColor))
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color(nsColor: .separatorColor).opacity(clearButtonHovered ? 0.9 : 0.55), lineWidth: 1)
                                )
                        )
                        .scaleEffect(clearButtonHovered ? 1.06 : 1.0)
                }
                .buttonStyle(.plain)
                .onHover { clearButtonHovered = $0 }
                .animation(.easeOut(duration: 0.14), value: clearButtonHovered)
                .padding(.top, 12)
                .padding(.trailing, 14)
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
                .help(state.t("translator.clear"))
            }
        }
        .animation(.easeOut(duration: 0.16), value: state.translatorSourceText.isEmpty)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var rightOutputTextArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                Text(state.translatorOutputText.isEmpty ? state.t("translator.outputPlaceholder") : state.translatorOutputText)
                    .font(.system(size: state.settings.translationTargetLanguage == "th" ? 18 : 17))
                    .lineSpacing(5)
                    .foregroundStyle(state.translatorOutputText.isEmpty ? .tertiary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.easeInOut(duration: 0.18), value: state.translatorOutputText)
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

            if !state.translatorOutputText.isEmpty {
                HStack {
                    translationSourceBadge
                    Spacer(minLength: 0)
                }
                .transition(.opacity)
            }
        }
        .padding(.top, 14)
        .padding(.leading, 26)
        .padding(.trailing, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private var leftBottomToolbar: some View {
        HStack(alignment: .center, spacing: 8) {
            paneIconButton(systemName: "doc.on.clipboard", tooltip: state.t("translator.pasteClipboard")) {
                state.pasteClipboardIntoTranslator()
            }

            paneIconButton(
                systemName: "trash",
                tooltip: state.t("translator.clear"),
                isDisabled: state.translatorSourceText.isEmpty && state.translatorOutputText.isEmpty
            ) {
                withAnimation(.easeOut(duration: 0.16)) {
                    state.clearTranslator()
                }
            }

            if state.settings.translationHistoryEnabled {
                Button {
                    isHistoryPopoverPresented.toggle()
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .buttonStyle(CleanIconButtonStyle(tint: isHistoryPopoverPresented ? .accentColor : nil))
                .help(state.t("translator.history"))
                .popover(isPresented: $isHistoryPopoverPresented, arrowEdge: .bottom) {
                    historyPopoverContent
                }
            }

            Spacer(minLength: 8)

            Button {
                state.triggerPopoverTranslation()
            } label: {
                HStack(spacing: 6) {
                    if state.isTranslatingInPopover {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    }
                    Text(state.t("translator.translateNow"))
                        .lineLimit(1)
                }
            }
            .buttonStyle(PrimaryPillButtonStyle(minWidth: 112))
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(state.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var rightBottomToolbar: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                state.copyToClipboard(state.translatorOutputText)
                withAnimation(.snappy(duration: 0.20)) {
                    copiedFeedback = true
                }
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    withAnimation(.easeOut(duration: 0.18)) {
                        copiedFeedback = false
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .medium))
                    Text(copiedFeedback ? state.t("donation.copiedShort") : state.t("donation.copy"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                }
            }
            .buttonStyle(CleanBorderedButtonStyle(tint: copiedFeedback ? .green : nil, fullWidth: true))
            .disabled(state.translatorOutputText.isEmpty)

            Button {
                state.pasteTranslationIntoActiveApp()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 13, weight: .semibold))
                    Text(state.t("translator.pasteIntoApp"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                }
            }
            .buttonStyle(PrimaryPillButtonStyle(fullWidth: true))
            .disabled(state.translatorOutputText.isEmpty)

            Button {
                withAnimation(.snappy(duration: 0.20)) {
                    state.toggleTranslatorPin()
                }
            } label: {
                Image(systemName: state.isTranslatorPinned ? "pin.fill" : "pin")
            }
            .buttonStyle(CleanIconButtonStyle(tint: state.isTranslatorPinned ? .accentColor : nil))
            .help(state.t("translator.pin"))

            Button {
                withAnimation(.snappy(duration: 0.24)) {
                    state.isShowingSettingsInWindow = true
                }
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(CleanIconButtonStyle())
            .keyboardShortcut(",", modifiers: .command)
            .help(state.t("menubar.action.openSettingsShort"))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private var translationSourceBadge: some View {
        let source = state.translatorEngineSource
        let fallbackHint = (!source.isAIProvider) ? state.translatorFallbackShortHint : nil
        let badgeText = fallbackHint.map { "\(source.badgeTitle) · \($0)" } ?? source.badgeTitle
        let dotColor: Color = fallbackHint != nil ? .orange : (source.isAIProvider ? .accentColor : Color.secondary.opacity(0.65))
        let textColor: Color = fallbackHint != nil ? .orange : (source.isAIProvider ? .accentColor : .secondary)

        return HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(badgeText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(
                    fallbackHint != nil
                        ? Color.orange.opacity(0.10)
                        : (source.isAIProvider ? Color.accentColor.opacity(0.10) : Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            fallbackHint != nil
                                ? Color.orange.opacity(0.32)
                                : (source.isAIProvider ? Color.accentColor.opacity(0.28) : Color(nsColor: .separatorColor).opacity(0.55)),
                            lineWidth: 1
                        )
                )
        )
        .help(state.translatorFallbackDetail ?? badgeText)
    }

    private var historyPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text(state.t("translator.history"))
                    .font(.system(size: 14.5, weight: .semibold))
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
                    .foregroundStyle(.secondary)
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
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(entry.translatedText)
                                        .font(.system(size: entry.targetLanguageCode == "th" ? 15.5 : 14, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color(nsColor: .controlBackgroundColor))
                                )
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

// MARK: - Animated Language Tab Pill & Circular Center Swap Button

private struct CircularSwapButton: View {
    let rotation: Double
    let action: () -> Void

    @State private var isHovered: Bool = false
    @State private var isPressed: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(isHovered ? Color.accentColor : Color.secondary)
                .rotationEffect(.degrees(rotation))
                .frame(width: 32, height: 32, alignment: .center)
                .background(
                    Circle()
                        .fill(Color(nsColor: .windowBackgroundColor))
                        .shadow(color: Color.black.opacity(0.10), radius: 4, x: 0, y: 1)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isHovered ? Color.accentColor.opacity(0.55) : Color(nsColor: .separatorColor).opacity(0.85),
                                    lineWidth: 1
                                )
                        )
                )
                .scaleEffect(isPressed ? 0.92 : (isHovered ? 1.06 : 1.0))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .animation(.easeOut(duration: 0.12), value: isPressed)
    }
}

private struct LanguageTabPillView: View {
    let title: String
    let isSelected: Bool
    let matchedID: String
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.accentColor : (isHovered ? Color.primary : Color.secondary))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: true)
                .padding(.horizontal, 10)
                .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                            .overlay(
                                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                                    .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                            )
                            .matchedGeometryEffect(id: matchedID, in: namespace)
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovered)
    }
}
