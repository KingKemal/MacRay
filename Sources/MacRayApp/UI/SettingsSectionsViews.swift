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
                .buttonStyle(PrimaryPillButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
            }
        }

        GlassSectionCard(
            title: state.localizer.languageCode == "ru" ? "Оформление, темы (120 Гц) и язык" : "Appearance, 120Hz Themes & Language",
            symbolName: "paintbrush.pointed.fill",
            accent: .blue
        ) {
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

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 12) {
                    Text(state.localizer.languageCode == "ru" ? "Тема оформления" : "Appearance")
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    Spacer()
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
                            Label(
                                mode.localizedTitle(languageCode: state.localizer.languageCode),
                                systemImage: mode.symbolName
                            )
                            .tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
                Text(
                    state.localizer.languageCode == "ru"
                        ? "Две отдельные темы Liquid Glass (Светлая и Тёмная) или автоматическая подстройка под macOS."
                        : "Two distinct Liquid Glass themes (Light & Dark) or automatic macOS system appearance."
                )
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 3)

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

        GlassSectionCard(
            title: state.localizer.languageCode == "ru" ? "Окно переводчика, инлайн-бар и запуск" : "Translator Window, Inline Bar & Startup",
            symbolName: "macwindow",
            accent: .teal
        ) {
            let isRU = state.localizer.languageCode == "ru"
            DescribedToggle(
                title: state.t("setting.launchAtLogin.title"),
                description: state.t("setting.launchAtLogin.desc"),
                isOn: $state.settings.launchAtLogin
            )

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text(
                    isRU
                        ? "Тяните окно за правый нижний угол или нижнюю кромку для плавного 120 Гц ресайза (двойной клик возвращает компактный размер). Хоткей ⌥⇧T открывает компактный инлайн-бар прямо у выделенного текста."
                        : "Drag the bottom-right corner or bottom edge for smooth 120Hz resizing (double-click resets to compact size). Press ⌥⇧T to show the compact Liquid Glass inline bar right next to your selection."
                )
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                    Button {
                        state.resetWindowSizeToCompact()
                    } label: {
                        Label(isRU ? "Сбросить размер окна" : "Reset Window Size", systemImage: "arrow.down.right.and.arrow.up.left")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))

                    Button {
                        withAnimation(MacRayMotion.panelSpring) {
                            state.showOnboarding = true
                        }
                    } label: {
                        Label(isRU ? "Мастер настройки" : "Setup Wizard", systemImage: "sparkles.rectangle.stack")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
                }
            }
        }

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
    }
}

// MARK: - 1.5. History, Diagnostics, Backup & MacRayCore Ecosystem Sync

