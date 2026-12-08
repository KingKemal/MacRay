import AppKit
import MacRayDesktopKit
import MacRayCore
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
            VStack(alignment: .leading, spacing: 16) {
                switch section {
                case .translator:
                    TranslatorAndAISection(state: state)
                case .switcher:
                    SwitcherSettingsSection(state: state)
                case .general:
                    GeneralSettingsSection(state: state)
                case .support:
                    DonationView(state: state)
                }
            }
            .padding(18)
        }
        .onChange(of: state.settings) { _, _ in
            state.persistSettings()
        }
    }
}

// MARK: - 1. General, Accessibility, GitHub Updates & Diagnostics Log

struct GeneralSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var isWhatsNewExpanded: Bool = false

    private var selfUpdateStatusLabel: String? {
        let isRU = state.localizer.languageCode == "ru"
        switch state.selfUpdatePhase {
        case .idle:
            return nil
        case .downloading(let progress):
            let pct = Int(round(progress * 100))
            return isRU ? "Загрузка MacRay.dmg… \(pct)%" : "Downloading MacRay.dmg… \(pct)%"
        case .mounting:
            return isRU ? "Открытие образа MacRay.dmg…" : "Mounting MacRay.dmg…"
        case .verifying:
            return isRU ? "Проверка подписи и Bundle ID…" : "Verifying app bundle…"
        case .installing:
            return isRU ? "Установка и перезапуск MacRay…" : "Installing & relaunching MacRay…"
        case .failed(let msg):
            return msg
        }
    }

    var body: some View {
        GlassSectionCard(
            title: state.t("onboarding.perm.accessibility"),
            symbolName: state.permissions.accessibilityGranted && state.isEventTapRunning ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
            accent: state.permissions.accessibilityGranted && state.isEventTapRunning ? .green : .orange
        ) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        state.permissions.accessibilityGranted && state.isEventTapRunning
                            ? state.t("onboarding.perm.granted")
                            : state.t("menubar.status.noAccess")
                    )
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(state.permissions.accessibilityGranted && state.isEventTapRunning ? .green : .orange)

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
                .buttonStyle(PrimaryPillButtonStyle())
            }
        }

        GlassSectionCard(
            title: state.t("nav.general"),
            symbolName: "slider.horizontal.3",
            accent: .blue
        ) {
            DescribedToggle(
                title: state.t("setting.master.title"),
                description: state.t("setting.master.desc"),
                isOn: $state.settings.isMasterEnabled
            )

            Divider()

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

            Divider()

            DescribedToggle(
                title: state.t("setting.launchAtLogin.title"),
                description: state.t("setting.launchAtLogin.desc"),
                isOn: $state.settings.launchAtLogin
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.menuBadge.title"),
                description: state.t("setting.menuBadge.desc"),
                isOn: $state.settings.showLayoutBadgeInMenuBar
            )

            Divider()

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
        }

        ecosystemAccountAndSyncCard

        GlassSectionCard(
            title: state.t("update.sectionTitle"),
            symbolName: "arrow.triangle.2.circlepath.circle.fill",
            accent: .teal
        ) {
            DescribedToggle(
                title: state.t("setting.autoUpdate.title"),
                description: state.t("setting.autoUpdate.desc"),
                isOn: $state.settings.autoCheckForUpdates
            )

            Divider()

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
                            .lineLimit(1)
                    }
                }
                .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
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
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(PrimaryPillButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
                        .disabled(state.selfUpdatePhase.isBusy)

                        Button {
                            HapticFeedback.light()
                            NSWorkspace.shared.open(release.releasePageURL)
                        } label: {
                            Label(state.t("update.openRelease"), systemImage: "safari")
                                .lineLimit(1)
                        }
                        .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                        .disabled(state.selfUpdatePhase.isBusy)
                    }

                    let formattedNotes = UpdateService.formatReleaseNotes(release.releaseNotes)
                    if !formattedNotes.isEmpty {
                        DisclosureGroup(
                            isExpanded: $isWhatsNewExpanded,
                            content: {
                                Text(formattedNotes)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 6)
                            },
                            label: {
                                Text(
                                    state.localizer.languageCode == "ru"
                                        ? "Что нового в v\(release.versionString)"
                                        : "What's New in v\(release.versionString)"
                                )
                                .font(.system(size: 13.5, weight: .medium))
                            }
                        )
                        .onChange(of: isWhatsNewExpanded) { _, _ in HapticFeedback.light() }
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
            } else if let latest = state.latestKnownRelease {
                let formattedNotes = UpdateService.formatReleaseNotes(latest.releaseNotes)
                if !formattedNotes.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isWhatsNewExpanded,
                        content: {
                            Text(formattedNotes)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 6)
                        },
                        label: {
                            Text(
                                state.localizer.languageCode == "ru"
                                    ? "Что нового в v\(latest.versionString)"
                                    : "What's New in v\(latest.versionString)"
                            )
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        }
                    )
                    .onChange(of: isWhatsNewExpanded) { _, _ in HapticFeedback.light() }
                }
            }
        }

        GlassSectionCard(
            title: state.t("diagnostics.sectionTitle"),
            symbolName: "ladybug.fill",
            accent: .orange
        ) {
            Text(state.t("diagnostics.desc"))
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Button {
                    state.openErrorLogFile()
                } label: {
                    Label(state.t("diagnostics.openLog"), systemImage: "doc.text.magnifyingglass")
                        .lineLimit(1)
                }
                .buttonStyle(CleanBorderedButtonStyle(fullWidth: true))

                Button {
                    state.copyErrorReportToClipboard()
                } label: {
                    Label(state.t("diagnostics.copyReport"), systemImage: "doc.on.clipboard")
                        .lineLimit(1)
                }
                .buttonStyle(PrimaryPillButtonStyle(fullWidth: true))
            }
        }

        GlassSectionCard(
            title: state.t("setting.backup.title"),
            symbolName: "externaldrive.badge.timemachine",
            accent: .indigo
        ) {
            Text(state.t("setting.backup.desc"))
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Button {
                    state.exportBackupInteractive()
                } label: {
                    Label(state.t("common.export"), systemImage: "square.and.arrow.up")
                        .lineLimit(1)
                }
                .buttonStyle(CleanBorderedButtonStyle())

                Button {
                    state.importBackupInteractive()
                } label: {
                    Label(state.t("common.import"), systemImage: "square.and.arrow.down")
                        .lineLimit(1)
                }
                .buttonStyle(CleanBorderedButtonStyle())

                Spacer(minLength: MacRayLayoutMetrics.buttonSpacing)

                Button {
                    state.showOnboarding = true
                } label: {
                    Label(
                        state.localizer.languageCode == "ru" ? "Мастер настройки" : "Setup Wizard",
                        systemImage: "sparkles.rectangle.stack"
                    )
                    .lineLimit(1)
                }
                .buttonStyle(CleanBorderedButtonStyle())
            }
        }
    }

    private var ecosystemAccountAndSyncCard: some View {
        let isRU = state.localizer.languageCode == "ru"
        return GlassSectionCard(
            title: isRU ? "Экосистема iCloud и Sign in with Apple" : "iCloud Ecosystem & Sign in with Apple",
            symbolName: "icloud.fill",
            accent: .cyan
        ) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    switch state.appleAuth.authState {
                    case .signedIn(let userID, let name, let email):
                        Text(name ?? email ?? (isRU ? "Аккаунт Apple подключён" : "Apple Account Signed In"))
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text("ID: \(userID.prefix(12))… · \(state.cloudSyncMode == .cloudKitPrivateDB ? "CloudKit Active" : (isRU ? "Локальный режим" : "Local Fallback"))")
                            .font(.system(size: 12))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    case .signedOut:
                        Text(isRU ? "Войдите через Apple ID" : "Sign in with Apple ID")
                            .font(.system(size: 14.5, weight: .semibold))
                        Text(isRU ? "Синхронизация словаря, истории, тонов, API-ключей и Pro-подписки с iOS." : "Sync dictionary, history, tones, API keys & Pro status with iOS.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    case .entitlementUnavailable:
                        Text(isRU ? "Локальный режим (Personal / ad-hoc подпись)" : "Local Mode (Personal / Ad-hoc Signing)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(isRU ? "Для CloudKit и Sign in with Apple нужен платный Apple Developer Team и профиль подписи." : "Paid Apple Developer Team & provisioning profile required for CloudKit and Sign in with Apple.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let pro = state.ecosystemEntitlement, pro.isCurrentlyValid {
                        Text(isRU ? "★ Подписка MacRay Pro активна (\(pro.plan))" : "★ MacRay Pro Active (\(pro.plan))")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.green)
                    }
                }

                Spacer(minLength: 8)

                if state.appleAuth.isSignedIn {
                    Button(isRU ? "Выйти" : "Sign Out") {
                        state.signOutFromApple()
                    }
                    .buttonStyle(CleanBorderedButtonStyle())
                } else {
                    Button {
                        state.signInWithApple()
                    } label: {
                        Label(isRU ? "Войти с Apple" : "Sign in with Apple", systemImage: "apple.logo")
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                    .disabled(state.appleAuth.authState == .entitlementUnavailable)
                }
            }

            Divider()

            HStack {
                Toggle(isOn: $state.iCloudSyncEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isRU ? "Синхронизация с MacRay Mobile" : "Sync with MacRay Mobile")
                            .font(.system(size: 13.5, weight: .medium))
                        Text(isRU ? "Словарь (LWW), история, тоны и ключи ИИ (кроме Ollama)." : "Dictionary (LWW), history, tones & AI keys (excluding Ollama).")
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
                        Label(isRU ? "Синхронизировать" : "Sync Now", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .buttonStyle(CleanBorderedButtonStyle())
                .disabled(state.isSyncingCloud || !state.iCloudSyncEnabled)
            }
        }
    }
}

