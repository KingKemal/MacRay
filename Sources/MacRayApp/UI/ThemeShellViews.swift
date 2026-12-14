import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI

/// In-window Settings view rendered seamlessly inside the exact same popover or floating panel
/// as the translator, with animated category pills and a top-right `×` close button returning to Translator.
public struct InWindowSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    let onClose: () -> Void

    @Namespace private var sectionTabNamespace

    public init(state: MacRayAppState, onClose: @escaping () -> Void) {
        self.state = state
        self.onClose = onClose
    }

    public var body: some View {
        let hairlineColor = AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme)

        return VStack(spacing: 0) {
            settingsHeaderBar
            Rectangle().fill(hairlineColor).frame(height: 0.5)
            SettingsSectionRouter(state: state, section: state.selectedSection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(hairlineColor).frame(height: 0.5)
            settingsFooterBar
        }
        .environment(\.layoutDirection, state.localizer.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private var settingsHeaderBar: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                HapticFeedback.light()
                onClose()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .buttonStyle(TopBarIconButtonStyle(width: MacRayLayoutMetrics.utilityButtonSize))
            .keyboardShortcut(.escape, modifiers: [])
            .help(state.localizer.languageCode == "ru" ? "Вернуться к переводчику (Esc)" : "Back to Translator (Esc)")

            Spacer(minLength: 4)

            // Centered Apple Liquid Glass tab bar with 5 cleanly structured tabs
            ScrollView(.horizontal, showsIndicators: false) {
                LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
                    HStack(alignment: .center, spacing: 3) {
                        ForEach(SettingsSection.allCases) { section in
                            SettingsCategoryPill(
                                title: shortSectionTitle(for: section),
                                symbolName: section.symbolName,
                                isSelected: state.selectedSection == section,
                                namespace: sectionTabNamespace
                            ) {
                                HapticFeedback.light()
                                withAnimation(MacRayMotion.selectionSpring) {
                                    state.selectedSection = section
                                }
                            }
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            HStack(spacing: MacRayLayoutMetrics.utilityButtonSpacing) {
                Button {
                    withAnimation(MacRayMotion.selectionSpring) {
                        state.cycleThemeMode()
                    }
                } label: {
                    Image(systemName: state.settings.themeMode.symbolName)
                }
                .buttonStyle(TopBarIconButtonStyle(width: MacRayLayoutMetrics.utilityButtonSize, isActive: state.settings.themeMode != .system))
                .help(
                    state.localizer.languageCode == "ru"
                        ? "Тема: \(state.settings.themeMode.localizedTitle(languageCode: "ru")) (нажмите для смены)"
                        : "Theme: \(state.settings.themeMode.localizedTitle(languageCode: "en")) (click to switch)"
                )

                Button {
                    HapticFeedback.light()
                    StatusBarPopoverController.shared.closePopover()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(TopBarIconButtonStyle(width: MacRayLayoutMetrics.utilityButtonSize))
                .help(state.localizer.languageCode == "ru" ? "Закрыть окно" : "Close window")
            }
        }
        .padding(.horizontal, MacRayLayoutMetrics.horizontalMargin)
        .frame(height: MacRayLayoutMetrics.topBarHeight)
    }

    private var settingsFooterBar: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.permissions.accessibilityGranted && state.isEventTapRunning ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text("MacRay v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild))")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineLimit(1)
            }

            Spacer(minLength: 10)

            Button {
                HapticFeedback.medium()
                NSApplication.shared.terminate(nil)
            } label: {
                Text(state.t("menubar.action.quit"))
                    .lineLimit(1)
            }
            .buttonStyle(CleanBorderedButtonStyle(tint: .red, height: MacRayLayoutMetrics.settingsButtonHeight))
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
    }

    private func shortSectionTitle(for section: SettingsSection) -> String {
        let lang = state.localizer.languageCode
        if lang == "ru" {
            switch section {
            case .translator: return "Перевод и ИИ"
            case .switcher: return "Раскладка"
            case .general: return "Интерфейс"
            case .syncAndLogs: return "Логи и синк"
            case .support: return "О проекте"
            }
        }
        if lang == "th" {
            switch section {
            case .translator: return "แปลและ AI"
            case .switcher: return "แป้นพิมพ์"
            case .general: return "หน้าต่าง"
            case .syncAndLogs: return "ซิงค์และล็อก"
            case .support: return "เกี่ยวกับ"
            }
        }
        switch section {
        case .translator: return "AI & Translate"
        case .switcher: return "Layout"
        case .general: return "Interface"
        case .syncAndLogs: return "Sync & Logs"
        case .support: return "About"
        }
    }
}

private struct SettingsCategoryPill: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let symbolName: String
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .foregroundStyle(
                isSelected
                    ? Color.white
                    : (isHovered
                        ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            )
            .padding(.horizontal, 11)
            .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
            .background {
                if isSelected {
                    TactileActivePillBackground()
                        .matchedGeometryEffect(id: "activeSettingsTab", in: namespace)
                } else if isHovered {
                    TactileHoverPillBackground()
                }
            }
            .contentShape(Capsule())
            .offset(y: (!isSelected && isHovered) ? -0.5 : 0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(MacRayMotion.hoverEase, value: isHovered)
    }
}

// MARK: - Clean In-Window 3-Step First-Launch Setup Wizard (Languages & Style, Translation Engines, Permissions)

public struct OnboardingWizardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var step: Int = 1

    private let layoutLanguages = ["en", "ru", "de", "fr", "es", "uk", "kk", "tr", "pl", "pt", "it"]

    public init(state: MacRayAppState) {
        self.state = state
    }

    private var isRU: Bool {
        state.localizer.languageCode == "ru"
    }

    public var body: some View {
        let hairlineColor = AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme)

        VStack(spacing: 14) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(1...3, id: \.self) { index in
                        Capsule()
                            .fill(
                                index <= step
                                    ? AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
                                    : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme).opacity(0.24)
                            )
                            .frame(height: 5)
                            .animation(MacRayMotion.layoutSpring, value: step)
                    }
                }

                Text("\(step) / 3")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                Button {
                    HapticFeedback.light()
                    state.completeOnboarding()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(TopBarIconButtonStyle(width: MacRayLayoutMetrics.utilityButtonSize))
                .help(isRU ? "Завершить и закрыть мастер" : "Finish & close wizard")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            ScrollView {
                Group {
                    if step == 1 {
                        onboardingStep1LanguagesAndStyle
                    } else if step == 2 {
                        onboardingStep2EnginesCheck
                    } else {
                        onboardingStep3Permissions
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
                .transition(.opacity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(hairlineColor).frame(height: 0.5)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                if step > 1 {
                    Button(state.t("onboarding.button.back")) {
                        withAnimation(MacRayMotion.layoutSpring) {
                            step -= 1
                        }
                    }
                    .buttonStyle(CleanBorderedButtonStyle(minWidth: 120))
                }

                Spacer()

                if step < 3 {
                    Button(state.t("onboarding.button.next")) {
                        state.persistSettings()
                        withAnimation(MacRayMotion.layoutSpring) {
                            step += 1
                        }
                    }
                    .buttonStyle(PrimaryPillButtonStyle(minWidth: 130))
                } else {
                    Button(state.t("onboarding.button.finish")) {
                        withAnimation(MacRayMotion.panelSpring) {
                            state.completeOnboarding()
                        }
                    }
                    .buttonStyle(PrimaryPillButtonStyle(minWidth: 160))
                }
            }
            .padding(.horizontal, 20)
            .frame(height: MacRayLayoutMetrics.bottomToolbarHeight)
        }
        .background(LiquidGlassPopoverCanvas())
        .onAppear {
            state.refreshPermissions()
            Task {
                state.appleIntelligenceStatus = await AppleIntelligenceService.shared.status()
            }
        }
    }

    private var onboardingStep1LanguagesAndStyle: some View {
        GlassSectionCard {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 14) {
                    Image("MacRayBrandIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 52, height: 52)
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.12), radius: 6, x: 0, y: 3)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(state.t("onboarding.step1.title")) v\(AppUpdateConfig.currentVersion)")
                            .font(.system(size: 18.5, weight: .bold))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(
                            isRU
                                ? "Выберите родной и целевой языки, стиль перевода по умолчанию и тему оформления."
                                : "Choose your native and target languages, default translation tone, and appearance."
                        )
                        .font(.system(size: 13))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                HStack(spacing: 12) {
                    DescribedPicker(
                        title: isRU ? "Родной язык (раскладка)" : "Native Language",
                        description: isRU ? "Основной язык общения и переключения." : "Primary language for typing & bidirectional flip.",
                        selection: $state.settings.secondaryLanguageCode
                    ) {
                        ForEach(layoutLanguages, id: \.self) { code in
                            Text(TranslatorLanguageOption.label(for: code)).tag(code)
                        }
                    }

                    DescribedPicker(
                        title: isRU ? "Целевой язык перевода" : "Target Translation Language",
                        description: isRU ? "Язык перевода по умолчанию." : "Default destination language.",
                        selection: $state.settings.translationTargetLanguage
                    ) {
                        ForEach(TranslatorLanguageOption.allSupported) { option in
                            Text(option.menuDisplayTitle).tag(option.code)
                        }
                    }
                }

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isRU ? "Стиль перевода по умолчанию" : "Default Translation Style")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(isRU ? "Применяется при запуске и запоминается для каждого приложения." : "Used by default and remembered per application.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }
                    Spacer()
                    Picker(
                        "",
                        selection: Binding(
                            get: { state.settings.selectedTranslationStyle },
                            set: { style in
                                state.settings.selectedTranslationStyle = style
                                state.selectedToneID = style.rawValue
                                state.persistSettings()
                            }
                        )
                    ) {
                        ForEach(MacRayTranslationStyle.allCases) { style in
                            Text(style.localizedTitle(languageCode: state.localizer.languageCode)).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)
                }

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    DescribedPicker(
                        title: state.t("setting.language.title"),
                        description: state.t("setting.language.desc"),
                        selection: $state.settings.uiLanguageCode
                    ) {
                        ForEach(SupportedLanguage.all) { lang in
                            Text(lang.code == "system" ? lang.nativeName : "\(lang.nativeName) (\(lang.englishName))")
                                .tag(lang.code)
                        }
                    }

                    Picker(
                        "",
                        selection: Binding(
                            get: { state.settings.themeMode },
                            set: { newMode in
                                withAnimation(MacRayMotion.selectionSpring) {
                                    state.setThemeMode(newMode)
                                }
                            }
                        )
                    ) {
                        ForEach(MacRayThemeMode.allCases) { mode in
                            Text(mode.localizedTitle(languageCode: state.localizer.languageCode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 196)
                }
            }
        }
    }

    private var onboardingStep2EnginesCheck: some View {
        let configuredCount = MacRayAIProvider.visibleProviders.filter { state.configuredProviderKeys[$0] == true }.count
        let aiReady = state.appleIntelligenceStatus.isAvailable

        return GlassSectionCard {
            VStack(alignment: .leading, spacing: 13) {
                Text(isRU ? "Проверка движков перевода и каскада" : "Translation Engines & Cascade Readiness")
                    .font(.system(size: 18.5, weight: .bold))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))

                Text(
                    isRU
                        ? "MacRay комбинирует облачный ИИ-каскад, локальный Apple Intelligence и системный Apple Offline — перевод работает всегда, даже без сети."
                        : "MacRay combines your cloud AI cascade, on-device Apple Intelligence, and Apple Offline so translation works anywhere."
                )
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)

                Divider()

                engineStatusRow(
                    icon: "apple.intelligence",
                    fallbackIcon: "cpu.fill",
                    title: "Apple Intelligence (Foundation Models)",
                    subtitle: aiReady
                        ? (isRU ? "Готов на этом Mac — локальный ИИ без ключей и облака" : "Ready on this Mac — free on-device AI with zero API keys")
                        : (isRU ? "Статус: \(state.appleIntelligenceStatus.rawValue) (используется облачный ИИ или Apple Offline)" : "Status: \(state.appleIntelligenceStatus.rawValue) (falls back to cloud AI or Apple Offline)"),
                    badge: aiReady ? (isRU ? "Готов ✓" : "Ready ✓") : (isRU ? "Резерв" : "Standby"),
                    tint: aiReady ? .green : .secondary
                )

                Divider()

                engineStatusRow(
                    icon: "sparkles",
                    fallbackIcon: "sparkles",
                    title: isRU ? "Облачный каскад (Groq → Gemini → OpenRouter)" : "Cloud AI Cascade (Groq → Gemini → OpenRouter)",
                    subtitle: configuredCount > 0
                        ? (isRU ? "Подключено провайдеров с ключами: \(configuredCount)" : "Configured cloud providers: \(configuredCount)")
                        : (isRU ? "Ключи можно добавить в Настройках → Перевод и ИИ для максимальной скорости и стилей." : "Add free BYOK keys anytime in Settings → AI & Translate for styles & streaming."),
                    badge: configuredCount > 0 ? "\(configuredCount) API ✓" : (isRU ? "Опционально" : "Optional"),
                    tint: configuredCount > 0 ? .cyan : .orange
                )

                Divider()

                engineStatusRow(
                    icon: "globe",
                    fallbackIcon: "globe",
                    title: "Apple Offline Translation",
                    subtitle: isRU
                        ? "Встроенный системный перевод macOS — мгновенный офлайн-резерв без интернета."
                        : "Built-in macOS translation engine — always available offline with zero setup.",
                    badge: isRU ? "Активен ✓" : "Active ✓",
                    tint: .green
                )
            }
        }
    }

    private func engineStatusRow(
        icon: String,
        fallbackIcon: String,
        title: String,
        subtitle: String,
        badge: String,
        tint: Color
    ) -> some View {
        let resolvedSymbol = NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil ? icon : fallbackIcon
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: resolvedSymbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Text(badge)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(tint.opacity(0.15)))
        }
    }

    private var onboardingStep3Permissions: some View {
        GlassSectionCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(state.t("onboarding.step2.title"))
                    .font(.system(size: 18.5, weight: .bold))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Text(state.t("onboarding.step2.subtitle"))
                    .font(.system(size: 13.5))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: state.permissions.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(state.permissions.accessibilityGranted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.t("onboarding.perm.accessibility"))
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(state.permissions.accessibilityGranted ? state.t("onboarding.perm.granted") : state.t("onboarding.perm.needed"))
                            .font(.system(size: 13))
                            .foregroundStyle(state.permissions.accessibilityGranted ? .green : .orange)
                    }
                    Spacer()
                    Button(state.t("onboarding.perm.openSettings")) {
                        PermissionsService.promptAccessibilityPermission()
                        PermissionsService.openAccessibilitySettings()
                    }
                    .buttonStyle(PrimaryPillButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                }

                HStack {
                    Text(
                        isRU
                            ? "Шорткаты готовы: \(state.settings.translateHotkey.displayString) переводчик · \(state.settings.inlineBarHotkey.displayString) инлайн-бар · \(state.settings.inlineReadHotkey.displayString) чтение"
                            : "Shortcuts ready: \(state.settings.translateHotkey.displayString) translator · \(state.settings.inlineBarHotkey.displayString) inline bar · \(state.settings.inlineReadHotkey.displayString) reading"
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                    Spacer()
                    Button {
                        state.refreshPermissions()
                    } label: {
                        Label(
                            isRU ? "Проверить снова" : "Refresh Status",
                            systemImage: "arrow.clockwise"
                        )
                        .lineLimit(1)
                    }
                    .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                }
            }
        }
    }
}

public struct MacRaySmoothThemeTransition: ViewModifier {
    let isDark: Bool
    public func body(content: Content) -> some View {
        content
            .animation(MacRayMotion.themeFade, value: isDark)
    }
}

public extension View {
    func macRaySmoothThemeTransition(isDark: Bool) -> some View {
        modifier(MacRaySmoothThemeTransition(isDark: isDark))
    }
}
