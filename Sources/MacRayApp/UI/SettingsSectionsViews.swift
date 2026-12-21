import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI

public struct SettingsSectionRouter: View {
    @Bindable var state: MacRayAppState
    let section: SettingsSection

    public init(state: MacRayAppState, section: SettingsSection) {
        self.state = state
        self.section = section
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch section {
                case .translator:
                    TranslatorAndAISection(state: state)
                case .switcher:
                    SwitcherSettingsSection(state: state)
                case .shortcuts:
                    ShortcutsSettingsSection(state: state)
                case .general:
                    GeneralSettingsSection(state: state)
                case .syncAndLogs:
                    SyncAndLogsSettingsSection(state: state)
                case .support:
                    AboutCreatorMacView(state: state)
                }
            }
            .padding(18)
        }
        .onChange(of: state.settings) { _, _ in
            state.persistSettings()
        }
    }
}

// MARK: - 1. Translate & AI (`Перевод и ИИ`)

struct TranslatorAndAISection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var expandedProvider: MacRayAIProvider? = nil
    @State private var isBackupProvidersExpanded: Bool = false

    private let sourceLanguages = ["auto", "ru", "en", "th", "de", "fr", "es", "uk", "tr", "ja", "zh-Hans", "ko", "pt", "it", "pl", "ar"]
    private let targetLanguages = ["th", "ru", "en", "de", "fr", "es", "uk", "tr", "ja", "zh-Hans", "ko", "pt", "it", "pl", "ar"]

    private var routingSelectionBinding: Binding<String> {
        Binding(
            get: {
                if state.settings.translationRoutingMode == .appleOfflineOnly {
                    return "apple_offline"
                }
                if let single = state.settings.preferredSingleAIProvider {
                    return "provider:\(single.rawValue)"
                }
                switch state.settings.translationRoutingMode {
                case .auto: return "auto"
                case .geminiAPI: return "provider:gemini"
                case .openAICompatible:
                    let mapped: MacRayAIProvider = {
                        switch state.settings.openAIPreset {
                        case .groq: return .groq
                        case .openRouter: return .openRouter
                        case .ollama: return .ollama
                        case .custom: return .custom
                        }
                    }()
                    return "provider:\(mapped.rawValue)"
                case .appleOfflineOnly:
                    return "apple_offline"
                }
            },
            set: { newValue in
                HapticFeedback.light()
                if newValue == "auto" {
                    state.selectRoutingOption(mode: .auto, singleProvider: nil)
                } else if newValue == "apple_offline" {
                    state.selectRoutingOption(mode: .appleOfflineOnly, singleProvider: nil)
                } else if newValue.hasPrefix("provider:"),
                          let pid = MacRayAIProvider(rawValue: String(newValue.dropFirst("provider:".count))) {
                    let mode: TranslationRoutingMode = (pid == .gemini) ? .geminiAPI : .openAICompatible
                    state.selectRoutingOption(mode: mode, singleProvider: pid)
                }
            }
        )
    }

    var body: some View {
        cascadeAndRoutingCard
        freeCoreProvidersCard
        backupProvidersCard
        translatorPreferencesCard
            .task {
                await state.refreshProviderRuntimeSnapshot()
                await state.refreshAppleIntelligenceStatus()
                if state.allConfiguredProviders.contains(where: { MacRayAIProvider.backupProviders.contains($0) }) {
                    isBackupProvidersExpanded = true
                }
            }
    }

    private var cascadeAndRoutingCard: some View {
        let configuredCount = state.allConfiguredProviders.count
        let cascadeItems = state.configuredCascadeProviders

        return SettingsCard(
            title: state.tr(
                en: "AI Provider Cascade & Routing",
                ru: "Каскад ИИ-провайдеров и маршрутизация",
                th: "ลำดับผู้ให้บริการ AI และการเลือกเส้นทาง"
            ),
            subtitle: state.tr(
                en: "Groq → Gemini → OpenRouter + backups automatically fail over on rate limits, timeouts, or errors.",
                ru: "Groq → Gemini → OpenRouter + резерв автоматически подменяют друг друга при лимитах или сбоях.",
                th: "Groq → Gemini → OpenRouter และตัวสำรองจะสลับทำงานอัตโนมัติเมื่อติดขีดจำกัดหรือเกิดข้อผิดพลาด"
            ),
            symbolName: "point.3.connected.trianglepath.dotted",
            accent: .blue
        ) {
            HStack {
                Text(
                    state.tr(
                        en: "Connected providers: \(configuredCount)",
                        ru: "Подключено провайдеров: \(configuredCount)",
                        th: "ผู้ให้บริการที่เชื่อมต่อแล้ว: \(configuredCount)"
                    )
                )
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(configuredCount > 0 ? Color.green : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill((configuredCount > 0 ? Color.green : Color.secondary).opacity(0.14)))

                Spacer()
            }

            SettingsCardDivider()

            DescribedPicker(
                title: state.t("setting.routingMode.title"),
                description: state.tr(
                    en: "In Auto Cascade, connected AI providers run by priority before falling back to Apple Offline.",
                    ru: "В режиме «Авто-каскад» используются подключённые ИИ по приоритету, затем Apple Offline.",
                    th: "ในโหมดลำดับอัตโนมัติ ระบบจะใช้ AI ที่เชื่อมต่อตามลำดับก่อนสลับไป Apple Offline"
                ),
                selection: routingSelectionBinding
            ) {
                Text(
                    state.tr(
                        en: "Auto Cascade (AI → Apple Offline)",
                        ru: "Авто-каскад (ИИ → Apple Offline)",
                        th: "ลำดับอัตโนมัติ (AI → Apple Offline)"
                    )
                )
                .tag("auto")
                ForEach(state.allConfiguredProviders) { provider in
                    Text(provider.displayName).tag("provider:\(provider.rawValue)")
                }
                Text(state.t("routing.appleOffline"))
                    .tag("apple_offline")
            }

            SettingsCardDivider()

            DescribedToggle(
                title: state.tr(
                    en: "Auto-fallback on limit or error",
                    ru: "Автопереход на резерв при лимите или сбое",
                    th: "สลับไปตัวสำรองอัตโนมัติเมื่อติดขีดจำกัดหรือผิดพลาด"
                ),
                description: state.tr(
                    en: "On HTTP 429, 413, timeout, or 5xx, puts the provider on cooldown and routes to the next AI or Apple Offline.",
                    ru: "При HTTP 429, 413, таймауте или 5xx провайдер уходит на паузу, а запрос идёт в следующий ИИ или Apple Offline.",
                    th: "เมื่อเกิด HTTP 429, 413, หมดเวลา หรือ 5xx ระบบจะพักผู้ให้บริการนั้นชั่วคราวและส่งต่อให้ตัวถัดไป"
                ),
                isOn: $state.settings.autoFallbackOnLimit
            )

            SettingsCardDivider()

            VStack(alignment: .leading, spacing: 8) {
                Text(state.tr(en: "Active cascade chain:", ru: "Активная цепочка каскада:", th: "ลำดับการทำงานปัจจุบัน:"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        let showAIBefore = state.isAppleIntelligenceEnabledInCascade && state.settings.appleIntelligenceCascadePosition == .beforeCloud
                        let showAIAfter = state.isAppleIntelligenceEnabledInCascade && state.settings.appleIntelligenceCascadePosition == .afterCloud

                        if showAIBefore {
                            appleIntelligenceChainPill
                            if !cascadeItems.isEmpty {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        ForEach(Array(cascadeItems.enumerated()), id: \.element.id) { idx, provider in
                            if idx > 0 {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 5) {
                                providerStatusDot(for: provider, size: 7)
                                Text(provider.shortPillName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                            )
                        }

                        if !cascadeItems.isEmpty && showAIAfter {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                        }

                        if showAIAfter {
                            appleIntelligenceChainPill
                        }

                        if !cascadeItems.isEmpty || state.isAppleIntelligenceEnabledInCascade {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color.secondary.opacity(0.75))
                                .frame(width: 7, height: 7)
                            Text("Apple Offline")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
                        )
                    }
                }

                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.isAppleIntelligenceEnabledInCascade ? .purple : .secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(
                            state.tr(
                                en: "Apple Intelligence (On-Device AI)",
                                ru: "Apple Intelligence (локальный ИИ)",
                                th: "Apple Intelligence (AI ในเครื่อง)"
                            )
                        )
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(
                            state.isAppleIntelligenceAvailable
                                ? state.tr(
                                    en: "Free on-device AI without API keys before or after cloud providers.",
                                    ru: "Бесплатный локальный ИИ без ключей до или после облачных провайдеров.",
                                    th: "AI ในเครื่องฟรีโดยไม่ต้องใช้ API Key ก่อนหรือหลังคลาวด์"
                                )
                                : state.appleIntelligenceStatus.localizedLabel(languageCode: state.localizer.languageCode)
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if state.isAppleIntelligenceAvailable {
                        Picker("", selection: $state.settings.appleIntelligenceCascadePosition) {
                            ForEach(AppleIntelligenceCascadePosition.allCases) { pos in
                                Text(pos.localizedTitle(languageCode: state.localizer.languageCode)).tag(pos)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize(horizontal: true, vertical: false)
                    } else {
                        Circle()
                            .fill(Color.secondary.opacity(0.5))
                            .frame(width: 7, height: 7)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.035))
                )
            }

            if state.allConfiguredProviders.count >= 2 {
                SettingsCardDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text(state.tr(en: "Cascade priority order:", ru: "Приоритет провайдеров в каскаде:", th: "ลำดับความสำคัญในแคสเคด:"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                    ForEach(state.allConfiguredProviders) { provider in
                        let orderIdx = state.settings.aiCascadeOrder.firstIndex(of: provider) ?? 0
                        HStack(spacing: 10) {
                            providerStatusDot(for: provider, size: 8)
                            Text(provider.displayName)
                                .font(.system(size: 13.5, weight: .medium))
                            Spacer()
                            Button {
                                HapticFeedback.light()
                                state.moveCascadeProvider(provider, direction: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                            }
                            .buttonStyle(MacRayIconButtonStyle(diameter: 28))
                            .disabled(orderIdx == 0)

                            Button {
                                HapticFeedback.light()
                                state.moveCascadeProvider(provider, direction: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                            }
                            .buttonStyle(MacRayIconButtonStyle(diameter: 28))
                            .disabled(orderIdx >= state.settings.aiCascadeOrder.count - 1)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private var appleIntelligenceChainPill: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.purple)
            Text("Apple Intelligence")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(Color.purple.opacity(colorScheme == .dark ? 0.20 : 0.12))
        )
    }

    private var freeCoreProvidersCard: some View {
        SettingsCard(
            title: state.tr(
                en: "Core Free-Tier AI (Groq · Gemini · OpenRouter)",
                ru: "Базовые бесплатные ИИ (Groq · Gemini · OpenRouter)",
                th: "AI พื้นฐานใช้งานฟรี (Groq · Gemini · OpenRouter)"
            ),
            subtitle: state.tr(
                en: "Connect your own free-tier API keys (stored locally in macOS Keychain).",
                ru: "Подключите собственные бесплатные API-ключи (хранятся локально в связке ключей macOS).",
                th: "เชื่อมต่อ API Key ฟรีของคุณเอง (จัดเก็บใน macOS Keychain ในเครื่อง)"
            ),
            symbolName: "sparkles",
            accent: .teal
        ) {
            VStack(spacing: 10) {
                ForEach(Array(MacRayAIProvider.freeProviders.enumerated()), id: \.element.id) { idx, provider in
                    if idx > 0 { SettingsCardDivider() }
                    AIProviderSettingsRow(
                        state: state,
                        provider: provider,
                        isExpanded: expandedProvider == provider,
                        onToggleExpand: {
                            HapticFeedback.light()
                            withAnimation(MacRayMotion.layoutSpring) {
                                expandedProvider = (expandedProvider == provider) ? nil : provider
                            }
                        }
                    )
                }
            }
        }
    }

    private var backupProvidersCard: some View {
        SettingsCard(
            title: state.tr(
                en: "Backup & Local Providers",
                ru: "Резервные и локальные провайдеры",
                th: "ผู้ให้บริการสำรองและ AI ในเครื่อง"
            ),
            symbolName: "cpu.fill",
            accent: .indigo
        ) {
            DisclosureGroup(
                isExpanded: $isBackupProvidersExpanded,
                content: {
                    VStack(spacing: 10) {
                        ForEach(Array(MacRayAIProvider.backupProviders.enumerated()), id: \.element.id) { idx, provider in
                            if idx > 0 { SettingsCardDivider() }
                            AIProviderSettingsRow(
                                state: state,
                                provider: provider,
                                isExpanded: expandedProvider == provider,
                                onToggleExpand: {
                                    HapticFeedback.light()
                                    withAnimation(.snappy(duration: 0.20)) {
                                        expandedProvider = (expandedProvider == provider) ? nil : provider
                                    }
                                }
                            )
                        }
                    }
                    .padding(.top, 8)
                },
                label: {
                    Text("Mistral AI, ChatGPT (OpenAI), DeepSeek & Local Ollama")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }
            )
            .onChange(of: isBackupProvidersExpanded) { _, _ in HapticFeedback.light() }
        }
    }

    private var translatorPreferencesCard: some View {
        let langCode = state.localizer.languageCode
        let toneOptions = MacRayTranslationStyle.allCases.map {
            MacRaySegmentedOption(value: $0, title: $0.localizedTitle(languageCode: langCode))
        }

        return SettingsCard(
            title: state.tr(
                en: "Languages, Tone & Offline Packs",
                ru: "Языки, тон и офлайн-пакеты",
                th: "ภาษา โทนคำแปล และแพ็กเกจออฟไลน์"
            ),
            symbolName: "translate",
            accent: .teal
        ) {
            DescribedPicker(
                title: state.t("setting.transSource.title"),
                description: state.t("setting.transSource.desc"),
                selection: Binding(
                    get: { state.settings.translationSourceLanguage },
                    set: { state.selectTranslatorSourceLanguage($0) }
                )
            ) {
                ForEach(sourceLanguages, id: \.self) { code in
                    Text(TranslatorLanguageOption.label(for: code)).tag(code)
                }
            }

            SettingsCardDivider()

            DescribedPicker(
                title: state.t("setting.transTarget.title"),
                description: state.t("setting.transTarget.desc"),
                selection: Binding(
                    get: { state.settings.translationTargetLanguage },
                    set: { state.selectTranslatorTargetLanguage($0) }
                )
            ) {
                ForEach(targetLanguages, id: \.self) { code in
                    Text(TranslatorLanguageOption.label(for: code)).tag(code)
                }
            }

            SettingsCardDivider()

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 12) {
                    Text(state.tr(en: "Default translation tone", ru: "Тон перевода по умолчанию", th: "โทนคำแปลเริ่มต้น"))
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    Spacer()
                    MacRaySegmentedControl(
                        options: toneOptions,
                        selection: Binding(
                            get: { state.settings.selectedTranslationStyle },
                            set: { state.selectTranslationStyle($0) }
                        )
                    )
                }
                Text(
                    state.tr(
                        en: "Three calibrated tones synced across macOS and MacRay Mobile.",
                        ru: "Три выверенных тона перевода, единых для macOS и MacRay Mobile.",
                        th: "โทนคำแปล 3 รูปแบบที่ซิงค์ตรงกันทั้งบน macOS และ MacRay Mobile"
                    )
                )
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            }

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.translatorAutoGrab.title"),
                description: state.t("setting.translatorAutoGrab.desc"),
                isOn: $state.settings.translatorAutoGrabSelection
            )

            SettingsCardDivider()

            HStack(alignment: .center, spacing: 10) {
                DescribedToggle(
                    title: state.tr(en: "Remember tone per app", ru: "Запоминать тон по приложениям", th: "จดจำโทนคำแปลแยกตามแอป"),
                    description: state.tr(
                        en: "Automatically restores the last selected tone for WhatsApp, Telegram, Mail, and other apps (saved: \(state.settings.perAppTonePreferences.count)).",
                        ru: "Автоматически подставляет последний выбранный тон для WhatsApp, Telegram, Mail и других программ (запомнено: \(state.settings.perAppTonePreferences.count)).",
                        th: "เรียกคืนโทนล่าสุดสำหรับ WhatsApp, Telegram, Mail และแอปอื่นโดยอัตโนมัติ (บันทึกไว้: \(state.settings.perAppTonePreferences.count))"
                    ),
                    isOn: $state.settings.rememberTonePerApp
                )
                if !state.settings.perAppTonePreferences.isEmpty {
                    Button(state.tr(en: "Reset", ru: "Сбросить", th: "รีเซ็ต")) {
                        state.clearPerAppTonePreferences()
                    }
                    .buttonStyle(MacRayDestructiveButtonStyle(size: .compact))
                }
            }

            SettingsCardDivider()

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Text(
                    state.translationPackStatus == .installed
                        ? state.tr(
                            en: "Apple Offline Language Pack Installed ✓",
                            ru: "Офлайн-пакет Apple установлен ✓",
                            th: "ติดตั้งแพ็กเกจภาษาออฟไลน์ของ Apple แล้ว ✓"
                        )
                        : state.tr(
                            en: "Free offline language packs are available in macOS System Settings",
                            ru: "Бесплатные офлайн-пакеты доступны в Системных настройках macOS",
                            th: "ดาวน์โหลดแพ็กเกจภาษาออฟไลน์ฟรีได้ในการตั้งค่าระบบ macOS"
                        )
                )
                .font(.system(size: 13.5))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: MacRayLayoutMetrics.buttonSpacing)

                Button(state.t("onboarding.perm.openSettings")) {
                    HapticFeedback.light()
                    PermissionsService.openTranslationLanguageSettings()
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
            }
        }
    }

    @ViewBuilder
    private func providerStatusDot(for provider: MacRayAIProvider, size: CGFloat) -> some View {
        let configured = state.isProviderConfigured(provider)
        let cooldown = state.remainingCooldownSeconds(for: provider)
        let verify = state.verificationState(for: provider)
        let color: Color = {
            if !configured { return Color.secondary.opacity(0.45) }
            if cooldown > 0 { return .orange }
            if verify == .failed { return .red }
            if verify == .verified { return .green }
            return .cyan
        }()
        Circle()
            .fill(color)
            .frame(width: size, height: size)
    }
}

private struct AIProviderSettingsRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    let provider: MacRayAIProvider
    let isExpanded: Bool
    let onToggleExpand: () -> Void

    @State private var keyInput: String = ""
    @State private var customModelDraft: String = ""
    @State private var customBaseURLDraft: String = ""

    private var isConfigured: Bool { state.isProviderConfigured(provider) }
    private var cooldownSeconds: Int { state.remainingCooldownSeconds(for: provider) }
    private var verifyState: APIKeyVerificationState { state.verificationState(for: provider) }

    private var statusColor: Color {
        if !isConfigured { return .secondary }
        if cooldownSeconds > 0 { return .orange }
        if verifyState == .failed { return .red }
        if verifyState == .verified { return .green }
        return .cyan
    }

    private var statusLabel: String {
        if !isConfigured {
            return provider == .ollama
                ? state.tr(en: "Disabled", ru: "Выключен", th: "ปิดใช้งาน")
                : state.tr(en: "Not configured", ru: "Не настроен", th: "ยังไม่ได้ตั้งค่า")
        }
        if cooldownSeconds > 0 {
            return state.tr(en: "Cooldown \(cooldownSeconds)s", ru: "Пауза \(cooldownSeconds) с", th: "พัก \(cooldownSeconds) วินาที")
        }
        if verifyState == .failed {
            return state.tr(en: "Key / model error", ru: "Ошибка ключа или модели", th: "คีย์หรือโมเดลมีข้อผิดพลาด")
        }
        if verifyState == .verified {
            return state.tr(en: "Connected ✓", ru: "Подключён ✓", th: "เชื่อมต่อแล้ว ✓")
        }
        return state.tr(en: "Saved (untested)", ru: "Ключ сохранён (не проверен)", th: "บันทึกคีย์แล้ว (ยังไม่ทดสอบ)")
    }

    private var tierBadgeColor: Color {
        switch provider.tier {
        case .free: return .green
        case .freemium: return .teal
        case .apiPlan, .paid: return .orange
        case .local, .custom: return .indigo
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onToggleExpand) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 9, height: 9)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(provider.displayName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))

                            Text(provider.tier.localizedTitle(languageCode: state.localizer.languageCode))
                                .font(.system(size: 10.5, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(tierBadgeColor.opacity(0.16)))
                                .foregroundStyle(tierBadgeColor)
                        }

                        Text(isConfigured ? "\(statusLabel) · \(state.settings.modelName(for: provider))" : statusLabel)
                            .font(.system(size: 12))
                            .foregroundStyle(statusColor)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    if provider.requiresAPIKey {
                        HStack(spacing: 8) {
                            SecureField(provider.keyPlaceholder, text: $keyInput)
                                .font(.system(size: 13.5, design: .monospaced))
                                .textFieldStyle(.roundedBorder)

                            Button {
                                if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
                                   !clip.isEmpty {
                                    keyInput = clip
                                    HapticFeedback.light()
                                }
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                            }
                            .buttonStyle(MacRayIconButtonStyle(diameter: MacRayLayoutMetrics.settingsButtonHeight))
                            .help(
                                state.tr(
                                    en: "Paste key from clipboard",
                                    ru: "Вставить ключ из буфера",
                                    th: "วางคีย์จากคลิปบอร์ด"
                                )
                            )

                            Button(state.t("setting.geminiKey.save")) {
                                state.saveAPIKey(keyInput, for: provider)
                                keyInput = ""
                            }
                            .buttonStyle(MacRayPrimaryButtonStyle(size: .compact))
                            .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button {
                                state.testAPIKey(for: provider, pendingInput: keyInput)
                            } label: {
                                HStack(spacing: 5) {
                                    if state.providerKeyTestStatuses[provider] == .testing {
                                        ProgressView().controlSize(.small)
                                    }
                                    Text(state.t("setting.testKey"))
                                }
                            }
                            .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
                            .disabled(
                                state.providerKeyTestStatuses[provider] == .testing
                                    || (!isConfigured && keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            )

                            if isConfigured {
                                Button(role: .destructive) {
                                    state.deleteAPIKey(for: provider)
                                    keyInput = ""
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(MacRayIconButtonStyle(diameter: MacRayLayoutMetrics.settingsButtonHeight, isDestructive: true))
                                .help(state.t("common.remove"))
                            }
                        }
                    } else {
                        HStack(spacing: 8) {
                            TextField("http://localhost:11434/v1", text: $customBaseURLDraft)
                                .font(.system(size: 13, design: .monospaced))
                                .textFieldStyle(.roundedBorder)
                                .onSubmit {
                                    state.setProviderBaseURL(customBaseURLDraft, for: provider)
                                }

                            Button {
                                state.setProviderBaseURL(customBaseURLDraft, for: provider)
                                state.testAPIKey(for: provider)
                            } label: {
                                HStack(spacing: 5) {
                                    if state.providerKeyTestStatuses[provider] == .testing {
                                        ProgressView().controlSize(.small)
                                    }
                                    Text(state.t("setting.testKey"))
                                }
                            }
                            .buttonStyle(MacRayPrimaryButtonStyle(size: .compact))
                            .disabled(state.providerKeyTestStatuses[provider] == .testing)
                        }
                    }

                    if let testStatus = state.providerKeyTestStatuses[provider] {
                        switch testStatus {
                        case .testing:
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(state.tr(en: "Testing provider…", ru: "Проверяю провайдер…", th: "กำลังทดสอบผู้ให้บริการ…"))
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                            }
                        case .success(let message):
                            Text(message)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.green)
                                .fixedSize(horizontal: false, vertical: true)
                        case .failure(let message):
                            Text(message)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(state.tr(en: "Model:", ru: "Модель:", th: "โมเดล:"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                let activeModel = state.settings.modelName(for: provider)
                                ForEach(provider.presetModels, id: \.self) { preset in
                                    let selected = (activeModel == preset)
                                    Button {
                                        HapticFeedback.light()
                                        state.setProviderModel(preset, for: provider)
                                        customModelDraft = preset
                                    } label: {
                                        Text(preset)
                                    }
                                    .buttonStyle(MacRayChipButtonStyle(isSelected: selected, height: 24, monospaced: true))
                                }
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        Toggle(
                            state.tr(
                                en: "Use in auto cascade",
                                ru: "Использовать в авто-каскаде",
                                th: "ใช้ในลำดับอัตโนมัติ"
                            ),
                            isOn: Binding(
                                get: { state.settings.isEnabledInCascade(provider) },
                                set: { state.setProviderEnabledInCascade($0, for: provider) }
                            )
                        )
                        .toggleStyle(.switch)
                        .font(.system(size: 12.5, weight: .medium))

                        Spacer()

                        if let consoleURL = provider.consoleURL {
                            Button {
                                NSWorkspace.shared.open(consoleURL)
                            } label: {
                                Label(
                                    provider == .ollama
                                        ? "ollama.com ↗"
                                        : state.tr(en: "Get API Key ↗", ru: "Получить ключ ↗", th: "รับ API Key ↗"),
                                    systemImage: "arrow.up.right.square"
                                )
                            }
                            .buttonStyle(MacRaySecondaryButtonStyle(size: .inline))
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.leading, 18)
                .onAppear {
                    customModelDraft = state.settings.modelName(for: provider)
                    customBaseURLDraft = state.settings.baseURL(for: provider)
                }
            }
        }
    }
}

// MARK: - 2. Layout & Micro-Fixes (`Раскладка`)

struct SwitcherSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var isAppRulesExpanded: Bool = false
    @State private var isDictionaryExpanded: Bool = false

    private let layoutLanguages = ["en", "ru", "de", "fr", "es", "uk", "kk", "tr", "pl", "pt", "it"]

    var body: some View {
        SettingsCard(
            title: state.tr(
                en: "Keyboard Layout Auto-Switch",
                ru: "Автопереключение раскладки",
                th: "การสลับผังแป้นพิมพ์อัตโนมัติ"
            ),
            subtitle: state.tr(
                en: "Fixes mistyped keyboard layouts locally without sending keystrokes anywhere.",
                ru: "Исправляет ошибочно набранную раскладку локально на вашем Mac без отправки нажатий в сеть.",
                th: "แก้ไขข้อความที่พิมพ์ผิดผังแป้นพิมพ์ในเครื่องโดยไม่ส่งข้อมูลการกดแป้นออกภายนอก"
            ),
            symbolName: "keyboard",
            accent: .indigo
        ) {
            DescribedToggle(
                title: state.t("setting.master.title"),
                description: state.t("setting.master.desc"),
                isOn: $state.settings.isMasterEnabled
            )

            SettingsCardDivider()

            DescribedPicker(
                title: state.t("setting.switcherMode.title"),
                description: state.t("setting.switcherMode.desc"),
                selection: $state.settings.switcherMode
            ) {
                Text(state.t("mode.liveAutoSwitch")).tag(SwitcherMode.liveAutoSwitch)
                Text(state.t("mode.safeOnDemand")).tag(SwitcherMode.safeOnDemand)
            }

            SettingsCardDivider()

            DescribedPicker(
                title: state.t("setting.primaryLang.title"),
                description: state.t("setting.primaryLang.desc"),
                selection: $state.settings.primaryLanguageCode
            ) {
                ForEach(layoutLanguages, id: \.self) { code in
                    Text(code.uppercased()).tag(code)
                }
            }

            SettingsCardDivider()

            DescribedPicker(
                title: state.t("setting.secondaryLang.title"),
                description: state.t("setting.secondaryLang.desc"),
                selection: $state.settings.secondaryLanguageCode
            ) {
                ForEach(layoutLanguages, id: \.self) { code in
                    Text(code.uppercased()).tag(code)
                }
            }

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.protectCode.title"),
                description: state.t("setting.protectCode.desc"),
                isOn: $state.settings.protectCodeIdentifiers
            )

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.perAppMemory.title"),
                description: state.t("setting.perAppMemory.desc"),
                isOn: $state.settings.perAppLayoutMemoryEnabled
            )
        }

        SettingsCard(
            title: state.tr(
                en: "Spellcheck & Text Micro-Fixes",
                ru: "Орфография и микро-правки текста",
                th: "ตรวจตัวสะกดและการแก้ไขข้อความย่อย"
            ),
            symbolName: "wand.and.stars",
            accent: .purple
        ) {
            DescribedToggle(
                title: state.t("setting.translatorSpellCheck.title"),
                description: state.t("setting.translatorSpellCheck.desc"),
                isOn: $state.settings.translatorSpellCheckEnabled
            )

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.translatorAutoCorrect.title"),
                description: state.t("setting.translatorAutoCorrect.desc"),
                isOn: $state.settings.translatorAutoCorrectEnabled
            )
            .disabled(!state.settings.translatorSpellCheckEnabled)
            .opacity(state.settings.translatorSpellCheckEnabled ? 1.0 : 0.55)

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.stickyShift.title"),
                description: state.t("setting.stickyShift.desc"),
                isOn: $state.settings.stickyShiftCorrectionEnabled
            )

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.caseCycler.title"),
                description: state.t("setting.caseCycler.desc"),
                isOn: $state.settings.caseCyclerEnabled
            )

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.listContinuation.title"),
                description: state.t("setting.listContinuation.desc"),
                isOn: $state.settings.listAutoContinuationEnabled
            )
        }

        SettingsCard(
            title: "\(state.t("nav.apps")) (\(state.settings.appRules.count))",
            symbolName: "app.badge.checkmark",
            accent: .orange
        ) {
            DisclosureGroup(
                isExpanded: $isAppRulesExpanded,
                content: {
                    PerAppRulesInlineContent(state: state)
                        .padding(.top, 8)
                },
                label: {
                    Text(
                        state.tr(
                            en: "Configure per-application auto-switch exceptions",
                            ru: "Настроить исключения автопереключения по приложениям",
                            th: "ตั้งค่าข้อยกเว้นการสลับภาษาแยกตามแอปพลิเคชัน"
                        )
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }
            )
            .onChange(of: isAppRulesExpanded) { _, _ in HapticFeedback.light() }
        }

        SettingsCard(
            title: "\(state.t("nav.dictionary")) (\(state.customDictionaryWords.count))",
            symbolName: "book.closed.fill",
            accent: .green
        ) {
            DisclosureGroup(
                isExpanded: $isDictionaryExpanded,
                content: {
                    DictionaryInlineContent(state: state)
                        .padding(.top, 8)
                },
                label: {
                    Text(
                        state.tr(
                            en: "Protected words and terms that auto-switching never alters",
                            ru: "Слова и термины-исключения, которые автопереключение никогда не изменяет",
                            th: "คำศัพท์และคำเฉพาะที่ระบบสลับแป้นพิมพ์จะไม่แก้ไข"
                        )
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }
            )
            .onChange(of: isDictionaryExpanded) { _, _ in HapticFeedback.light() }
        }
    }
}