// MARK: - 2. Layout Switcher, Micro-Fixes & Shortcuts

struct SwitcherSettingsSection: View {
    @Bindable var state: MacRayAppState
    @State private var isAppRulesExpanded: Bool = false
    @State private var isDictionaryExpanded: Bool = false

    private let layoutLanguages = ["en", "ru", "de", "fr", "es", "uk", "kk", "tr", "pl", "pt", "it"]

    private static let convertPresets: [HotkeyBinding] = [
        .defaultConvertWord,
        HotkeyBinding(keyCode: 61, modifiers: [.rightOptionOnly], keyLabel: ""),
        HotkeyBinding(keyCode: 12, modifiers: [.control, .option], keyLabel: "Q"),
        HotkeyBinding(keyCode: 15, modifiers: [.control, .option], keyLabel: "R"),
    ]

    private static let symbolFixPresets: [HotkeyBinding] = [
        .defaultSymbolFix,
        HotkeyBinding(keyCode: 44, modifiers: [.control, .option], keyLabel: "/"),
        HotkeyBinding(keyCode: 41, modifiers: [.control, .option], keyLabel: ";"),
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
        GlassSectionCard(
            title: state.t("nav.switcher"),
            symbolName: "keyboard",
            accent: .indigo
        ) {
            DescribedPicker(
                title: state.t("setting.switcherMode.title"),
                description: state.t("setting.switcherMode.desc"),
                selection: $state.settings.switcherMode
            ) {
                Text(state.t("mode.liveAutoSwitch")).tag(SwitcherMode.liveAutoSwitch)
                Text(state.t("mode.safeOnDemand")).tag(SwitcherMode.safeOnDemand)
            }

            Divider()

            DescribedPicker(
                title: state.t("setting.primaryLang.title"),
                description: state.t("setting.primaryLang.desc"),
                selection: $state.settings.primaryLanguageCode
            ) {
                ForEach(layoutLanguages, id: \.self) { code in
                    Text(code.uppercased()).tag(code)
                }
            }

            Divider()

            DescribedPicker(
                title: state.t("setting.secondaryLang.title"),
                description: state.t("setting.secondaryLang.desc"),
                selection: $state.settings.secondaryLanguageCode
            ) {
                ForEach(layoutLanguages, id: \.self) { code in
                    Text(code.uppercased()).tag(code)
                }
            }

            Divider()

            DescribedToggle(
                title: state.t("setting.protectCode.title"),
                description: state.t("setting.protectCode.desc"),
                isOn: $state.settings.protectCodeIdentifiers
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.perAppMemory.title"),
                description: state.t("setting.perAppMemory.desc"),
                isOn: $state.settings.perAppLayoutMemoryEnabled
            )
        }

        GlassSectionCard(
            title: state.localizer.languageCode == "ru" ? "Микро-правки текста" : "Text Micro-Fixes",
            symbolName: "wand.and.stars",
            accent: .purple
        ) {
            DescribedToggle(
                title: state.t("setting.stickyShift.title"),
                description: state.t("setting.stickyShift.desc"),
                isOn: $state.settings.stickyShiftCorrectionEnabled
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.postFactum.title"),
                description: state.t("setting.postFactum.desc"),
                isOn: $state.settings.postFactumSymbolFixEnabled
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.caseCycler.title"),
                description: state.t("setting.caseCycler.desc"),
                isOn: $state.settings.caseCyclerEnabled
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.listContinuation.title"),
                description: state.t("setting.listContinuation.desc"),
                isOn: $state.settings.listAutoContinuationEnabled
            )
        }

        GlassSectionCard(
            title: state.localizer.languageCode == "ru" ? "Горячие клавиши раскладки" : "Layout Shortcuts",
            symbolName: "command.square",
            accent: .blue
        ) {
            DescribedShortcutRow(
                title: state.t("setting.hotkey.convert.title"),
                description: state.t("setting.hotkey.convert.desc"),
                binding: $state.settings.convertWordHotkey,
                presets: Self.convertPresets
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.symbolFix.title"),
                description: state.t("setting.hotkey.symbolFix.desc"),
                binding: $state.settings.symbolFixHotkey,
                presets: Self.symbolFixPresets
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.caseCycle.title"),
                description: state.t("setting.hotkey.caseCycle.desc"),
                binding: $state.settings.caseCycleHotkey,
                presets: Self.caseCyclePresets
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.quickAdd.title"),
                description: state.t("setting.hotkey.quickAdd.desc"),
                binding: $state.settings.quickAddDictionaryHotkey,
                presets: Self.quickAddPresets
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.translate.title"),
                description: state.t("setting.hotkey.translate.desc"),
                binding: $state.settings.translateHotkey,
                presets: [
                    .defaultTranslate,
                    HotkeyBinding(keyCode: 17, modifiers: [.control, .option], keyLabel: "T"),
                    HotkeyBinding(keyCode: 16, modifiers: [.control, .option], keyLabel: "Y"),
                ]
            )
        }

        // Cleanly integrated collapsible subsections for Per-App Rules & Personal Dictionary
        GlassSectionCard(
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
                        state.localizer.languageCode == "ru"
                            ? "Настроить исключения автопереключения по приложениям"
                            : "Configure per-application auto-switch exceptions"
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)
                }
            )
            .onChange(of: isAppRulesExpanded) { _, _ in HapticFeedback.light() }
        }

        GlassSectionCard(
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
                        state.localizer.languageCode == "ru"
                            ? "Слова-исключения, которые автопереключение никогда не трогает"
                            : "Protected words that auto-switching will never alter"
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)
                }
            )
            .onChange(of: isDictionaryExpanded) { _, _ in HapticFeedback.light() }
        }
    }
}

