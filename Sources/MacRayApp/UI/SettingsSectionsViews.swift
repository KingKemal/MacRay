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

// MARK: - 3. Translator, Apple Offline, Gemini AI & OpenAI-Compatible Providers

struct TranslatorAndAISection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var geminiKeyInput: String = ""
    @State private var openAIKeyInput: String = ""

    private let sourceLanguages = ["auto", "ru", "en", "th", "de", "fr", "es", "uk", "tr", "ja", "zh-Hans", "ko", "pt", "it", "pl", "ar"]
    private let targetLanguages = ["th", "ru", "en", "de", "fr", "es", "uk", "tr", "ja", "zh-Hans", "ko", "pt", "it", "pl", "ar"]

    var body: some View {
        GlassSectionCard(
            title: state.t("nav.translator"),
            symbolName: "translate",
            accent: .teal
        ) {
            DescribedPicker(
                title: state.t("setting.routingMode.title"),
                description: state.t("setting.routingMode.desc"),
                selection: $state.settings.translationRoutingMode
            ) {
                Text(state.t("routing.auto")).tag(TranslationRoutingMode.auto)
                Text(state.t("routing.appleOffline")).tag(TranslationRoutingMode.appleOfflineOnly)
                Text(state.t("routing.gemini")).tag(TranslationRoutingMode.geminiAPI)
                Text(state.t("routing.openAICompatible")).tag(TranslationRoutingMode.openAICompatible)
            }

            Divider()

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
                            state.localizer.languageCode == "ru"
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
                        ? (state.localizer.languageCode == "ru" ? "Офлайн-пакет Apple установлен ✓" : "Apple Offline Language Pack Installed ✓")
                        : (state.localizer.languageCode == "ru" ? "Бесплатные офлайн-пакеты доступны в Системных настройках macOS" : "Free offline language packs are available in macOS System Settings")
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

        GlassSectionCard(
            title: state.t("setting.geminiKey.sectionTitle"),
            symbolName: "sparkles",
            accent: .blue
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(state.hasGeminiAPIKey ? Color.green : Color.secondary)
                        .frame(width: 9, height: 9)
                    Text(
                        state.hasGeminiAPIKey
                            ? state.t("setting.geminiKey.statusActive")
                            : state.t("setting.geminiKey.statusInactive")
                    )
                    .font(.system(size: 14.5, weight: .medium))
                }

                HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                    SecureField(state.t("setting.geminiKey.placeholder"), text: $geminiKeyInput)
                        .font(.system(size: 14, design: .monospaced))
                        .textFieldStyle(.roundedBorder)

                    Button(state.t("setting.geminiKey.save")) {
                        state.saveGeminiAPIKey(geminiKeyInput)
                        geminiKeyInput = ""
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                    .disabled(geminiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        state.testGeminiAPIKey(pendingInput: geminiKeyInput)
                    } label: {
                        HStack(spacing: 6) {
                            if state.geminiKeyTestStatus == .testing {
                                ProgressView().controlSize(.small)
                            }
                            Text(state.t("setting.testKey"))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(CleanBorderedButtonStyle())
                    .disabled(state.geminiKeyTestStatus == .testing || (!state.hasGeminiAPIKey && geminiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))

                    if state.hasGeminiAPIKey {
                        Button(role: .destructive) {
                            state.clearGeminiAPIKey()
                            geminiKeyInput = ""
                        } label: {
                            Text(state.t("common.remove"))
                                .lineLimit(1)
                        }
                        .buttonStyle(CleanBorderedButtonStyle(tint: .red))
                    }
                }

                if let testStatus = state.geminiKeyTestStatus {
                    keyTestStatusView(testStatus)
                }

                Text(state.t("setting.geminiKey.desc"))
                    .font(.system(size: 13))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        GlassSectionCard(
            title: state.t("setting.openai.sectionTitle"),
            symbolName: "cpu.fill",
            accent: .indigo
        ) {
            VStack(alignment: .leading, spacing: 10) {
                DescribedPicker(
                    title: state.t("setting.openai.presetTitle"),
                    description: state.t("setting.openai.presetDesc"),
                    selection: Binding(
                        get: { state.settings.openAIPreset },
                        set: { state.applyOpenAIPreset($0) }
                    )
                ) {
                    ForEach(OpenAICompatiblePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                    TextField("Base URL", text: $state.settings.openAIBaseURL)
                        .font(.system(size: 13.5, design: .monospaced))
                        .textFieldStyle(.roundedBorder)

                    TextField("Model", text: $state.settings.openAIModel)
                        .font(.system(size: 13.5, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                }

                HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                    SecureField(
                        state.settings.openAIPreset == .ollama
                            ? (state.localizer.languageCode == "ru" ? "API-ключ (не нужен для Local Ollama)" : "API Key (optional for Local Ollama)")
                            : (state.localizer.languageCode == "ru" ? "API-ключ провайдера (хранится в Keychain)" : "Provider API key (stored in Keychain)"),
                        text: $openAIKeyInput
                    )
                    .font(.system(size: 14, design: .monospaced))
                    .textFieldStyle(.roundedBorder)

                    Button(state.t("setting.geminiKey.save")) {
                        state.saveOpenAIAPIKey(openAIKeyInput)
                        openAIKeyInput = ""
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                    .disabled(openAIKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        state.testOpenAIProvider(pendingInput: openAIKeyInput)
                    } label: {
                        HStack(spacing: 6) {
                            if state.openAIKeyTestStatus == .testing {
                                ProgressView().controlSize(.small)
                            }
                            Text(state.t("setting.testKey"))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(CleanBorderedButtonStyle())
                    .disabled(state.openAIKeyTestStatus == .testing || (state.settings.openAIPreset.requiresAPIKey && !state.hasOpenAIAPIKey && openAIKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))

                    if state.hasOpenAIAPIKey {
                        Button(role: .destructive) {
                            state.clearOpenAIAPIKey()
                            openAIKeyInput = ""
                        } label: {
                            Text(state.t("common.remove"))
                                .lineLimit(1)
                        }
                        .buttonStyle(CleanBorderedButtonStyle(tint: .red))
                    }
                }

                if let testStatus = state.openAIKeyTestStatus {
                    keyTestStatusView(testStatus)
                }

                HStack(spacing: 8) {
                    Circle()
                        .fill((state.hasOpenAIAPIKey || state.settings.openAIPreset == .ollama) ? Color.green : Color.secondary)
                        .frame(width: 8, height: 8)
                    Text(
                        state.settings.openAIPreset == .ollama
                            ? (state.localizer.languageCode == "ru" ? "Local Ollama не требует API-ключа" : "Local Ollama works without an API key")
                            : (state.hasOpenAIAPIKey
                                ? (state.localizer.languageCode == "ru" ? "Ключ сохранён в macOS Keychain ✓" : "Key stored in macOS Keychain ✓")
                                : (state.localizer.languageCode == "ru" ? "Ключ не задан — при ошибке используется Apple Offline" : "Not configured — falls back to Apple Offline"))
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func keyTestStatusView(_ status: KeyTestStatus) -> some View {
        switch status {
        case .testing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(state.localizer.languageCode == "ru" ? "Проверяю ключ…" : "Testing API key…")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        case .success(let message):
            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
                .fixedSize(horizontal: false, vertical: true)
        case .failure(let message):
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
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
