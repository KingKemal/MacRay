import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI

/// In-window Settings view rendered seamlessly inside the exact same popover or floating panel
/// as the translator, with 6 dynamically sized category pills, unified destructive Quit footer,
/// and a top-right `×` close button.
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
        .environment(\.locale, Locale(identifier: state.localizer.languageCode))
        .environment(\.layoutDirection, state.localizer.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private var settingsTabPillTrack: some View {
        LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
            HStack(alignment: .center, spacing: 3) {
                ForEach(SettingsSection.allCases) { section in
                    SettingsCategoryPill(
                        title: state.t(section.titleKey),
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

    private var settingsHeaderBar: some View {
        let langCode = state.localizer.languageCode
        return HStack(alignment: .center, spacing: 8) {
            Button {
                HapticFeedback.light()
                onClose()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .buttonStyle(MacRayIconButtonStyle(diameter: MacRayLayoutMetrics.utilityButtonSize))
            .keyboardShortcut(.escape, modifiers: [])
            .help(
                state.tr(
                    en: "Back to Translator (Esc)",
                    ru: "Вернуться к переводчику (Esc)",
                    th: "กลับไปหน้าแปลภาษา (Esc)"
                )
            )

            Spacer(minLength: 4)

            // Dynamic single-line 6-tab bar (horizontal ScrollView used only as an ultra-narrow screen fallback)
            ViewThatFits(in: .horizontal) {
                settingsTabPillTrack
                    .fixedSize(horizontal: true, vertical: true)

                ScrollView(.horizontal, showsIndicators: false) {
                    settingsTabPillTrack
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            HStack(spacing: MacRayLayoutMetrics.utilityButtonSpacing) {
                Button {
                    withAnimation(MacRayMotion.selectionSpring) {
                        state.cycleThemeMode()
                    }
                } label: {
                    Image(systemName: state.settings.themeMode.symbolName)
                }
                .buttonStyle(
                    MacRayIconButtonStyle(
                        diameter: MacRayLayoutMetrics.utilityButtonSize,
                        isActive: state.settings.themeMode != .system
                    )
                )
                .help(
                    state.tr(
                        en: "Theme: \(state.settings.themeMode.localizedTitle(languageCode: langCode)) (click to switch)",
                        ru: "Тема: \(state.settings.themeMode.localizedTitle(languageCode: langCode)) (нажмите для смены)",
                        th: "ธีม: \(state.settings.themeMode.localizedTitle(languageCode: langCode)) (คลิกเพื่อสลับ)"
                    )
                )

                Button {
                    HapticFeedback.light()
                    StatusBarPopoverController.shared.closePopover()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(MacRayIconButtonStyle(diameter: MacRayLayoutMetrics.utilityButtonSize))
                .help(state.tr(en: "Close window", ru: "Закрыть окно", th: "ปิดหน้าต่าง"))
            }
        }
        .padding(.horizontal, MacRayLayoutMetrics.horizontalMargin)
        .frame(height: MacRayLayoutMetrics.topBarHeight)
    }

    /// Unified Settings footer shown consistently across all 6 Settings tabs (`Завершить MacRay` / `Quit MacRay`).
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
                    .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 10)

            Button {
                HapticFeedback.medium()
                NSApplication.shared.terminate(nil)
            } label: {
                Text(state.t("menubar.action.quit"))
            }
            .buttonStyle(MacRayDestructiveButtonStyle(size: .compact))
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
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
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(
                isSelected
                    ? Color.white
                    : (isHovered
                        ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            )
            .padding(.horizontal, 10)
            .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
            .fixedSize(horizontal: true, vertical: false)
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
                .buttonStyle(MacRayIconButtonStyle(diameter: MacRayLayoutMetrics.utilityButtonSize))
                .help(
                    state.tr(
                        en: "Finish & close setup wizard",
                        ru: "Завершить и закрыть мастер настройки",
                        th: "เสร็จสิ้นและปิดตัวช่วยตั้งค่า"
                    )
                )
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
                    .buttonStyle(MacRaySecondaryButtonStyle(size: .regular, minWidth: 120))
                }

                Spacer()

                if step < 3 {
                    Button(state.t("onboarding.button.next")) {
                        state.persistSettings()
                        withAnimation(MacRayMotion.layoutSpring) {
                            step += 1
                        }
                    }
                    .buttonStyle(MacRayPrimaryButtonStyle(size: .regular, minWidth: 130))
                } else {
                    Button(state.t("onboarding.button.finish")) {
                        withAnimation(MacRayMotion.panelSpring) {
                            state.completeOnboarding()
                        }
                    }
                    .buttonStyle(MacRayPrimaryButtonStyle(size: .regular, minWidth: 170))
                }
            }
            .padding(.horizontal, 20)
            .frame(height: MacRayLayoutMetrics.bottomToolbarHeight)
        }
        .background(LiquidGlassPopoverCanvas())
        .environment(\.locale, Locale(identifier: state.localizer.languageCode))
        .onAppear {
            state.refreshPermissions()
            Task {
                state.appleIntelligenceStatus = await AppleIntelligenceService.shared.status()
            }
        }
    }

    private var onboardingStep1LanguagesAndStyle: some View {
        let langCode = state.localizer.languageCode
        let styleOptions = MacRayTranslationStyle.allCases.map {
            MacRaySegmentedOption(value: $0, title: $0.localizedTitle(languageCode: langCode))
        }
        let themeOptions = MacRayThemeMode.allCases.map {
            MacRaySegmentedOption(value: $0, title: $0.localizedTitle(languageCode: langCode), symbolName: $0.symbolName)
        }

        return SettingsCard {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 14) {
                    Image("MacRayBrandIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 52, height: 52)
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.12), radius: 6, x: 0, y: 3)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(state.t("onboarding.step1.title")) v\(AppUpdateConfig.currentVersion)")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(
                            state.tr(
                                en: "Choose your native and target languages, default translation tone, and appearance.",
                                ru: "Выберите родной и целевой языки, тон перевода по умолчанию и тему оформления.",
                                th: "เลือกภาษาหลัก ภาษาปลายทาง โทนคำแปลเริ่มต้น และธีมของแอป"
                            )
                        )
                        .font(.system(size: 13))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

                SettingsCardDivider()

                HStack(spacing: 14) {
                    DescribedPicker(
                        title: state.tr(en: "Native Language", ru: "Родной язык (раскладка)", th: "ภาษาหลัก (แป้นพิมพ์)"),
                        description: state.tr(
                            en: "Primary language for typing & bidirectional flip.",
                            ru: "Основной язык общения и двустороннего переключения.",
                            th: "ภาษาหลักสำหรับการพิมพ์และการสลับสองทาง"
                        ),
                        selection: $state.settings.secondaryLanguageCode
                    ) {
                        ForEach(layoutLanguages, id: \.self) { code in
                            Text(TranslatorLanguageOption.label(for: code)).tag(code)
                        }
                    }

                    DescribedPicker(
                        title: state.tr(en: "Target Language", ru: "Целевой язык перевода", th: "ภาษาปลายทาง"),
                        description: state.tr(
                            en: "Default destination language.",
                            ru: "Язык перевода по умолчанию.",
                            th: "ภาษาปลายทางเริ่มต้นสำหรับคำแปล"
                        ),
                        selection: Binding(
                            get: { state.settings.translationTargetLanguage },
                            set: { state.selectTranslatorTargetLanguage($0) }
                        )
                    ) {
                        ForEach(TranslatorLanguageOption.allSupported) { option in
                            Text(option.menuDisplayTitle).tag(option.code)
                        }
                    }
                }

                SettingsCardDivider()

                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.tr(en: "Default Translation Tone", ru: "Тон перевода по умолчанию", th: "โทนคำแปลเริ่มต้น"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(
                            state.tr(
                                en: "Used by default and remembered per application.",
                                ru: "Применяется при запуске и запоминается для каждого приложения.",
                                th: "ใช้เป็นค่าเริ่มต้นและจดจำแยกตามแอปพลิเคชัน"
                            )
                        )
                        .font(.system(size: 12.5))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }

                    MacRaySegmentedControl(
                        options: styleOptions,
                        selection: Binding(
                            get: { state.settings.selectedTranslationStyle },
                            set: { style in
                                state.settings.selectedTranslationStyle = style
                                state.selectedToneID = style.rawValue
                                state.persistSettings()
                            }
                        ),
                        expandEqually: true,
                        height: MacRayLayoutMetrics.toneSegmentHeight
                    )
                    .frame(maxWidth: .infinity)
                }

                SettingsCardDivider()

                HStack(alignment: .center, spacing: 14) {
                    DescribedPicker(
                        title: state.t("setting.language.title"),
                        description: state.t("setting.language.desc"),
                        selection: Binding(
                            get: { state.settings.uiLanguageCode },
                            set: { state.setUILanguage($0) }
                        )
                    ) {
                        ForEach(SupportedLanguage.uiOptions) { lang in
                            Text(lang.code == "system" ? state.t("language.system") : "\(lang.nativeName) (\(lang.englishName))")
                                .tag(lang.code)
                        }
                    }

                    MacRaySegmentedControl(
                        options: themeOptions,
                        selection: Binding(
                            get: { state.settings.themeMode },
                            set: { state.setThemeMode($0) }
                        )
                    )
                }
            }
        }
    }

    private var onboardingStep2EnginesCheck: some View {
        let configuredCount = MacRayAIProvider.visibleProviders.filter { state.configuredProviderKeys[$0] == true }.count
        let aiReady = state.appleIntelligenceStatus.isAvailable
        let langCode = state.localizer.languageCode

        return SettingsCard(
            title: state.tr(
                en: "Translation Engines & Cascade Readiness",
                ru: "Проверка движков перевода и каскада",
                th: "ความพร้อมของเอนจินแปลภาษาและลำดับ AI"
            ),
            subtitle: state.tr(
                en: "MacRay combines your cloud AI cascade, on-device Apple Intelligence, and Apple Offline so translation works anywhere.",
                ru: "MacRay комбинирует облачный ИИ-каскад, локальный Apple Intelligence и системный Apple Offline — перевод работает всегда.",
                th: "MacRay ผสานลำดับ AI บนคลาวด์ Apple Intelligence ในเครื่อง และ Apple Offline ให้พร้อมใช้งานเสมอ"
            ),
            symbolName: "sparkles",
            accent: .teal
        ) {
            SettingsCardDivider()

            engineStatusRow(
                icon: "apple.intelligence",
                fallbackIcon: "cpu.fill",
                title: "Apple Intelligence (Foundation Models)",
                subtitle: aiReady
                    ? state.tr(
                        en: "Ready on this Mac — free on-device AI with zero API keys",
                        ru: "Готов на этом Mac — локальный ИИ без ключей и облака",
                        th: "พร้อมใช้งานบน Mac เครื่องนี้ — AI ในเครื่องฟรีไม่ต้องใช้ API Key"
                    )
                    : state.appleIntelligenceStatus.localizedLabel(languageCode: langCode),
                badge: aiReady
                    ? state.tr(en: "Ready ✓", ru: "Готов ✓", th: "พร้อม ✓")
                    : state.tr(en: "Standby", ru: "Резерв", th: "สำรอง"),
                tint: aiReady ? .green : .secondary
            )

            SettingsCardDivider()

            engineStatusRow(
                icon: "sparkles",
                fallbackIcon: "sparkles",
                title: state.tr(
                    en: "Cloud AI Cascade (Groq → Gemini → OpenRouter)",
                    ru: "Облачный каскад (Groq → Gemini → OpenRouter)",
                    th: "ลำดับ AI บนคลาวด์ (Groq → Gemini → OpenRouter)"
                ),
                subtitle: configuredCount > 0
                    ? state.tr(
                        en: "Configured cloud providers: \(configuredCount)",
                        ru: "Подключено провайдеров с ключами: \(configuredCount)",
                        th: "เชื่อมต่อผู้ให้บริการคลาวด์แล้ว: \(configuredCount)"
                    )
                    : state.tr(
                        en: "Add free BYOK keys anytime in Settings → Translate & AI for tones & streaming.",
                        ru: "Ключи можно добавить в Настройках → Перевод и ИИ для стилей и стриминга.",
                        th: "เพิ่มคีย์ BYOK ฟรีได้ทุกเมื่อใน การตั้งค่า → แปลและ AI"
                    ),
                badge: configuredCount > 0
                    ? "\(configuredCount) API ✓"
                    : state.tr(en: "Optional", ru: "Опционально", th: "ไม่บังคับ"),
                tint: configuredCount > 0 ? .cyan : .orange
            )

            SettingsCardDivider()

            engineStatusRow(
                icon: "globe",
                fallbackIcon: "globe",
                title: "Apple Offline Translation",
                subtitle: state.tr(
                    en: "Built-in macOS translation engine — always available offline with zero setup.",
                    ru: "Встроенный системный перевод macOS — мгновенный офлайн-резерв без интернета.",
                    th: "เอนจินแปลภาษาในตัวของ macOS — พร้อมใช้งานออฟไลน์ทันทีโดยไม่ต้องตั้งค่า"
                ),
                badge: state.tr(en: "Active ✓", ru: "Активен ✓", th: "ทำงานอยู่ ✓"),
                tint: .green
            )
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
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var onboardingStep3Permissions: some View {
        let trKey = state.settings.translateHotkey.displayString
        let barKey = state.settings.inlineBarHotkey.displayString
        let convKey = state.settings.convertWordHotkey.displayString

        return SettingsCard(
            title: state.t("onboarding.step2.title"),
            subtitle: state.t("onboarding.step2.subtitle"),
            symbolName: state.permissions.accessibilityGranted ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
            accent: state.permissions.accessibilityGranted ? .green : .orange
        ) {
            SettingsCardDivider()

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
                .buttonStyle(MacRayPrimaryButtonStyle(size: .compact))
            }

            SettingsCardDivider()

            HStack(spacing: 10) {
                Text(
                    state.tr(
                        en: "Core shortcuts: \(trKey) translator · \(barKey) inline bar · \(convKey) layout fix",
                        ru: "Основные шорткаты: \(trKey) переводчик · \(barKey) инлайн-панель · \(convKey) раскладка",
                        th: "คีย์ลัดหลัก: \(trKey) แปลภาษา · \(barKey) แถบอินไลน์ · \(convKey) แก้แป้นพิมพ์"
                    )
                )
                .font(.system(size: 12))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                Spacer()

                Button {
                    state.refreshPermissions()
                } label: {
                    Label(
                        state.tr(en: "Refresh Status", ru: "Проверить снова", th: "ตรวจสอบอีกครั้ง"),
                        systemImage: "arrow.clockwise"
                    )
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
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