struct SyncAndLogsSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var isLogViewerExpanded: Bool = false
    @State private var showErrorsAndWarningsOnly: Bool = false
    @State private var liveLogLines: [String] = []

    private var isRU: Bool { state.localizer.languageCode == "ru" }

    var body: some View {
        GlassSectionCard(
            title: isRU ? "История переводов" : "Translation History",
            symbolName: "clock.arrow.trianglehead.counterclockwise.rotate.90",
            accent: .teal
        ) {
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
        }

        subscriptionAndAccessCard

        ecosystemAccountAndSyncCard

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
                    Label(isRU ? "Папка логов" : "Logs Folder", systemImage: "folder")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))

                Button {
                    state.openErrorLogFile()
                } label: {
                    Label(state.t("diagnostics.openLog"), systemImage: "doc.text.magnifyingglass")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))

                Button {
                    state.copyErrorReportToClipboard()
                } label: {
                    Label(state.t("diagnostics.copyReport"), systemImage: "doc.on.clipboard")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(PrimaryPillButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
            }

            Divider()

            DisclosureGroup(
                isExpanded: $isLogViewerExpanded,
                content: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Picker("", selection: $showErrorsAndWarningsOnly) {
                                Text(isRU ? "Все события" : "All Events").tag(false)
                                Text(isRU ? "Ошибки и сбои" : "Warnings & Errors").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 220)
                            .onChange(of: showErrorsAndWarningsOnly) { _, _ in
                                reloadLiveLogs()
                            }

                            Spacer()

                            Button {
                                HapticFeedback.light()
                                reloadLiveLogs()
                            } label: {
                                Label(isRU ? "Обновить" : "Refresh", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(CleanBorderedButtonStyle(height: 28))

                            Button {
                                Task {
                                    await state.clearErrorLogs()
                                    reloadLiveLogs()
                                }
                            } label: {
                                Label(isRU ? "Очистить" : "Clear", systemImage: "trash")
                            }
                            .buttonStyle(CleanBorderedButtonStyle(tint: .red, height: 28))
                        }
                        .padding(.top, 6)

                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                if liveLogLines.isEmpty {
                                    Text(
                                        showErrorsAndWarningsOnly
                                            ? (isRU ? "Ошибок и предупреждений не зафиксировано ✓" : "No warnings or errors recorded ✓")
                                            : (isRU ? "Записей в логе пока нет." : "No log entries yet.")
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
                    Text(isRU ? "Просмотр и очистка логов прямо в приложении" : "Inspect & clear diagnostic logs in-app")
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
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))

                Button {
                    state.importBackupInteractive()
                } label: {
                    Label(state.t("common.import"), systemImage: "square.and.arrow.down")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
            }
        }

        developerQuickEntryCard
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
        let isRU = state.localizer.languageCode == "ru"
        let entitlement = state.ecosystemEntitlement
        let hasActivePro = entitlement?.isCurrentlyValid == true
        let isCloudActive = state.cloudSyncMode == .cloudKitPrivateDB

        let planTitle: String = {
            if let entitlement, hasActivePro {
                let planLabel: String = {
                    switch entitlement.plan.lowercased() {
                    case "yearly", "annual": return isRU ? "Годовая" : "Yearly"
                    case "monthly": return isRU ? "Месячная" : "Monthly"
                    default: return entitlement.plan.capitalized
                    }
                }()
                return isRU ? "MacRay Pro · \(planLabel)" : "MacRay Pro · \(planLabel)"
            }
            return isRU ? "MacRay macOS · Офлайн + BYOK" : "MacRay macOS · Offline + BYOK"
        }()

        let badgeTitle = hasActivePro ? "PRO" : (isRU ? "Базовый · BYOK" : "Free · BYOK")
        let badgeColor: Color = hasActivePro ? .green : .cyan

        let detailText: String = {
            if let entitlement, hasActivePro {
                if let expiry = entitlement.expirationDate {
                    let fmt = DateFormatter()
                    fmt.dateStyle = .medium
                    fmt.timeStyle = .none
                    let dateStr = fmt.string(from: expiry)
                    return isRU
                        ? "Единая подписка синхронизирована с MacRay Mobile (активна до \(dateStr)). Доступны облачная синхронизация, каскад ИИ и все пресеты."
                        : "Unified subscription synced with MacRay Mobile (active until \(dateStr)). Cloud sync, AI cascade, and presets are active."
                }
                return isRU
                    ? "Единая подписка MacRay Pro синхронизирована с MacRay Mobile. Словарь, история, тоны и ключи ИИ работают на обоих устройствах."
                    : "Unified MacRay Pro subscription is synced with MacRay Mobile across dictionary, history, tones, and AI keys."
            }
            return isRU
                ? "На macOS Apple Offline и ваши API-ключи (Groq, Gemini, OpenRouter и др.) работают свободно. Единая подписка MacRay Pro с iPhone синхронизируется через Apple ID и iCloud."
                : "On macOS, Apple Offline and your own BYOK keys (Groq, Gemini, OpenRouter, etc.) work freely. Sign in with Apple ID to sync a unified MacRay Pro subscription with MacRay Mobile."
        }()

        return GlassSectionCard(
            title: isRU ? "Подписка и статус доступа" : "Subscription & Access Status",
            symbolName: hasActivePro ? "checkmark.seal.fill" : "sparkles",
            accent: badgeColor
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(planTitle)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))

                        Text(
                            isCloudActive
                                ? (isRU ? "Статус экосистемы: CloudKit активен" : "Ecosystem status: CloudKit active")
                                : (isRU ? "Статус экосистемы: локальный режим на Mac" : "Ecosystem status: local mode on Mac")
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
                                    ? (isRU ? "Управление подпиской ↗" : "Manage Subscription ↗")
                                    : (isRU ? "Подробнее о MacRay Pro ↗" : "Learn About MacRay Pro ↗"),
                                systemImage: hasActivePro ? "creditcard" : "safari"
                            )
                            .lineLimit(1)
                        }
                        .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                    }
                }
            }
        }
    }

    private var developerQuickEntryCard: some View {
        let isRU = state.localizer.languageCode == "ru"
        return Button {
            HapticFeedback.light()
            withAnimation(MacRayMotion.selectionSpring) {
                state.selectedSection = .support
            }
        } label: {
            GlassSectionCard(title: nil, symbolName: nil, accent: .cyan) {
                HStack(spacing: 12) {
                    Image("CreatorAvatar")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(Color.cyan.opacity(0.55), lineWidth: 1.25)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isRU ? "О разработчике" : "About Developer")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        Text(isRU ? "KMLD MUSIC LAB · macOS & iOS" : "KMLD MUSIC LAB · macOS & iOS")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }

    private var ecosystemAccountAndSyncCard: some View {
        let isRU = state.localizer.languageCode == "ru"
        let isCloudActive = state.cloudSyncMode == .cloudKitPrivateDB
        return GlassSectionCard(
            title: isRU ? "Экосистема iCloud и Sign in with Apple" : "iCloud Ecosystem & Sign in with Apple",
            symbolName: isCloudActive ? "icloud.fill" : "internaldrive.fill",
            accent: .cyan
        ) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        switch state.appleAuth.authState {
                        case .signedIn(let userID, _, _):
                            Text(isRU ? "Apple ID подключён" : "Apple ID Signed In")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                            Text("ID: \(userID.prefix(10))…")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                        case .signedOut:
                            Text(isRU ? "Войдите через Apple ID" : "Sign in with Apple ID")
                                .font(.system(size: 14.5, weight: .semibold))
                        case .entitlementUnavailable:
                            Text(isRU ? "Локальный режим (Personal подпись)" : "Local Mode (Personal Signing)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.orange)
                        }

                        Text(isCloudActive ? "CloudKit" : (isRU ? "Локально" : "Local"))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isCloudActive ? Color.green : Color.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill((isCloudActive ? Color.green : Color.orange).opacity(0.15)))
                    }

                    if state.appleAuth.authState == .entitlementUnavailable {
                        Text(isRU ? "Для CloudKit и Sign in with Apple требуется платный Apple Developer Team и профиль подписи." : "Paid Apple Developer Team & provisioning profile required for CloudKit and Sign in with Apple.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(isRU ? "Синхронизация словаря, истории, тонов, API-ключей и статуса подписки с MacRay Mobile." : "Sync dictionary, history, tones, API keys & subscription status with MacRay Mobile.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let syncedAt = state.lastEcosystemSyncDate {
                        let fmt = DateFormatter()
                        let _ = { fmt.dateFormat = "HH:mm:ss" }()
                        Text(isRU ? "Последняя проверка: \(fmt.string(from: syncedAt))" : "Last synced: \(fmt.string(from: syncedAt))")
                            .font(.system(size: 11.5))
                            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    }
                }

                Spacer(minLength: 8)

                if state.appleAuth.isSignedIn {
                    Button(isRU ? "Выйти" : "Sign Out") {
                        state.signOutFromApple()
                    }
                    .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                } else {
                    Button {
                        state.signInWithApple()
                    } label: {
                        Label(isRU ? "Войти с Apple" : "Sign in with Apple", systemImage: "apple.logo")
                    }
                    .buttonStyle(PrimaryPillButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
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
                .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
                .disabled(state.isSyncingCloud || !state.iCloudSyncEnabled)
            }
        }
    }
}

// MARK: - 2. Layout Switcher, Micro-Fixes & Shortcuts

struct SwitcherSettingsSection: View {
    @Environment(\.colorScheme) private var colorScheme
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
            DescribedToggle(
                title: state.t("setting.master.title"),
                description: state.t("setting.master.desc"),
                isOn: $state.settings.isMasterEnabled
            )

            Divider()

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
            title: state.localizer.languageCode == "ru" ? "Орфография и микро-правки текста" : "Spellcheck & Text Micro-Fixes",
            symbolName: "wand.and.stars",
            accent: .purple
        ) {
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

        shortcutConflictBannerIfNeeded

        GlassSectionCard(
            title: state.localizer.languageCode == "ru" ? "Команды перевода и всплывающего окна" : "Translation & Popup Commands",
            symbolName: "sparkles.rectangle.stack",
            accent: .indigo
        ) {
            DescribedShortcutRow(
                title: state.t("setting.hotkey.translate.title"),
                description: state.localizer.languageCode == "ru"
                    ? "Открывает главное окно переводчика. Повторное нажатие во время генерации аккуратно отменяет активный запрос."
                    : "Opens the main translator window. Pressing again while generating cleanly cancels the active request.",
                binding: $state.settings.translateHotkey,
                presets: [
                    .defaultTranslate,
                    HotkeyBinding(keyCode: 17, modifiers: [.control, .option], keyLabel: "T"),
                    HotkeyBinding(keyCode: 16, modifiers: [.control, .option], keyLabel: "Y"),
                ],
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "translate")
            )

            Divider()

            DescribedShortcutRow(
                title: state.localizer.languageCode == "ru" ? "Всплывающий инлайн-бар у выделения" : "Inline Popup Bar at Selection",
                description: state.localizer.languageCode == "ru"
                    ? "Открывает Liquid Glass окно рядом с выделением без отбора фокуса (выбор языка, тона, действия, свободная инструкция и Replace ⌘↩)."
                    : "Opens the non-activating Liquid Glass popup near your selection (language, tone, actions, custom prompt, and Replace ⌘↩).",
                binding: $state.settings.inlineBarHotkey,
                presets: [
                    .defaultInlineBar,
                    HotkeyBinding(keyCode: 17, modifiers: [.control, .option, .shift], keyLabel: "T"),
                    HotkeyBinding(keyCode: 14, modifiers: [.option, .shift], keyLabel: "E"),
                ],
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "inlineBar")
            )

            Divider()

            DescribedShortcutRow(
                title: state.localizer.languageCode == "ru" ? "Чтение и обратный перевод" : "Reading & Back-Translation Card",
                description: state.localizer.languageCode == "ru"
                    ? "Открывает карточку просмотра с оригиналом, переводом и автоматической проверкой обратного смысла."
                    : "Opens the reading card showing original text, translation, and automatic back-translation meaning check.",
                binding: $state.settings.inlineReadHotkey,
                presets: [
                    .defaultInlineRead,
                    HotkeyBinding(keyCode: 15, modifiers: [.control, .option], keyLabel: "R"),
                    HotkeyBinding(keyCode: 15, modifiers: [.control, .option, .shift], keyLabel: "R"),
                ],
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "inlineRead")
            )

            Divider()

            DescribedShortcutRow(
                title: state.localizer.languageCode == "ru" ? "Быстрое действие: Грамотнее" : "Quick Action: Fix & Polish",
                description: state.localizer.languageCode == "ru"
                    ? "Открывает инлайн-бар у выделения и сразу запускает ИИ-доработку «Грамотнее»."
                    : "Opens the inline popup at your selection and immediately runs the Fix & Polish AI action.",
                binding: $state.settings.inlineFixHotkey,
                presets: [
                    .defaultInlineFix,
                    HotkeyBinding(keyCode: 3, modifiers: [.control, .option], keyLabel: "F"),
                    HotkeyBinding(keyCode: 3, modifiers: [.control, .option, .shift], keyLabel: "F"),
                ],
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "inlineFix")
            )

            Divider()

            DescribedShortcutRow(
                title: state.localizer.languageCode == "ru" ? "Быстрое действие: Короче" : "Quick Action: Shorter",
                description: state.localizer.languageCode == "ru"
                    ? "Открывает инлайн-бар у выделения и сразу сжимает перевод или текст без потери смысла."
                    : "Opens the inline popup at your selection and immediately makes the text more concise.",
                binding: $state.settings.inlineShorterHotkey,
                presets: [
                    .defaultInlineShorter,
                    HotkeyBinding(keyCode: 1, modifiers: [.control, .option], keyLabel: "S"),
                    HotkeyBinding(keyCode: 1, modifiers: [.control, .option, .shift], keyLabel: "S"),
                ],
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "inlineShorter")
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
                presets: Self.convertPresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "convertWord")
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.symbolFix.title"),
                description: state.t("setting.hotkey.symbolFix.desc"),
                binding: $state.settings.symbolFixHotkey,
                presets: Self.symbolFixPresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "symbolFix")
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.caseCycle.title"),
                description: state.t("setting.hotkey.caseCycle.desc"),
                binding: $state.settings.caseCycleHotkey,
                presets: Self.caseCyclePresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "caseCycle")
            )

            Divider()

            DescribedShortcutRow(
                title: state.t("setting.hotkey.quickAdd.title"),
                description: state.t("setting.hotkey.quickAdd.desc"),
                binding: $state.settings.quickAddDictionaryHotkey,
                presets: Self.quickAddPresets,
                recordLabel: shortcutRecordLabel,
                pressKeysLabel: shortcutPressKeysLabel,
                conflictMessage: shortcutConflictMessage(for: "quickAddDictionary")
            )

            Divider()

            HStack {
                Text(
                    state.localizer.languageCode == "ru"
                        ? "Активный ввод IME (японский, китайский и др.) автоматически защищён от автопереключения."
                        : "Active IME composition (Japanese, Chinese, etc.) is automatically protected from auto-switching."
                )
                .font(.system(size: 12))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))

                Spacer(minLength: 12)

                Button(state.localizer.languageCode == "ru" ? "Сбросить шорткаты" : "Reset Shortcuts") {
                    HapticFeedback.light()
                    state.settings.translateHotkey = .defaultTranslate
                    state.settings.inlineBarHotkey = .defaultInlineBar
                    state.settings.inlineReadHotkey = .defaultInlineRead
                    state.settings.inlineFixHotkey = .defaultInlineFix
                    state.settings.inlineShorterHotkey = .defaultInlineShorter
                    state.settings.convertWordHotkey = .defaultConvertWord
                    state.settings.symbolFixHotkey = .defaultSymbolFix
                    state.settings.caseCycleHotkey = .defaultCaseCycle
                    state.settings.quickAddDictionaryHotkey = .defaultQuickAddDictionary
                    state.persistSettings()
                }
                .buttonStyle(CleanBorderedButtonStyle(height: MacRayLayoutMetrics.settingsButtonHeight))
            }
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

    private var shortcutRecordLabel: String {
        state.localizer.languageCode == "ru" ? "Записать клавиши…" : "Record Shortcut…"
    }

    private var shortcutPressKeysLabel: String {
        state.localizer.languageCode == "ru" ? "Нажмите клавиши… (Esc)" : "Press shortcut… (Esc)"
    }

    @ViewBuilder
    private var shortcutConflictBannerIfNeeded: some View {
        let conflicts = state.settings.duplicateHotkeyConflicts()
        if !conflicts.isEmpty {
            let isRU = state.localizer.languageCode == "ru"
            let summary = conflicts.map { c in
                let names = c.actionIDs.map { shortcutActionTitle(for: $0) }.joined(separator: ", ")
                return "\(c.bindingDisplay): \(names)"
            }.joined(separator: " • ")

            GlassSectionCard(
                title: isRU ? "Обнаружены дублирующиеся комбинации клавиш" : "Duplicate Shortcuts Detected",
                symbolName: "exclamationmark.triangle.fill",
                accent: .orange
            ) {
                Text(
                    isRU
                        ? "Несколько команд назначены на одну комбинацию (\(summary)). Измените один из шорткатов ниже, чтобы команды не перекрывали друг друга."
                        : "Multiple commands share the same shortcut (\(summary)). Rebind one of the highlighted rows below so commands do not collide."
                )
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func shortcutActionTitle(for id: String) -> String {
        let isRU = state.localizer.languageCode == "ru"
        switch id {
        case "translate": return state.t("setting.hotkey.translate.title")
        case "inlineBar": return isRU ? "Инлайн-бар" : "Inline Bar"
        case "inlineRead": return isRU ? "Чтение и обратный перевод" : "Reading & Back-Translation"
        case "inlineFix": return isRU ? "Грамотнее" : "Fix & Polish"
        case "inlineShorter": return isRU ? "Короче" : "Shorter"
        case "convertWord": return state.t("setting.hotkey.convert.title")
        case "symbolFix": return state.t("setting.hotkey.symbolFix.title")
        case "caseCycle": return state.t("setting.hotkey.caseCycle.title")
        case "quickAddDictionary": return state.t("setting.hotkey.quickAdd.title")
        default: return id
        }
    }

    private func shortcutConflictMessage(for actionID: String) -> String? {
        let others = state.settings.conflictingActionIDs(for: actionID)
        guard !others.isEmpty else { return nil }
        let names = others.map { shortcutActionTitle(for: $0) }.joined(separator: ", ")
        return state.localizer.languageCode == "ru"
            ? "Дублируется с: \(names)"
            : "Conflicts with: \(names)"
    }
}

// MARK: - 3. Translator, Apple Offline & Multi-Provider AI Cascade (Groq / Gemini / OpenRouter + Backups)

struct TranslatorAndAISection: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState
    @State private var expandedProvider: MacRayAIProvider? = nil
    @State private var isBackupProvidersExpanded: Bool = false
    @State private var isGlossaryExpanded: Bool = false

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
                await state.refreshAppleIntelligenceStatus()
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
                            let showAIBefore = state.isAppleIntelligenceEnabledInCascade && state.settings.appleIntelligenceCascadePosition == .beforeCloud
                            let showAIAfter = state.isAppleIntelligenceEnabledInCascade && state.settings.appleIntelligenceCascadePosition == .afterCloud

                            if showAIBefore {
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
                                    Capsule()
                                        .fill(Color.purple.opacity(colorScheme == .dark ? 0.20 : 0.12))
                                )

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
                                    Capsule()
                                        .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                )
                            }

                            if !cascadeItems.isEmpty && showAIAfter {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }

                            if showAIAfter {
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
                                    Capsule()
                                        .fill(Color.purple.opacity(colorScheme == .dark ? 0.20 : 0.12))
                                )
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
                                Capsule()
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
                            )
                        }
                    }

                    // On-Device Apple Intelligence Status & Optional Cascade Placement
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(state.isAppleIntelligenceEnabledInCascade ? .purple : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(isRU ? "Apple Intelligence (офлайн ИИ)" : "Apple Intelligence (On-Device AI)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                            Text(
                                state.isAppleIntelligenceAvailable
                                    ? (isRU ? "Бесплатный локальный ИИ без ключей перед/после облачных провайдеров." : "Free on-device AI without API keys before or after cloud providers.")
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
                            .frame(maxWidth: 162)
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
                            withAnimation(MacRayMotion.layoutSpring) {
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
            title: isRU ? "Языки, стиль, память тона и офлайн-пакеты" : "Languages, Style, Tone Memory & Offline Packs",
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

            HStack(alignment: .center, spacing: 10) {
                DescribedToggle(
                    title: isRU ? "Запоминать тон по приложениям" : "Remember tone per app",
                    description: isRU
                        ? "Автоматически подставляет последний выбранный тон для WhatsApp, Telegram, Mail и других программ (запомнено: \(state.settings.perAppTonePreferences.count))."
                        : "Automatically restores the last selected tone for WhatsApp, Telegram, Mail, and other apps (saved: \(state.settings.perAppTonePreferences.count)).",
                    isOn: $state.settings.rememberTonePerApp
                )
                if !state.settings.perAppTonePreferences.isEmpty {
                    Button(isRU ? "Сбросить" : "Reset") {
                        state.clearPerAppTonePreferences()
                    }
                    .buttonStyle(CleanBorderedButtonStyle(height: 28))
                }
            }

            Divider()

            DisclosureGroup(
                isExpanded: $isGlossaryExpanded,
                content: {
                    DictionaryInlineContent(state: state)
                        .padding(.top, 8)
                },
                label: {
                    Label(
                        isRU
                            ? "Личный глоссарий и термины (\(state.customDictionaryWords.count))"
                            : "Personal Glossary & Terms (\(state.customDictionaryWords.count))",
                        systemImage: "book.closed.fill"
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                }
            )
            .onChange(of: isGlossaryExpanded) { _, _ in HapticFeedback.light() }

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
                            .buttonStyle(CleanIconButtonStyle(diameter: MacRayLayoutMetrics.settingsButtonHeight))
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
                                .buttonStyle(CleanIconButtonStyle(tint: .red, diameter: MacRayLayoutMetrics.settingsButtonHeight))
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
                .buttonStyle(PrimaryPillButtonStyle(minWidth: 100, height: MacRayLayoutMetrics.settingsButtonHeight))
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
                        .buttonStyle(CleanIconButtonStyle(tint: .red, diameter: MacRayLayoutMetrics.settingsButtonHeight))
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
                    .buttonStyle(PrimaryPillButtonStyle(minWidth: 100, height: MacRayLayoutMetrics.settingsButtonHeight))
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

// MARK: - 6. About Developer (KMLD MUSIC LAB) — Strictly Clean Public Info

struct AboutCreatorMacView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var state: MacRayAppState

    private var isRU: Bool { state.localizer.languageCode == "ru" }
    private let youtubeURL = URL(string: "https://www.youtube.com/@KMLDMusicLab")
    private let websiteURL = URL(string: "https://kingkemal.github.io/MacRay/")
    private let privacyURL = URL(string: "https://kingkemal.github.io/MacRay/privacy.html")
    private let termsURL = URL(string: "https://kingkemal.github.io/MacRay/terms.html")

    var body: some View {
        // Hero Studio & Creator Identity Card
        GlassSectionCard(title: nil, symbolName: nil, accent: .cyan) {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.cyan.opacity(colorScheme == .dark ? 0.28 : 0.18), Color.clear],
                                center: .center,
                                startRadius: 24,
                                endRadius: 68
                            )
                        )
                        .frame(width: 118, height: 118)

                    Image("CreatorAvatar")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(colorScheme == .dark ? 0.45 : 0.90),
                                            Color.cyan.opacity(0.55)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 2
                                )
                        )
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 10, x: 0, y: 4)
                }

                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Image("MacRayBrandIcon")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 34, height: 34)
                            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.12), radius: 4, x: 0, y: 2)

                        Image("KMLDLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 30)
                            .accessibilityLabel("KMLD MUSIC LAB")
                    }

                    Text("KMLD MUSIC LAB")
                        .font(.system(size: 19, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))

                    Text(isRU ? "Разработчик MacRay · macOS & iOS" : "Creator of MacRay · macOS & iOS")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }

        // Official Links Card (YouTube & Project Website)
        GlassSectionCard(
            title: isRU ? "Официальные каналы" : "Official Links",
            symbolName: "globe",
            accent: .blue
        ) {
            VStack(spacing: 10) {
                if let youtubeURL {
                    externalLinkRow(
                        title: isRU ? "YouTube-канал KMLD MUSIC LAB" : "KMLD MUSIC LAB on YouTube",
                        subtitle: "@KMLDMusicLab",
                        symbolName: "play.rectangle.fill",
                        gradientColors: [Color.red, Color(red: 0.78, green: 0.08, blue: 0.14)],
                        url: youtubeURL
                    )
                }

                Divider()

                if let websiteURL {
                    externalLinkRow(
                        title: isRU ? "Официальный сайт MacRay" : "Official MacRay Website",
                        subtitle: isRU ? "Документация, релизы и описание экосистемы" : "Documentation, releases & ecosystem overview",
                        symbolName: "safari.fill",
                        gradientColors: [.cyan, .blue],
                        url: websiteURL
                    )
                }
            }
        }

        // Local API Keys (BYOK) & Privacy Card
        GlassSectionCard(
            title: isRU ? "Локальные ключи (BYOK) и приватность" : "Local API Keys (BYOK) & Privacy",
            symbolName: "lock.shield.fill",
            accent: .green
        ) {
            Text(
                isRU
                    ? "Ваши API-ключи хранятся в macOS Keychain, а офлайн-перевод Apple и автопереключение раскладки работают полностью локально на вашем Mac без телеметрии, рекламы и наценок на токены."
                    : "Your API keys stay in macOS Keychain, while Apple Offline translation and keyboard layout auto-switching run 100% locally on your Mac with zero telemetry, zero ads, and zero token markup."
            )
            .font(.system(size: 13))
            .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            .lineSpacing(2.5)
            .fixedSize(horizontal: false, vertical: true)
        }

        // Version & Legal Card
        GlassSectionCard(
            title: isRU ? "Версия и правовая информация" : "Version & Legal",
            symbolName: "doc.text.fill",
            accent: .secondary
        ) {
            VStack(spacing: 10) {
                HStack {
                    Label(isRU ? "Версия приложения" : "App Version", systemImage: "app.badge.checkmark")
                        .font(.system(size: 13.5, weight: .medium))
                    Spacer()
                    Text("MacRay v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild)) · macOS arm64")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }

                Divider()

                HStack(spacing: MacRayLayoutMetrics.buttonSpacing) {
                    if let privacyURL {
                        Button {
                            HapticFeedback.light()
                            NSWorkspace.shared.open(privacyURL)
                        } label: {
                            Label(isRU ? "Политика конфиденциальности ↗" : "Privacy Policy ↗", systemImage: "hand.raised.fill")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
                    }

                    if let termsURL {
                        Button {
                            HapticFeedback.light()
                            NSWorkspace.shared.open(termsURL)
                        } label: {
                            Label(isRU ? "Условия использования ↗" : "Terms of Use ↗", systemImage: "doc.plaintext")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
                    }
                }

                HStack(spacing: MacRayLayoutMetrics.buttonSpacing) {
                    Button {
                        HapticFeedback.light()
                        state.openErrorLogFolder()
                    } label: {
                        Label(isRU ? "Папка логов" : "Logs Folder", systemImage: "folder")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))

                    Button {
                        HapticFeedback.light()
                        state.copyErrorReportToClipboard()
                    } label: {
                        Label(isRU ? "Скопировать диагностику" : "Copy Diagnostics", systemImage: "doc.on.clipboard")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .buttonStyle(CleanBorderedButtonStyle(fullWidth: true, height: MacRayLayoutMetrics.settingsButtonHeight))
                }

                Text("© 2026 KMLD MUSIC LAB. All rights reserved.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
            }
        }
    }

    private func externalLinkRow(
        title: String,
        subtitle: String,
        symbolName: String,
        gradientColors: [Color],
        url: URL
    ) -> some View {
        Button {
            HapticFeedback.light()
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbolName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                }

                Spacer()

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