// MARK: - 3. Translator, Apple Offline & Multi-Provider AI Cascade (Groq / Gemini / OpenRouter + Backups)

struct TranslatorAndAISection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var expandedProvider: MacRayAIProvider? = nil
    @State private var isBackupProvidersExpanded: Bool = false

    private let sourceLanguages = ["auto", "ru", "en", "th", "de", "fr", "es", "uk", "tr", "ja", "zh-Hans", "ko", "pt", "it", "pl", "ar"]
    private let targetLanguages = ["th", "ru", "en", "de", "fr", "es", "uk", "tr", "ja", "zh-Hans", "ko", "pt", "it", "pl", "ar"]

    private var isRU: Bool {
        state.localizer.languageCode == "ru"
    }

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
                if state.allConfiguredProviders.contains(where: { MacRayAIProvider.backupProviders.contains($0) }) {
                    isBackupProvidersExpanded = true
                }
            }
    }

    // MARK: - Smart Cascade & Routing Card

    private var cascadeAndRoutingCard: some View {
        let configuredCount = state.allConfiguredProviders.count
        let cascadeItems = state.configuredCascadeProviders

        return GlassSectionCard(
            title: isRU ? "Каскад ИИ-провайдеров и режим работы" : "AI Provider Cascade & Routing",
            symbolName: "point.3.connected.trianglepath.dotted",
            accent: .blue
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    Text(
                        isRU
                            ? "Связка Groq → Gemini → OpenRouter + резерв автоматически подменяет провайдера при лимитах или сбоях."
                            : "Groq → Gemini → OpenRouter + backups automatically fail over on rate limits, timeouts, or errors."
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    Text(isRU ? "Подключено: \(configuredCount)" : "Connected: \(configuredCount)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(configuredCount > 0 ? Color.green : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill((configuredCount > 0 ? Color.green : Color.secondary).opacity(0.14))
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                DescribedPicker(
                    title: state.t("setting.routingMode.title"),
                    description: isRU
                        ? "В режиме «Авто-каскад» используются подключённые ИИ по приоритету, затем Apple Offline."
                        : "In Auto Cascade, connected AI providers run by priority before falling back to Apple Offline.",
                    selection: routingSelectionBinding
                ) {
                    Text(isRU ? "Авто-каскад (ИИ → Apple Offline)" : "Auto Cascade (AI → Apple Offline)")
                        .tag("auto")
                    ForEach(state.allConfiguredProviders) { provider in
                        Text("\(provider.displayName)").tag("provider:\(provider.rawValue)")
                    }
                    Text(state.t("routing.appleOffline"))
                        .tag("apple_offline")
                }

                Divider()

                DescribedToggle(
                    title: isRU ? "Автопереход на резерв при лимите / сбое" : "Auto-fallback on limit or error",
                    description: isRU
                        ? "При HTTP 429, 413, таймауте или 5xx провайдер уходит на паузу, а запрос идёт в следующий ИИ или Apple Offline."
                        : "On HTTP 429, 413, timeout, or 5xx, puts the provider on cooldown and routes cleanly to the next AI or Apple Offline.",
                    isOn: $state.settings.autoFallbackOnLimit
                )

                Divider()

                // Active Cascade Chain Preview
                VStack(alignment: .leading, spacing: 8) {
                    Text(isRU ? "Активная цепочка каскада:" : "Active cascade chain:")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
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
                                    Capsule()
                                        .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                )
                            }

                            if !cascadeItems.isEmpty {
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
                                Capsule()
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
                            )
                        }
                    }
                }

                if state.allConfiguredProviders.count >= 2 {
                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(isRU ? "Приоритет провайдеров в каскаде:" : "Cascade priority order:")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                        let configuredList = state.allConfiguredProviders
                        ForEach(configuredList) { provider in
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
                                .buttonStyle(CleanIconButtonStyle(diameter: 26))
                                .disabled(orderIdx == 0)
                                .opacity(orderIdx == 0 ? 0.35 : 1.0)

                                Button {
                                    HapticFeedback.light()
                                    state.moveCascadeProvider(provider, direction: 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .buttonStyle(CleanIconButtonStyle(diameter: 26))
                                .disabled(orderIdx >= state.settings.aiCascadeOrder.count - 1)
                                .opacity(orderIdx >= state.settings.aiCascadeOrder.count - 1 ? 0.35 : 1.0)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3 Core Free-Tier Providers (Groq / Gemini / OpenRouter)

    private var freeCoreProvidersCard: some View {
        GlassSectionCard(
            title: isRU ? "Базовые бесплатные ИИ (Groq · Gemini · OpenRouter)" : "Core Free-Tier AI (Groq · Gemini · OpenRouter)",
            symbolName: "sparkles",
            accent: .teal
        ) {
            VStack(spacing: 10) {
                ForEach(Array(MacRayAIProvider.freeProviders.enumerated()), id: \.element.id) { idx, provider in
                    if idx > 0 { Divider() }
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
        }
    }

    // MARK: - Optional Backup / Paid & Local Providers

    private var backupProvidersCard: some View {
        GlassSectionCard(
            title: isRU ? "Резервные и локальные провайдеры" : "Backup & Local Providers",
            symbolName: "cpu.fill",
            accent: .indigo
        ) {
            DisclosureGroup(
                isExpanded: $isBackupProvidersExpanded,
                content: {
                    VStack(spacing: 10) {
                        ForEach(Array(MacRayAIProvider.backupProviders.enumerated()), id: \.element.id) { idx, provider in
                            if idx > 0 { Divider() }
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
                    Text(
                        isRU
                            ? "Mistral AI, ChatGPT (OpenAI), DeepSeek и Local Ollama"
                            : "Mistral AI, ChatGPT (OpenAI), DeepSeek & Local Ollama"
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }
            )
            .onChange(of: isBackupProvidersExpanded) { _, _ in HapticFeedback.light() }
        }
    }

    // MARK: - Translator Preferences & Offline Packs

    private var translatorPreferencesCard: some View {
        GlassSectionCard(
            title: state.t("nav.translator"),
            symbolName: "translate",
            accent: .teal
        ) {
            DescribedPicker(
                title: state.t("setting.transSource.title"),
                description: state.t("setting.transSource.desc"),
                selection: $state.settings.translationSourceLanguage
            ) {
                ForEach(sourceLanguages, id: \.self) { code in
                    Text(TranslatorLanguageOption.label(for: code)).tag(code)
                }
            }

            Divider()

            DescribedPicker(
                title: state.t("setting.transTarget.title"),
                description: state.t("setting.transTarget.desc"),
                selection: $state.settings.translationTargetLanguage
            ) {
                ForEach(targetLanguages, id: \.self) { code in
                    Text(TranslatorLanguageOption.label(for: code)).tag(code)
                }
            }

            Divider()

            DescribedToggle(
                title: state.t("setting.translatorAutoGrab.title"),
                description: state.t("setting.translatorAutoGrab.desc"),
                isOn: $state.settings.translatorAutoGrabSelection
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.translatorSpellCheck.title"),
                description: state.t("setting.translatorSpellCheck.desc"),
                isOn: $state.settings.translatorSpellCheckEnabled
            )

            Divider()

            DescribedToggle(
                title: state.t("setting.translatorAutoCorrect.title"),
                description: state.t("setting.translatorAutoCorrect.desc"),
                isOn: $state.settings.translatorAutoCorrectEnabled
            )
            .disabled(!state.settings.translatorSpellCheckEnabled)
            .opacity(state.settings.translatorSpellCheckEnabled ? 1.0 : 0.55)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                DescribedToggle(
                    title: state.t("setting.historyEnabled.title"),
                    description: state.t("setting.historyEnabled.desc"),
                    isOn: $state.settings.translationHistoryEnabled
                )

                if !state.translationHistory.isEmpty {
                    HStack {
                        Text(
                            isRU
                                ? "Сохранено записей: \(state.translationHistory.count)"
                                : "Saved entries: \(state.translationHistory.count)"
                        )
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        Spacer()
                        Button(state.t("translator.clearHistory")) {
                            HapticFeedback.light()
                            state.clearTranslationHistory()
                        }
                        .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                    }
                }
            }

            Divider()

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                Text(
                    state.translationPackStatus == .installed
                        ? (isRU ? "Офлайн-пакет Apple установлен ✓" : "Apple Offline Language Pack Installed ✓")
                        : (isRU ? "Бесплатные офлайн-пакеты доступны в Системных настройках macOS" : "Free offline language packs are available in macOS System Settings")
                )
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: MacRayLayoutMetrics.buttonSpacing)

                Button(state.t("onboarding.perm.openSettings")) {
                    HapticFeedback.light()
                    PermissionsService.openTranslationLanguageSettings()
                }
                .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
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

    private var isRU: Bool { state.localizer.languageCode == "ru" }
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
                ? (isRU ? "Выключен" : "Disabled")
                : (isRU ? "Не настроен" : "Not configured")
        }
        if cooldownSeconds > 0 {
            return isRU ? "Пауза \(cooldownSeconds) с" : "Cooldown \(cooldownSeconds)s"
        }
        if verifyState == .failed {
            return isRU ? "Ошибка ключа / модели" : "Key / model error"
        }
        if verifyState == .verified {
            return isRU ? "Подключён ✓" : "Connected ✓"
        }
        return isRU ? "Ключ сохранён (не проверен)" : "Saved (untested)"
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
                            .buttonStyle(CleanIconButtonStyle(diameter: 30))
                            .help(isRU ? "Вставить ключ из буфера" : "Paste key from clipboard")

                            Button(state.t("setting.geminiKey.save")) {
                                state.saveAPIKey(keyInput, for: provider)
                                keyInput = ""
                            }
                            .buttonStyle(PrimaryPillButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                            .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button {
                                state.testAPIKey(for: provider, pendingInput: keyInput)
                            } label: {
                                HStack(spacing: 5) {
                                    if state.providerKeyTestStatuses[provider] == .testing {
                                        ProgressView().controlSize(.small)
                                    }
                                    Text(state.t("setting.testKey"))
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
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
                                .buttonStyle(CleanIconButtonStyle(tint: .red, diameter: 30))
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
                            .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                            .disabled(state.providerKeyTestStatuses[provider] == .testing)
                        }
                    }

                    if let testStatus = state.providerKeyTestStatuses[provider] {
                        switch testStatus {
                        case .testing:
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(isRU ? "Проверяю провайдер…" : "Testing provider…")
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

                    // Preset model chips + custom model input
                    HStack(spacing: 6) {
                        Text(isRU ? "Модель:" : "Model:")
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
                                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium, design: .monospaced))
                                            .foregroundStyle(selected ? Color.white : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3.5)
                                            .background(
                                                Capsule().fill(selected ? AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme) : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        Toggle(
                            isRU ? "Использовать в авто-каскаде" : "Use in auto cascade",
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
                                    provider == .ollama ? "ollama.com ↗" : (isRU ? "Получить ключ ↗" : "Get key ↗"),
                                    systemImage: "arrow.up.right.square"
                                )
                                .font(.system(size: 12, weight: .medium))
                            }
                            .buttonStyle(.link)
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

// MARK: - 4. Inline Per-App Rules & Personal Dictionary (Integrated into Layout Tab)

struct PerAppRulesInlineContent: View {
    @Bindable var state: MacRayAppState
    @State private var newBundleID: String = ""
    @State private var newAppName: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                state.localizer.languageCode == "ru"
                    ? "Отключайте автопереключение для терминалов, IDE и игр. Поля паролей всегда защищены во всех приложениях."
                    : "Disable Auto-Switch per application (Terminal, Xcode, IDEs, games). Password fields are always protected everywhere."
            )
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineSpacing(2)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                TextField("Bundle ID (e.g. com.jetbrains.intellij)", text: $newBundleID)
                    .font(.system(size: 14))
                    .textFieldStyle(.roundedBorder)
                TextField(state.localizer.languageCode == "ru" ? "Название приложения" : "App Name", text: $newAppName)
                    .font(.system(size: 14))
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
                .buttonStyle(PrimaryPillButtonStyle(minWidth: 100))
            }

            ForEach($state.settings.appRules) { $rule in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.appName).font(.system(size: 14.5, weight: .semibold))
                            Text(rule.bundleIdentifier).font(.system(size: 13, design: .monospaced)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle(state.localizer.languageCode == "ru" ? "Отключить автопереключение" : "Disable Auto-Switch", isOn: $rule.disableAutoSwitch)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 13.5))
                        Button(role: .destructive) {
                            HapticFeedback.light()
                            state.settings.appRules.removeAll { $0.bundleIdentifier == rule.bundleIdentifier }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(CleanIconButtonStyle(tint: .red))
                    }
                }
                .padding(.vertical, 4)
                Divider()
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
                state.localizer.languageCode == "ru"
                    ? "Слова в локальном словаре исключений никогда не изменяются при автопереключении раскладки. Хранятся только локально в dictionary.json."
                    : "Words in your local exceptions dictionary are never altered by Auto-Switch. Stored strictly locally in dictionary.json."
            )
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .lineSpacing(2)

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                TextField(
                    state.localizer.languageCode == "ru" ? "Новое слово-исключение…" : "New exception word…",
                    text: $newWord
                )
                .font(.system(size: 14))
                .textFieldStyle(.roundedBorder)
                .onSubmit(addCurrentWord)

                Button(state.t("common.add"), action: addCurrentWord)
                    .buttonStyle(PrimaryPillButtonStyle(minWidth: 100))
            }

            if state.customDictionaryWords.isEmpty {
                Text(state.localizer.languageCode == "ru"
                     ? "Пока нет пользовательских слов. Нажмите \(state.settings.quickAddDictionaryHotkey.displayString) в любом приложении."
                     : "No custom words yet. Press \(state.settings.quickAddDictionaryHotkey.displayString) in any app to quick-add.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(state.customDictionaryWords, id: \.self) { word in
                        HStack(spacing: 8) {
                            Text(word)
                                .font(.system(size: 14, design: .monospaced))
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
                        .background(
                            colorScheme == .dark ? Color(nsColor: .textBackgroundColor) : Color.white.opacity(0.88),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                colorScheme == .dark ? Color(nsColor: .separatorColor).opacity(0.6) : Color.black.opacity(0.11),
                                lineWidth: 0.75
                            )
                        )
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

// MARK: - 6. Support Developer & Email Feedback (No Phone, No IIN, No IBAN)

struct DonationView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var copiedField: String?

    var body: some View {
        GlassSectionCard(
            title: state.t("donation.title"),
            symbolName: "heart.fill",
            accent: .red
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text(AppDonationConfig.thankYouMessage(for: state.localizer.languageCode))
                    .font(.system(size: 14.5))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                donationRow(
                    label: state.t("donation.developer"),
                    value: "\(AppDonationConfig.developerName) (\(AppDonationConfig.developerNickname))",
                    copyableValue: AppDonationConfig.developerNickname,
                    fieldID: "dev"
                )

                donationRow(
                    label: state.t("donation.kaspiCard"),
                    value: AppDonationConfig.kaspiCardNumber,
                    copyableValue: AppDonationConfig.kaspiCardNumber,
                    fieldID: "kaspi_card"
                )

                Divider()

                Text(state.t("donation.cryptoSection"))
                    .font(.system(size: 15, weight: .semibold))

                ForEach(AppDonationConfig.cryptoAddresses) { crypto in
                    donationRow(
                        label: crypto.networkLabel,
                        value: crypto.address,
                        copyableValue: crypto.address,
                        fieldID: crypto.id
                    )
                }
            }
        }

        GlassSectionCard(
            title: state.t("donation.feedbackTitle"),
            symbolName: "envelope.fill",
            accent: .blue
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text(state.t("donation.feedbackDesc"))
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)

                HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                    Text(AppDonationConfig.feedbackEmail)
                        .font(.system(size: 14.5, weight: .semibold, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(1)

                    Spacer(minLength: MacRayLayoutMetrics.buttonSpacing)

                    Button {
                        state.copyToClipboard(AppDonationConfig.feedbackEmail)
                        copiedField = "email"
                        Task {
                            try? await Task.sleep(nanoseconds: 1_600_000_000)
                            if copiedField == "email" { copiedField = nil }
                        }
                    } label: {
                        Label(
                            copiedField == "email" ? state.t("donation.copied") : state.t("donation.copy"),
                            systemImage: copiedField == "email" ? "checkmark" : "doc.on.doc"
                        )
                        .lineLimit(1)
                    }
                    .buttonStyle(CleanBorderedButtonStyle(tint: copiedField == "email" ? .green : nil, minWidth: 128))

                    if let mailto = AppDonationConfig.feedbackMailtoURL {
                        Button {
                            NSWorkspace.shared.open(mailto)
                        } label: {
                            Label(state.t("donation.writeEmail"), systemImage: "paperplane.fill")
                                .lineLimit(1)
                        }
                        .buttonStyle(PrimaryPillButtonStyle())
                    }
                }
            }
        }
    }

    private func donationRow(label: String, value: String, copyableValue: String, fieldID: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                Text(value)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button {
                state.copyToClipboard(copyableValue)
                copiedField = fieldID
                Task {
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    if copiedField == fieldID {
                        copiedField = nil
                    }
                }
            } label: {
                Label(
                    copiedField == fieldID ? state.t("donation.copied") : state.t("donation.copy"),
                    systemImage: copiedField == fieldID ? "checkmark" : "doc.on.doc"
                )
                .lineLimit(1)
            }
            .buttonStyle(CleanBorderedButtonStyle(tint: copiedField == fieldID ? .green : nil, minWidth: 128))
        }
        .padding(12)
        .background(
            colorScheme == .dark ? Color(nsColor: .textBackgroundColor) : Color.white.opacity(0.88),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color(nsColor: .separatorColor).opacity(0.6) : Color.black.opacity(0.10),
                    lineWidth: 0.75
                )
        )
    }
}