// MARK: - 3. Dedicated Clean Shortcuts Tab (`Шорткаты` — 5 Core Non-Overlapping Global Shortcuts)

struct ShortcutsSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState

    private static let translatePresets: [HotkeyBinding] = [
        .defaultTranslate,
        HotkeyBinding(keyCode: 17, modifiers: [.control, .option], keyLabel: "T"),
        HotkeyBinding(keyCode: 16, modifiers: [.control, .option], keyLabel: "Y"),
    ]

    private static let inlineBarPresets: [HotkeyBinding] = [
        .defaultInlineBar,
        HotkeyBinding(keyCode: 17, modifiers: [.control, .option, .shift], keyLabel: "T"),
        HotkeyBinding(keyCode: 14, modifiers: [.option, .shift], keyLabel: "E"),
    ]

    private static let convertPresets: [HotkeyBinding] = [
        .defaultConvertWord,
        HotkeyBinding(keyCode: 61, modifiers: [.rightOptionOnly], keyLabel: ""),
        HotkeyBinding(keyCode: 12, modifiers: [.control, .option], keyLabel: "Q"),
        HotkeyBinding(keyCode: 15, modifiers: [.control, .option], keyLabel: "R"),
    ]

    private static let caseCyclePresets: [HotkeyBinding] = [
        .defaultCaseCycle,
        HotkeyBinding(keyCode: 32, modifiers: [.control, .option], keyLabel: "U"),
    ]

    private static let quickAddPresets: [HotkeyBinding] = [
        .defaultQuickAddDictionary,
        HotkeyBinding(keyCode: 3, modifiers: [.control, .option], keyLabel: "F"),
    ]

    var body: some View {
        shortcutConflictBannerIfNeeded

        SettingsCard(
            title: state.tr(
                en: "Translator & Inline Selection",
                ru: "Переводчик и работа с выделением",
                th: "หน้าต่างแปลภาษาและข้อความที่เลือก"
            ),
            subtitle: state.tr(
                en: "Streamlined shortcuts using unified macOS modifier symbols (⌘ ⇧ ⌥ ⌃).",
                ru: "Единые глобальные комбинации без дублирования команд (⌘ ⇧ ⌥ ⌃).",
                th: "คีย์ลัดระดับระบบที่กระชับ ไม่ซ้ำซ้อน (⌘ ⇧ ⌥ ⌃)"
            ),
            symbolName: "sparkles.rectangle.stack",
            accent: .blue
        ) {
            DescribedShortcutRow(
                title: state.t("setting.hotkey.translate.title"),
                description: state.tr(
                    en: "Opens the main two-column translator window (grabs selected text when enabled). Pressing again cancels an active AI request.",
                    ru: "Открывает главное окно переводчика (с подхватом выделения). Повторное нажатие отменяет активный запрос.",
                    th: "เปิดหน้าต่างแปลภาษาหลัก (ดึงข้อความที่เลือกอัตโนมัติ) กดซ้ำเพื่อยกเลิกคำขอที่กำลังทำงาน"
                ),
                binding: $state.settings.translateHotkey,
                presets: Self.translatePresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: combinedConflictMessage(for: "translate", binding: state.settings.translateHotkey)
            )

            SettingsCardDivider()

            DescribedShortcutRow(
                title: state.tr(
                    en: "Inline Bar: Translate & Replace Selection",
                    ru: "Инлайн-панель: перевести и заменить выделение",
                    th: "แถบอินไลน์: แปลและแทนที่ข้อความที่เลือก"
                ),
                description: state.tr(
                    en: "Opens the floating Liquid Glass bar at your selection with tones, refinements, reading mode, and instant Replace (⌘↩).",
                    ru: "Открывает компактную панель у выделения без потери фокуса: тоны, доработки, режим чтения и мгновенная замена (⌘↩).",
                    th: "เปิดแถบลอยข้างข้อความที่เลือกโดยไม่แย่งโฟกัส พร้อมโทน ปรับแต่ง โหมดอ่าน และแทนที่ทันที (⌘↩)"
                ),
                binding: $state.settings.inlineBarHotkey,
                presets: Self.inlineBarPresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: combinedConflictMessage(for: "inlineBar", binding: state.settings.inlineBarHotkey)
            )
        }

        SettingsCard(
            title: state.tr(
                en: "Keyboard Layout & Text Tools",
                ru: "Раскладка, регистр и словарь",
                th: "ผังแป้นพิมพ์ ตัวพิมพ์ และพจนานุกรม"
            ),
            symbolName: "command.square",
            accent: .indigo
        ) {
            DescribedShortcutRow(
                title: state.t("setting.hotkey.convert.title"),
                description: state.t("setting.hotkey.convert.desc"),
                binding: $state.settings.convertWordHotkey,
                presets: Self.convertPresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: combinedConflictMessage(for: "convertWord", binding: state.settings.convertWordHotkey)
            )

            SettingsCardDivider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.caseCycle.title"),
                description: state.t("setting.hotkey.caseCycle.desc"),
                binding: $state.settings.caseCycleHotkey,
                presets: Self.caseCyclePresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: combinedConflictMessage(for: "caseCycle", binding: state.settings.caseCycleHotkey)
            )
            .opacity(state.settings.caseCyclerEnabled ? 1.0 : 0.55)

            SettingsCardDivider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.quickAdd.title"),
                description: state.t("setting.hotkey.quickAdd.desc"),
                binding: $state.settings.quickAddDictionaryHotkey,
                presets: Self.quickAddPresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: combinedConflictMessage(for: "quickAddDictionary", binding: state.settings.quickAddDictionaryHotkey)
            )

            SettingsCardDivider()

            HStack(alignment: .center, spacing: 12) {
                Text(
                    state.tr(
                        en: "Active IME composition (Japanese, Chinese, Korean, Thai) and password fields are automatically protected.",
                        ru: "Активный набор IME (японский, китайский, тайский и др.) и поля паролей защищены автоматически.",
                        th: "ระบบป้องกันการรบกวนขณะพิมพ์ IME และช่องรหัสผ่านโดยอัตโนมัติ"
                    )
                )
                .font(.system(size: 12.5))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 12)

                Button {
                    HapticFeedback.medium()
                    state.settings.translateHotkey = .defaultTranslate
                    state.settings.inlineBarHotkey = .defaultInlineBar
                    state.settings.convertWordHotkey = .defaultConvertWord
                    state.settings.caseCycleHotkey = .defaultCaseCycle
                    state.settings.quickAddDictionaryHotkey = .defaultQuickAddDictionary
                    state.persistSettings()
                } label: {
                    Label(
                        state.tr(en: "Reset Shortcuts", ru: "Сбросить шорткаты", th: "รีเซ็ตคีย์ลัด"),
                        systemImage: "arrow.counterclockwise"
                    )
                }
                .buttonStyle(MacRayDestructiveButtonStyle(size: .compact))
            }
        }
    }

    private var shortcutRecordLabel: String {
        state.tr(en: "Record Shortcut…", ru: "Записать клавиши…", th: "บันทึกคีย์ลัด…")
    }

    private var shortcutPressKeysLabel: String {
        state.tr(en: "Press shortcut… (Esc)", ru: "Нажмите клавиши… (Esc)", th: "กดปุ่มลัด… (Esc)")
    }

    @ViewBuilder
    private var shortcutConflictBannerIfNeeded: some View {
        let conflicts = state.settings.duplicateHotkeyConflicts()
        let langCode = state.localizer.languageCode
        let systemWarnings = state.settings.activeHotkeyEntries.compactMap { entry -> String? in
            guard let sysWarn = entry.binding.systemConflictWarning(languageCode: langCode) else { return nil }
            return "\(entry.binding.displayString) (\(shortcutActionTitle(for: entry.id))): \(sysWarn)"
        }

        if !conflicts.isEmpty || !systemWarnings.isEmpty {
            let duplicateSummary = conflicts.map { c in
                let names = c.actionIDs.map { shortcutActionTitle(for: $0) }.joined(separator: ", ")
                return "\(c.bindingDisplay): \(names)"
            }.joined(separator: " • ")

            SettingsCard(
                title: state.tr(
                    en: "Shortcut Conflict Detected",
                    ru: "Обнаружен конфликт комбинаций клавиш",
                    th: "ตรวจพบคีย์ลัดซ้ำหรือชนกับระบบ"
                ),
                symbolName: "exclamationmark.triangle.fill",
                accent: .orange
            ) {
                if !duplicateSummary.isEmpty {
                    Text(
                        state.tr(
                            en: "Multiple actions share the same shortcut (\(duplicateSummary)). Rebind one of the highlighted rows below.",
                            ru: "Несколько действий назначены на одну комбинацию (\(duplicateSummary)). Измените один из выделенных шорткатов.",
                            th: "มีหลายคำสั่งใช้คีย์ลัดเดียวกัน (\(duplicateSummary)) กรุณาเปลี่ยนคีย์ลัดที่ไฮไลต์ด้านล่าง"
                        )
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                }
                ForEach(systemWarnings, id: \.self) { warning in
                    Text(warning)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private func shortcutActionTitle(for id: String) -> String {
        switch id {
        case "translate":
            return state.t("setting.hotkey.translate.title")
        case "inlineBar":
            return state.tr(
                en: "Inline Bar & Replace",
                ru: "Инлайн-панель",
                th: "แถบอินไลน์"
            )
        case "convertWord":
            return state.t("setting.hotkey.convert.title")
        case "caseCycle":
            return state.t("setting.hotkey.caseCycle.title")
        case "quickAddDictionary":
            return state.t("setting.hotkey.quickAdd.title")
        default:
            return id
        }
    }

    private func combinedConflictMessage(for actionID: String, binding: HotkeyBinding) -> String? {
        var messages: [String] = []
        let others = state.settings.conflictingActionIDs(for: actionID)
        if !others.isEmpty {
            let names = others.map { shortcutActionTitle(for: $0) }.joined(separator: ", ")
            messages.append(
                state.tr(
                    en: "Conflicts with: \(names)",
                    ru: "Дублируется с: \(names)",
                    th: "ซ้ำกับ: \(names)"
                )
            )
        }
        if let sys = binding.systemConflictWarning(languageCode: state.localizer.languageCode) {
            messages.append(sys)
        }
        return messages.isEmpty ? nil : messages.joined(separator: " · ")
    }
}

// MARK: - 4. System: Accessibility, Theme, UI Language, Startup & Updates (`Система`)

struct GeneralSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var isWhatsNewExpanded: Bool = false

    private var selfUpdateStatusLabel: String? {
        switch state.selfUpdatePhase {
        case .idle:
            return nil
        case .downloading(let progress):
            let pct = Int(round(progress * 100))
            return state.tr(
                en: "Downloading MacRay.dmg… \(pct)%",
                ru: "Загрузка MacRay.dmg… \(pct)%",
                th: "กำลังดาวน์โหลด MacRay.dmg… \(pct)%"
            )
        case .mounting:
            return state.tr(
                en: "Mounting MacRay.dmg…",
                ru: "Открытие образа MacRay.dmg…",
                th: "กำลังเมานต์ MacRay.dmg…"
            )
        case .verifying:
            return state.tr(
                en: "Verifying app bundle & signature…",
                ru: "Проверка подписи и пакета приложения…",
                th: "กำลังตรวจสอบชุดแอปและลายเซ็น…"
            )
        case .installing:
            return state.tr(
                en: "Installing & relaunching MacRay…",
                ru: "Установка и перезапуск MacRay…",
                th: "กำลังติดตั้งและเปิด MacRay ใหม่…"
            )
        case .failed(let msg):
            return msg
        }
    }

    var body: some View {
        let langCode = state.localizer.languageCode
        let isAccessHealthy = state.permissions.accessibilityGranted && state.isEventTapRunning
        let themeOptions = MacRayThemeMode.allCases.map {
            MacRaySegmentedOption(value: $0, title: $0.localizedTitle(languageCode: langCode), symbolName: $0.symbolName)
        }

        SettingsCard(
            title: state.t("onboarding.perm.accessibility"),
            symbolName: isAccessHealthy ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
            accent: isAccessHealthy ? .green : .orange
        ) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isAccessHealthy ? state.t("onboarding.perm.granted") : state.t("menubar.status.noAccess"))
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(isAccessHealthy ? .green : .orange)

                    Text(state.t("menubar.accessibilityWarning"))
                        .font(.system(size: 13))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(state.t("menubar.recheckAccess")) {
                    state.recheckOrGrantAccessibility()
                }
                .buttonStyle(MacRayPrimaryButtonStyle(size: .compact))
            }
        }

        SettingsCard(
            title: state.tr(
                en: "Appearance & Interface Language",
                ru: "Тема оформления и язык интерфейса",
                th: "ธีมและภาษาของอินเทอร์เฟซ"
            ),
            subtitle: state.tr(
                en: "Changes apply immediately across all windows, menus, and popovers without restarting.",
                ru: "Изменения применяются мгновенно во всех окнах, меню и панелях без перезапуска.",
                th: "การเปลี่ยนแปลงมีผลทันทีในทุกหน้าต่างและเมนูโดยไม่ต้องเปิดแอปใหม่"
            ),
            symbolName: "paintbrush.pointed.fill",
            accent: .blue
        ) {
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

            SettingsCardDivider()

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 12) {
                    Text(state.tr(en: "Appearance", ru: "Тема оформления", th: "โหมดสีของแอป"))
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    Spacer()
                    MacRaySegmentedControl(
                        options: themeOptions,
                        selection: Binding(
                            get: { state.settings.themeMode },
                            set: { state.setThemeMode($0) }
                        )
                    )
                }
                Text(
                    state.tr(
                        en: "Softened Light (#F2F4F9) and Dark (#161822) Liquid Glass themes or automatic macOS appearance.",
                        ru: "Мягкая светлая (#F2F4F9) и тёмная (#161822) темы Liquid Glass или следование системной теме macOS.",
                        th: "ธีม Liquid Glass โทนสว่างนุ่มตา (#F2F4F9) โทนมืด (#161822) หรือปรับตามระบบ macOS อัตโนมัติ"
                    )
                )
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
            }
        }

        SettingsCard(
            title: state.tr(
                en: "Startup, Menu Bar & Window",
                ru: "Автозапуск, строка меню и окно",
                th: "การเริ่มทำงาน แถบเมนู และหน้าต่าง"
            ),
            symbolName: "macwindow",
            accent: .teal
        ) {
            DescribedToggle(
                title: state.t("setting.launchAtLogin.title"),
                description: state.t("setting.launchAtLogin.desc"),
                isOn: $state.settings.launchAtLogin
            )

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.menuBadge.title"),
                description: state.t("setting.menuBadge.desc"),
                isOn: $state.settings.showLayoutBadgeInMenuBar
            )

            SettingsCardDivider()

            DescribedToggle(
                title: state.t("setting.hapticFeedback.title"),
                description: state.t("setting.hapticFeedback.desc"),
                isOn: $state.settings.hapticFeedbackEnabled
            )
            .onChange(of: state.settings.hapticFeedbackEnabled) { _, enabled in
                HapticFeedback.isEnabled = enabled
                if enabled {
                    HapticFeedback.light()
                }
            }

            SettingsCardDivider()

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Button {
                    state.resetWindowSizeToCompact()
                } label: {
                    Label(
                        state.tr(en: "Reset Window Size", ru: "Сбросить размер окна", th: "รีเซ็ตขนาดหน้าต่าง"),
                        systemImage: "arrow.down.right.and.arrow.up.left"
                    )
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))

                Button {
                    withAnimation(MacRayMotion.panelSpring) {
                        state.showOnboarding = true
                    }
                } label: {
                    Label(
                        state.tr(en: "Run Setup Wizard", ru: "Мастер настройки", th: "เปิดตัวช่วยตั้งค่า"),
                        systemImage: "sparkles.rectangle.stack"
                    )
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))
            }
        }

        updatesCard
    }

    private var updatesCard: some View {
        let localNotes = AppUpdateConfig.localizedCurrentReleaseNotes(languageCode: state.localizer.languageCode)

        return SettingsCard(
            title: state.t("update.sectionTitle"),
            symbolName: "arrow.triangle.2.circlepath.circle.fill",
            accent: .teal
        ) {
            DescribedToggle(
                title: state.t("setting.autoUpdate.title"),
                description: state.t("setting.autoUpdate.desc"),
                isOn: $state.settings.autoCheckForUpdates
            )

            SettingsCardDivider()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(state.t("update.currentVersion")): v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild))")
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    if let status = state.updateStatusText {
                        Text(status)
                            .font(.system(size: 13))
                            .foregroundStyle(state.availableRelease != nil ? Color.accentColor : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("GitHub: \(AppUpdateConfig.githubOwner)/\(AppUpdateConfig.githubRepo)")
                            .font(.system(size: 13))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }
                }
                Spacer()
                Button {
                    HapticFeedback.light()
                    Task { await state.checkForUpdates(manual: true) }
                } label: {
                    HStack(spacing: 6) {
                        if state.isCheckingUpdates {
                            ProgressView().controlSize(.small)
                        }
                        Text(state.t("update.checkNow"))
                    }
                }
                .buttonStyle(MacRayPrimaryButtonStyle(size: .compact))
                .disabled(state.isCheckingUpdates || state.selfUpdatePhase.isBusy)
            }

            if let release = state.availableRelease {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color.accentColor)
                        Text("\(release.title) (v\(release.versionString))")
                            .font(.system(size: 14.5, weight: .semibold))
                        Spacer()
                    }

                    if case .downloading(let progress) = state.selfUpdatePhase {
                        VStack(alignment: .leading, spacing: 5) {
                            ProgressView(value: progress, total: 1.0)
                                .progressViewStyle(.linear)
                            if let label = selfUpdateStatusLabel {
                                Text(label)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if let label = selfUpdateStatusLabel {
                        HStack(spacing: 6) {
                            if state.selfUpdatePhase.isBusy {
                                ProgressView().controlSize(.small)
                            }
                            Text(label)
                                .font(.system(size: 12.5))
                                .foregroundStyle(state.selfUpdatePhase.isBusy ? Color.secondary : Color.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                        Button {
                            state.installAvailableUpdateNow()
                        } label: {
                            HStack(spacing: 6) {
                                if state.selfUpdatePhase.isBusy {
                                    ProgressView().controlSize(.small).tint(.white)
                                } else {
                                    Image(systemName: "arrow.down.circle.fill")
                                }
                                Text(state.t("update.installNow"))
                            }
                        }
                        .buttonStyle(MacRayPrimaryButtonStyle(size: .compact, fullWidth: true))
                        .disabled(state.selfUpdatePhase.isBusy)

                        Button {
                            HapticFeedback.light()
                            NSWorkspace.shared.open(release.releasePageURL)
                        } label: {
                            Label(state.t("update.openRelease"), systemImage: "safari")
                        }
                        .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
                        .disabled(state.selfUpdatePhase.isBusy)
                    }

                    let formattedNotes = UpdateService.formatReleaseNotes(release.releaseNotes)
                    if !formattedNotes.isEmpty {
                        whatsNewDisclosure(
                            versionString: release.versionString,
                            notes: formattedNotes
                        )
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    AppleFrostedGlassSurface(
                        shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                        tint: .accentColor,
                        rimWidth: 0.65
                    )
                }
            } else {
                // Always display up-to-date local release changelog for the installed build (even under GitHub 403 rate-limit backoff)
                whatsNewDisclosure(
                    versionString: "\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild))",
                    notes: localNotes
                )
            }
        }
    }

    private func whatsNewDisclosure(versionString: String, notes: String) -> some View {
        DisclosureGroup(
            isExpanded: $isWhatsNewExpanded,
            content: {
                Text(notes)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            },
            label: {
                Text(
                    state.tr(
                        en: "What's New in v\(versionString)",
                        ru: "Что нового в v\(versionString)",
                        th: "มีอะไรใหม่ใน v\(versionString)"
                    )
                )
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
            }
        )
        .onChange(of: isWhatsNewExpanded) { _, _ in HapticFeedback.light() }
    }
}

// MARK: - 5. Logs, History, Backup & Ecosystem Sync (`Логи и синк` — zero duplicate About card)

struct SyncAndLogsSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var isLogViewerExpanded: Bool = false
    @State private var showErrorsAndWarningsOnly: Bool = false
    @State private var liveLogLines: [String] = []

    var body: some View {
        subscriptionAndAccessCard
        ecosystemAccountAndSyncCard
        historyCard
        diagnosticsCard
        backupCard
    }

    private var historyCard: some View {
        SettingsCard(
            title: state.tr(en: "Translation History", ru: "История переводов", th: "ประวัติการแปล"),
            symbolName: "clock.arrow.trianglehead.counterclockwise.rotate.90",
            accent: .teal
        ) {
            DescribedToggle(
                title: state.t("setting.historyEnabled.title"),
                description: state.t("setting.historyEnabled.desc"),
                isOn: $state.settings.translationHistoryEnabled
            )

            if !state.translationHistory.isEmpty {
                SettingsCardDivider()

                HStack {
                    Text(
                        state.tr(
                            en: "Saved entries: \(state.translationHistory.count)",
                            ru: "Сохранено записей: \(state.translationHistory.count)",
                            th: "รายการที่บันทึกไว้: \(state.translationHistory.count)"
                        )
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    Spacer()
                    Button(state.t("translator.clearHistory")) {
                        HapticFeedback.light()
                        state.clearTranslationHistory()
                    }
                    .buttonStyle(MacRayDestructiveButtonStyle(size: .compact))
                }
            }
        }
    }

    private var diagnosticsCard: some View {
        let logFilterOptions: [MacRaySegmentedOption<Bool>] = [
            MacRaySegmentedOption(
                value: false,
                title: state.tr(en: "All Events", ru: "Все события", th: "ทั้งหมด")
            ),
            MacRaySegmentedOption(
                value: true,
                title: state.tr(en: "Warnings & Errors", ru: "Ошибки и сбои", th: "คำเตือนและข้อผิดพลาด")
            ),
        ]

        return SettingsCard(
            title: state.t("diagnostics.sectionTitle"),
            subtitle: state.t("diagnostics.desc"),
            symbolName: "ladybug.fill",
            accent: .orange
        ) {
            HStack(spacing: 6) {
                Image(systemName: "folder.badge.gearshape")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.orange)
                Text("~/Library/Logs/MacRay/macray.log")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
            )

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Button {
                    state.openErrorLogFolder()
                } label: {
                    Label(
                        state.tr(en: "Logs Folder", ru: "Папка логов", th: "โฟลเดอร์ล็อก"),
                        systemImage: "folder"
                    )
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))

                Button {
                    state.openErrorLogFile()
                } label: {
                    Label(state.t("diagnostics.openLog"), systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))

                Button {
                    state.copyErrorReportToClipboard()
                } label: {
                    Label(state.t("diagnostics.copyReport"), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(MacRayPrimaryButtonStyle(size: .compact, fullWidth: true))
            }

            SettingsCardDivider()

            DisclosureGroup(
                isExpanded: $isLogViewerExpanded,
                content: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            MacRaySegmentedControl(
                                options: logFilterOptions,
                                selection: $showErrorsAndWarningsOnly,
                                height: 26
                            )
                            .onChange(of: showErrorsAndWarningsOnly) { _, _ in
                                reloadLiveLogs()
                            }

                            Spacer()

                            Button {
                                HapticFeedback.light()
                                reloadLiveLogs()
                            } label: {
                                Label(
                                    state.tr(en: "Refresh", ru: "Обновить", th: "รีเฟรช"),
                                    systemImage: "arrow.clockwise"
                                )
                            }
                            .buttonStyle(MacRaySecondaryButtonStyle(size: .inline))

                            Button {
                                Task {
                                    await state.clearErrorLogs()
                                    reloadLiveLogs()
                                }
                            } label: {
                                Label(
                                    state.tr(en: "Clear", ru: "Очистить", th: "ล้าง"),
                                    systemImage: "trash"
                                )
                            }
                            .buttonStyle(MacRayDestructiveButtonStyle(size: .inline))
                        }
                        .padding(.top, 6)

                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                if liveLogLines.isEmpty {
                                    Text(
                                        showErrorsAndWarningsOnly
                                            ? state.tr(
                                                en: "No warnings or errors recorded ✓",
                                                ru: "Ошибок и предупреждений не зафиксировано ✓",
                                                th: "ไม่พบคำเตือนหรือข้อผิดพลาด ✓"
                                            )
                                            : state.tr(
                                                en: "No log entries yet.",
                                                ru: "Записей в логе пока нет.",
                                                th: "ยังไม่มีบันทึกล็อก"
                                            )
                                    )
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                } else {
                                    ForEach(Array(liveLogLines.enumerated()), id: \.offset) { _, line in
                                        let isErr = line.contains("[ERROR]")
                                        let isWarn = line.contains("[WARN]")
                                        Text(line)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(
                                                isErr
                                                    ? Color.red
                                                    : (isWarn ? Color.orange : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(0.86))
                                            )
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                            .padding(8)
                        }
                        .frame(height: 170)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(colorScheme == .dark ? Color.black.opacity(0.32) : Color.black.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme), lineWidth: 0.75)
                        )
                    }
                },
                label: {
                    Text(
                        state.tr(
                            en: "Inspect & clear diagnostic logs in-app",
                            ru: "Просмотр и очистка логов прямо в приложении",
                            th: "ดูและล้างบันทึกล็อกภายในแอป"
                        )
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                }
            )
            .onChange(of: isLogViewerExpanded) { _, expanded in
                HapticFeedback.light()
                if expanded {
                    reloadLiveLogs()
                }
            }
        }
    }

    private var backupCard: some View {
        SettingsCard(
            title: state.t("setting.backup.title"),
            subtitle: state.t("setting.backup.desc"),
            symbolName: "externaldrive.badge.timemachine",
            accent: .indigo
        ) {
            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Button {
                    state.exportBackupInteractive()
                } label: {
                    Label(state.t("common.export"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))

                Button {
                    state.importBackupInteractive()
                } label: {
                    Label(state.t("common.import"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))
            }
        }
    }

    private func reloadLiveLogs() {
        let filterErrors = showErrorsAndWarningsOnly
        Task {
            let fetched = await state.fetchRecentLogLines(errorsOnly: filterErrors, limit: 80)
            await MainActor.run {
                liveLogLines = fetched.reversed()
            }
        }
    }

    private var subscriptionAndAccessCard: some View {
        let entitlement = state.ecosystemEntitlement
        let hasActivePro = entitlement?.isCurrentlyValid == true
        let isCloudActive = state.cloudSyncMode == .cloudKitPrivateDB

        let planTitle: String = {
            if let entitlement, hasActivePro {
                let planLabel: String = {
                    switch entitlement.plan.lowercased() {
                    case "yearly", "annual":
                        return state.tr(en: "Yearly", ru: "Годовая", th: "รายปี")
                    case "monthly":
                        return state.tr(en: "Monthly", ru: "Месячная", th: "รายเดือน")
                    default:
                        return entitlement.plan.capitalized
                    }
                }()
                return "MacRay Pro · \(planLabel)"
            }
            return state.tr(
                en: "MacRay macOS · Offline + BYOK",
                ru: "MacRay macOS · Офлайн + BYOK",
                th: "MacRay macOS · ออฟไลน์ + BYOK"
            )
        }()

        let badgeTitle = hasActivePro
            ? "PRO"
            : state.tr(en: "Free · BYOK", ru: "Базовый · BYOK", th: "ฟรี · BYOK")
        let badgeColor: Color = hasActivePro ? .green : .cyan

        let detailText: String = {
            if let entitlement, hasActivePro {
                if let expiry = entitlement.expirationDate {
                    let fmt = DateFormatter()
                    fmt.locale = Locale(identifier: state.localizer.languageCode)
                    fmt.dateStyle = .medium
                    fmt.timeStyle = .none
                    let dateStr = fmt.string(from: expiry)
                    return state.tr(
                        en: "Unified subscription synced with MacRay Mobile (active until \(dateStr)). Cloud sync, AI cascade, and presets are active.",
                        ru: "Единая подписка синхронизирована с MacRay Mobile (активна до \(dateStr)). Облачная синхронизация, каскад ИИ и пресеты активны.",
                        th: "ซิงค์สมาชิกกับ MacRay Mobile แล้ว (ใช้งานได้ถึง \(dateStr)) พร้อมซิงค์คลาวด์และลำดับ AI"
                    )
                }
                return state.tr(
                    en: "Unified MacRay Pro subscription is synced with MacRay Mobile across dictionary, history, tones, and AI keys.",
                    ru: "Единая подписка MacRay Pro синхронизирована с MacRay Mobile: словарь, история, тоны и ключи ИИ едины.",
                    th: "ซิงค์สมาชิก MacRay Pro กับ MacRay Mobile ทั้งพจนานุกรม ประวัติ โทน และคีย์ AI"
                )
            }
            return state.tr(
                en: "On macOS, Apple Offline, Apple Intelligence, and your own BYOK keys (Groq, Gemini, OpenRouter, etc.) work freely. Sign in with Apple ID to sync with MacRay Mobile.",
                ru: "На macOS Apple Offline, Apple Intelligence и ваши собственные ключи (Groq, Gemini, OpenRouter и др.) работают свободно. Войдите с Apple ID для синхронизации с MacRay Mobile.",
                th: "บน macOS คุณสามารถใช้ Apple Offline, Apple Intelligence และคีย์ BYOK ของคุณเองได้ฟรี ลงชื่อเข้าด้วย Apple ID เพื่อซิงค์กับ MacRay Mobile"
            )
        }()

        return SettingsCard(
            title: state.tr(
                en: "Subscription & Access Status",
                ru: "Подписка и статус доступа",
                th: "สถานะสมาชิกและการเข้าถึง"
            ),
            symbolName: hasActivePro ? "checkmark.seal.fill" : "sparkles",
            accent: badgeColor
        ) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(planTitle)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))

                    Text(
                        isCloudActive
                            ? state.tr(
                                en: "Ecosystem status: CloudKit active",
                                ru: "Статус экосистемы: CloudKit активен",
                                th: "สถานะระบบนิเวศ: CloudKit ทำงานอยู่"
                            )
                            : state.tr(
                                en: "Ecosystem status: local mode on Mac",
                                ru: "Статус экосистемы: локальный режим на Mac",
                                th: "สถานะระบบนิเวศ: โหมดในเครื่องบน Mac"
                            )
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }

                Spacer(minLength: 8)

                Text(badgeTitle)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(badgeColor.opacity(0.16)))
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text(detailText)
                .font(.system(size: 12.5))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            if let manageURL = URL(string: hasActivePro ? "https://apps.apple.com/account/subscriptions" : "https://kingkemal.github.io/MacRay/") {
                HStack(spacing: MacRayLayoutMetrics.buttonSpacing) {
                    Button {
                        HapticFeedback.light()
                        NSWorkspace.shared.open(manageURL)
                    } label: {
                        Label(
                            hasActivePro
                                ? state.tr(en: "Manage Subscription ↗", ru: "Управление подпиской ↗", th: "จัดการการสมัครสมาชิก ↗")
                                : state.tr(en: "Learn About Ecosystem ↗", ru: "Подробнее об экосистеме ↗", th: "ดูข้อมูลระบบนิเวศ ↗"),
                            systemImage: hasActivePro ? "creditcard" : "safari"
                        )
                    }
                    .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
                }
            }
        }
    }

    private var ecosystemAccountAndSyncCard: some View {
        let isCloudActive = state.cloudSyncMode == .cloudKitPrivateDB
        return SettingsCard(
            title: state.tr(
                en: "iCloud Ecosystem & Sign in with Apple",
                ru: "Экосистема iCloud и Sign in with Apple",
                th: "ระบบซิงค์ iCloud และ Sign in with Apple"
            ),
            symbolName: isCloudActive ? "icloud.fill" : "internaldrive.fill",
            accent: .cyan
        ) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        switch state.appleAuth.authState {
                        case .signedIn(let userID, _, _):
                            Text(state.tr(en: "Apple ID Signed In", ru: "Apple ID подключён", th: "ลงชื่อเข้า Apple ID แล้ว"))
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                            Text("ID: \(userID.prefix(10))…")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        case .signedOut:
                            Text(state.tr(en: "Sign in with Apple ID", ru: "Войдите через Apple ID", th: "ลงชื่อเข้าด้วย Apple ID"))
                                .font(.system(size: 14.5, weight: .semibold))
                        case .entitlementUnavailable:
                            Text(
                                state.tr(
                                    en: "Local Mode (Personal Signing)",
                                    ru: "Локальный режим (Personal подпись)",
                                    th: "โหมดในเครื่อง (Personal Signing)"
                                )
                            )
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.orange)
                        }

                        Text(isCloudActive ? "CloudKit" : state.tr(en: "Local", ru: "Локально", th: "ในเครื่อง"))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isCloudActive ? Color.green : Color.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill((isCloudActive ? Color.green : Color.orange).opacity(0.15)))
                    }

                    Text(
                        state.appleAuth.authState == .entitlementUnavailable
                            ? state.tr(
                                en: "Paid Apple Developer Team & provisioning profile required for CloudKit and Sign in with Apple.",
                                ru: "Для CloudKit и Sign in with Apple требуется платный Apple Developer Team и профиль подписи.",
                                th: "ต้องใช้บัญชีนักพัฒนา Apple แบบชำระเงินสำหรับ CloudKit และ Sign in with Apple"
                            )
                            : state.tr(
                                en: "Sync dictionary, history, tones, API keys & subscription status with MacRay Mobile.",
                                ru: "Синхронизация словаря, истории, тонов, API-ключей и подписки с MacRay Mobile.",
                                th: "ซิงค์พจนานุกรม ประวัติ โทน API Key และสถานะสมาชิกกับ MacRay Mobile"
                            )
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)

                    if let syncedAt = state.lastEcosystemSyncDate {
                        let fmt = DateFormatter()
                        let _ = { fmt.dateFormat = "HH:mm:ss" }()
                        Text(
                            state.tr(
                                en: "Last synced: \(fmt.string(from: syncedAt))",
                                ru: "Последняя синхронизация: \(fmt.string(from: syncedAt))",
                                th: "ซิงค์ล่าสุด: \(fmt.string(from: syncedAt))"
                            )
                        )
                        .font(.system(size: 11.5))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }
                }

                Spacer(minLength: 8)

                if state.appleAuth.isSignedIn {
                    Button(state.tr(en: "Sign Out", ru: "Выйти", th: "ออกจากระบบ")) {
                        state.signOutFromApple()
                    }
                    .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
                } else {
                    Button {
                        state.signInWithApple()
                    } label: {
                        Label(
                            state.tr(en: "Sign in with Apple", ru: "Войти с Apple", th: "ลงชื่อเข้าด้วย Apple"),
                            systemImage: "apple.logo"
                        )
                    }
                    .buttonStyle(MacRayPrimaryButtonStyle(size: .compact))
                    .disabled(state.appleAuth.authState == .entitlementUnavailable)
                }
            }

            SettingsCardDivider()

            HStack {
                Toggle(isOn: $state.iCloudSyncEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.tr(en: "Sync with MacRay Mobile", ru: "Синхронизация с MacRay Mobile", th: "ซิงค์กับ MacRay Mobile"))
                            .font(.system(size: 13.5, weight: .medium))
                        Text(
                            state.tr(
                                en: "Dictionary (LWW), history, tones & AI keys (excluding local Ollama).",
                                ru: "Словарь (LWW), история, тоны и ключи ИИ (кроме локального Ollama).",
                                th: "พจนานุกรม (LWW) ประวัติ โทน และคีย์ AI (ยกเว้น Ollama ในเครื่อง)"
                            )
                        )
                        .font(.system(size: 12))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }
                }
                .toggleStyle(.switch)

                Spacer(minLength: 10)

                Button {
                    state.syncEcosystemNow()
                } label: {
                    if state.isSyncingCloud {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(
                            state.tr(en: "Sync Now", ru: "Синхронизировать", th: "ซิงค์ตอนนี้"),
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                    }
                }
                .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
                .disabled(state.isSyncingCloud || !state.iCloudSyncEnabled)
            }
        }
    }
}

// MARK: - Inline Per-App Rules & Personal Dictionary (`Раскладка`)

struct PerAppRulesInlineContent: View {
    @Bindable var state: MacRayAppState
    @State private var newBundleID: String = ""
    @State private var newAppName: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                state.tr(
                    en: "Disable Auto-Switch per application (Terminal, Xcode, IDEs, games). Password fields are always protected everywhere.",
                    ru: "Отключайте автопереключение для терминалов, IDE и игр. Поля паролей всегда защищены во всех приложениях.",
                    th: "ปิดการสลับแป้นพิมพ์อัตโนมัติในบางแอป (เช่น Terminal, IDE หรือเกม) ช่องรหัสผ่านได้รับการป้องกันเสมอ"
                )
            )
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineSpacing(2)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                TextField("Bundle ID (e.g. com.jetbrains.intellij)", text: $newBundleID)
                    .font(.system(size: 13.5))
                    .textFieldStyle(.roundedBorder)
                TextField(
                    state.tr(en: "App Name", ru: "Название приложения", th: "ชื่อแอป"),
                    text: $newAppName
                )
                .font(.system(size: 13.5))
                .textFieldStyle(.roundedBorder)
                Button(state.t("common.add")) {
                    let bid = newBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                    let name = newAppName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !bid.isEmpty else { return }
                    HapticFeedback.light()
                    if !state.settings.appRules.contains(where: { $0.bundleIdentifier == bid }) {
                        state.settings.appRules.append(
                            AppExceptionRule(bundleIdentifier: bid, appName: name.isEmpty ? bid : name)
                        )
                    }
                    newBundleID = ""
                    newAppName = ""
                }
                .buttonStyle(MacRayPrimaryButtonStyle(size: .compact, minWidth: 96))
            }

            ForEach($state.settings.appRules) { $rule in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.appName).font(.system(size: 14, weight: .semibold))
                            Text(rule.bundleIdentifier).font(.system(size: 12.5, design: .monospaced)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle(
                            state.tr(en: "Disable Auto-Switch", ru: "Отключить автопереключение", th: "ปิดการสลับอัตโนมัติ"),
                            isOn: $rule.disableAutoSwitch
                        )
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                        Button(role: .destructive) {
                            HapticFeedback.light()
                            state.settings.appRules.removeAll { $0.bundleIdentifier == rule.bundleIdentifier }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(MacRayIconButtonStyle(diameter: MacRayLayoutMetrics.settingsButtonHeight, isDestructive: true))
                    }
                }
                .padding(.vertical, 4)
                SettingsCardDivider()
            }
        }
    }
}

struct DictionaryInlineContent: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var newWord: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                state.tr(
                    en: "Words in your local exceptions dictionary are never altered by Auto-Switch and are preserved in translations.",
                    ru: "Слова в словаре исключений никогда не изменяются при автопереключении раскладки и сохраняются при переводе.",
                    th: "คำในพจนานุกรมยกเว้นจะไม่ถูกเปลี่ยนโดยระบบสลับแป้นพิมพ์และคงรูปเดิมเมื่อแปลภาษา"
                )
            )
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineSpacing(2)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                TextField(
                    state.tr(en: "New exception word…", ru: "Новое слово-исключение…", th: "เพิ่มคำยกเว้นใหม่…"),
                    text: $newWord
                )
                .font(.system(size: 13.5))
                .textFieldStyle(.roundedBorder)
                .onSubmit(addCurrentWord)

                Button(state.t("common.add"), action: addCurrentWord)
                    .buttonStyle(MacRayPrimaryButtonStyle(size: .compact, minWidth: 96))
            }

            if state.customDictionaryWords.isEmpty {
                let key = state.settings.quickAddDictionaryHotkey.displayString
                Text(
                    state.tr(
                        en: "No custom words yet. Press \(key) in any app to quick-add.",
                        ru: "Пока нет пользовательских слов. Нажмите \(key) в любом приложении.",
                        th: "ยังไม่มีคำที่กำหนดเอง กด \(key) ในแอปใดก็ได้เพื่อเพิ่มอย่างรวดเร็ว"
                    )
                )
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(state.customDictionaryWords, id: \.self) { word in
                        HStack(spacing: 8) {
                            Text(word)
                                .font(.system(size: 13.5, design: .monospaced))
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Button {
                                HapticFeedback.light()
                                state.removeDictionaryWord(word)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            AppleFrostedGlassSurface(shape: Capsule(), rimWidth: 0.75)
                        }
                    }
                }
            }
        }
    }

    private func addCurrentWord() {
        let word = newWord
        newWord = ""
        Task { await state.quickAddWord(word) }
    }
}

// MARK: - 6. About Creator & Program (`Об авторе` — Block 8 Clean Brand Redesign)

struct AboutCreatorMacView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState

    private let youtubeURL = URL(string: "https://www.youtube.com/@KMLDMusicLab")
    private let websiteURL = URL(string: "https://kingkemal.github.io/MacRay/")
    private let githubURL = URL(string: "https://github.com/KingKemal/MacRay")
    private let privacyURL = URL(string: "https://kingkemal.github.io/MacRay/privacy.html")
    private let termsURL = URL(string: "https://kingkemal.github.io/MacRay/terms.html")

    var body: some View {
        // 1. Clean Hero Brand Header — ONE prominent avatar/emblem + crisp typography (zero overlapping small badges)
        SettingsCard(accent: .cyan) {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.cyan.opacity(colorScheme == .dark ? 0.26 : 0.16),
                                    Color.clear,
                                ],
                                center: .center,
                                startRadius: 28,
                                endRadius: 74
                            )
                        )
                        .frame(width: 126, height: 126)

                    Image("CreatorAvatar")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 104, height: 104)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(colorScheme == .dark ? 0.45 : 0.92),
                                            Color.cyan.opacity(0.58),
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 2
                                )
                        )
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.12), radius: 10, x: 0, y: 4)
                }

                VStack(spacing: 5) {
                    Text("KMLD MUSIC LAB")
                        .font(.system(size: 20, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))

                    Text(
                        state.tr(
                            en: "Creator of the MacRay Ecosystem · macOS & iOS",
                            ru: "Разработчик экосистемы MacRay · macOS и iOS",
                            th: "ผู้พัฒนาระบบนิเวศ MacRay · macOS และ iOS"
                        )
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }

        // 2. About the Project Card (`О проекте`)
        SettingsCard(
            title: state.tr(en: "About the Project", ru: "О проекте", th: "เกี่ยวกับโปรเจกต์"),
            symbolName: "sparkles",
            accent: .teal
        ) {
            Text(
                state.tr(
                    en: "MacRay unites an instant AI & offline translator with a privacy-first keyboard layout auto-switcher in a 120Hz Liquid Glass interface. Powered by the shared MacRayCore engine, your tones, refinements, dictionary, and keys stay consistent across macOS and MacRay Mobile.",
                    ru: "MacRay объединяет мгновенный ИИ- и офлайн-переводчик с локальным автопереключателем раскладки в 120 Гц интерфейсе Liquid Glass. Общее ядро MacRayCore синхронизирует тоны, доработки, словарь и ключи между macOS и MacRay Mobile.",
                    th: "MacRay ผสานนักแปลภาษา AI และออฟไลน์เข้ากับตัวสลับผังแป้นพิมพ์อัตโนมัติในดีไซน์ Liquid Glass 120Hz โดยใช้แกนกลาง MacRayCore ร่วมกันระหว่าง macOS และ MacRay Mobile"
                )
            )
            .font(.system(size: 13))
            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            .lineSpacing(2.5)
            .fixedSize(horizontal: false, vertical: true)
        }

        // 3. Official Channels Card (`Официальные каналы`)
        SettingsCard(
            title: state.tr(en: "Official Channels", ru: "Официальные каналы", th: "ช่องทางอย่างเป็นทางการ"),
            symbolName: "globe",
            accent: .blue
        ) {
            VStack(spacing: 10) {
                if let youtubeURL {
                    channelButtonRow(
                        title: state.tr(
                            en: "KMLD MUSIC LAB on YouTube",
                            ru: "YouTube-канал KMLD MUSIC LAB",
                            th: "ช่อง YouTube ของ KMLD MUSIC LAB"
                        ),
                        subtitle: "@KMLDMusicLab",
                        actionLabel: state.tr(en: "Open ↗", ru: "Открыть ↗", th: "เปิด ↗"),
                        symbolName: "play.rectangle.fill",
                        gradientColors: [Color.red, Color(red: 0.78, green: 0.08, blue: 0.14)],
                        url: youtubeURL
                    )
                }

                SettingsCardDivider()

                if let websiteURL {
                    channelButtonRow(
                        title: state.tr(
                            en: "Official MacRay Website",
                            ru: "Официальный сайт MacRay",
                            th: "เว็บไซต์ทางการของ MacRay"
                        ),
                        subtitle: state.tr(
                            en: "kingkemal.github.io/MacRay — releases, demo & ecosystem guide",
                            ru: "kingkemal.github.io/MacRay — релизы, демо и обзор экосистемы",
                            th: "kingkemal.github.io/MacRay — รีลีส เดโม และคู่มือระบบนิเวศ"
                        ),
                        actionLabel: state.tr(en: "Visit ↗", ru: "Перейти ↗", th: "เยี่ยมชม ↗"),
                        symbolName: "safari.fill",
                        gradientColors: [.cyan, .blue],
                        url: websiteURL
                    )
                }

                if let githubURL {
                    SettingsCardDivider()

                    channelButtonRow(
                        title: state.tr(
                            en: "GitHub Repository & Releases",
                            ru: "Репозиторий и релизы на GitHub",
                            th: "ซอร์สโค้ดและรีลีสบน GitHub"
                        ),
                        subtitle: "github.com/KingKemal/MacRay",
                        actionLabel: "GitHub ↗",
                        symbolName: "chevron.left.forwardslash.chevron.right",
                        gradientColors: [Color(red: 0.22, green: 0.25, blue: 0.32), Color(red: 0.12, green: 0.14, blue: 0.20)],
                        url: githubURL
                    )
                }
            }
        }

        // 4. Privacy & Local Keys (BYOK) Card (`Приватность и локальные ключи (BYOK)`)
        SettingsCard(
            title: state.tr(
                en: "Privacy & Local Keys (BYOK)",
                ru: "Приватность и локальные ключи (BYOK)",
                th: "ความเป็นส่วนตัวและคีย์ในเครื่อง (BYOK)"
            ),
            symbolName: "lock.shield.fill",
            accent: .green
        ) {
            Text(
                state.tr(
                    en: "Your API keys stay encrypted in macOS Keychain. Apple Offline translation, Apple Intelligence, and keyboard layout auto-switching run 100% locally on your Mac with zero telemetry, zero ads, and zero token markup.",
                    ru: "Ваши API-ключи защищены в связке ключей macOS Keychain. Системный перевод Apple Offline, Apple Intelligence и автопереключение раскладки работают полностью локально на вашем Mac — без телеметрии, рекламы и наценок на токены.",
                    th: "API Key ของคุณถูกเข้ารหัสไว้ใน macOS Keychain ส่วนการแปล Apple Offline, Apple Intelligence และการสลับแป้นพิมพ์ทำงานในเครื่อง 100% โดยไม่มีโฆษณาและไม่เก็บข้อมูลการใช้งาน"
                )
            )
            .font(.system(size: 13))
            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            .lineSpacing(2.5)
            .fixedSize(horizontal: false, vertical: true)
        }

        // 5. Version & Legal Card (`Версия и правовая информация`)
        SettingsCard(
            title: state.tr(
                en: "Version & Legal Information",
                ru: "Версия и правовая информация",
                th: "เวอร์ชันและข้อมูลทางกฎหมาย"
            ),
            symbolName: "doc.text.fill",
            accent: .secondary
        ) {
            HStack {
                Label(
                    state.tr(en: "App Version", ru: "Версия приложения", th: "เวอร์ชันแอป"),
                    systemImage: "app.badge.checkmark"
                )
                .font(.system(size: 13.5, weight: .medium))
                Spacer()
                Text("MacRay v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild)) · macOS arm64")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            }

            SettingsCardDivider()

            Text(
                state.tr(
                    en: "Open-source acknowledgements: Accessibility selection replacement incorporates portions adapted under the MIT License.",
                    ru: "Открытые компоненты: модуль безопасной подстановки выделения включает фрагменты, адаптированные по лицензии MIT.",
                    th: "กิตติกรรมประกาศโอเพนซอร์ส: โมดูลแทนที่ข้อความที่เลือกบางส่วนดัดแปลงภายใต้สัญญาอนุญาต MIT"
                )
            )
            .font(.system(size: 12))
            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            .fixedSize(horizontal: false, vertical: true)

            SettingsCardDivider()

            HStack(spacing: MacRayLayoutMetrics.buttonSpacing) {
                if let privacyURL {
                    Button {
                        HapticFeedback.light()
                        NSWorkspace.shared.open(privacyURL)
                    } label: {
                        Label(
                            state.tr(en: "Privacy Policy ↗", ru: "Политика конфиденциальности ↗", th: "นโยบายความเป็นส่วนตัว ↗"),
                            systemImage: "hand.raised.fill"
                        )
                    }
                    .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))
                }

                if let termsURL {
                    Button {
                        HapticFeedback.light()
                        NSWorkspace.shared.open(termsURL)
                    } label: {
                        Label(
                            state.tr(en: "Terms of Use ↗", ru: "Условия использования ↗", th: "ข้อกำหนดการใช้งาน ↗"),
                            systemImage: "doc.plaintext"
                        )
                    }
                    .buttonStyle(MacRaySecondaryButtonStyle(size: .compact, fullWidth: true))
                }
            }

            Text("© 2026 KMLD MUSIC LAB. All rights reserved.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)
        }
    }

    private func channelButtonRow(
        title: String,
        subtitle: String,
        actionLabel: String,
        symbolName: String,
        gradientColors: [Color],
        url: URL
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(actionLabel) {
                HapticFeedback.light()
                NSWorkspace.shared.open(url)
            }
            .buttonStyle(MacRaySecondaryButtonStyle(size: .compact))
        }
    }
}
