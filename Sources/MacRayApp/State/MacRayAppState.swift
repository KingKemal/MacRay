import AppKit
import Carbon
import Foundation
import MacRayDesktopKit
import MacRayCore
import Observation
import ServiceManagement
import SwiftUI
import Translation
import UniformTypeIdentifiers
import UserNotifications

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case general
    case translator
    case switcher
    case support

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .general: return "nav.general"
        case .translator: return "nav.translator"
        case .switcher: return "nav.switcher"
        case .support: return "nav.support"
        }
    }

    public var symbolName: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .translator: return "translate"
        case .switcher: return "keyboard"
        case .support: return "heart.fill"
        }
    }

    public var accentColor: Color {
        switch self {
        case .general: return .blue
        case .translator: return .teal
        case .switcher: return .indigo
        case .support: return .red
        }
    }
}

public enum KeyTestStatus: Equatable, Sendable {
    case testing
    case success(String)
    case failure(String)
}

@Observable
@MainActor
public final class MacRayAppState {
    // Settings & navigation (rendered cleanly inside the same anchored NSPopover)
    public var settings: MacRaySettings
    public var selectedSection: SettingsSection = .general
    public var isShowingSettingsInWindow: Bool = false
    public var showOnboarding: Bool
    public var isPopoverContentExpanded: Bool = true

    // Live runtime state
    public var activeLayoutBadge: String = "EN"
    public var activeLayoutName: String = "ABC"
    public var installedLayouts: [KeyboardLayoutInfo] = []
    public var isEventTapRunning: Bool = false
    public var isInSecurePasswordField: Bool = false
    public var permissions: SystemPermissionsStatus = PermissionsService.currentStatus()
    public var lastExternalApplication: NSRunningApplication?

    // Dictionary
    public var customDictionaryWords: [String] = []

    // Two-Column Hola-Style Translator State
    public var translatorSourceText: String = ""
    public var translatorOutputText: String = ""
    public var translatorDetectedSourceCode: String?
    public var translatorEngineSource: TranslationEngineSource = .appleOffline
    public var translatorFallbackShortHint: String?
    public var translatorFallbackDetail: String?
    public var translatorStatusNote: String?
    public var isTranslatingInPopover: Bool = false
    public var isTranslatorPinned: Bool = false
    public var isFloatingPanelDetached: Bool = false
    public var isExpandedReadingMode: Bool = false
    public var isStreamingAI: Bool = false
    public var selectedToneID: String = "neutral"
    public var activeRefinementID: String? = nil
    public var availableTonePresets: [MacRayCore.TonePreset] = MacRayCore.TonePreset.builtInPresets
    public var translationHistory: [TranslationHistoryEntry] = []
    public var translationConfiguration: TranslationSession.Configuration?
    public var translationPackStatus: OfflineTranslationPackStatus = .supportedNeedsSystemDownload

    // Shared Ecosystem Auth, CloudKit Sync & Voice Dictation
    public let voiceService = MacRayDesktopVoiceService()
    public let appleAuth = AppleAuthManager.shared
    public var ecosystemEntitlement: EcosystemSubscriptionEntitlement? = nil
    public var cloudSyncMode: CloudSyncMode = .localFallback
    public var isSyncingCloud: Bool = false
    public var iCloudSyncEnabled: Bool = true

    // Optional AI API Keys (stored strictly in macOS Keychain; unused unless configured)
    public var hasGeminiAPIKey: Bool = false
    public var hasOpenAIAPIKey: Bool = false
    public var geminiKeyTestStatus: KeyTestStatus?
    public var openAIKeyTestStatus: KeyTestStatus?

    // GitHub Releases Auto-Update & 1-Click Self-Updater State
    public var isCheckingUpdates: Bool = false
    public var isDownloadingUpdate: Bool = false
    public var availableRelease: ReleaseInfo?
    public var latestKnownRelease: ReleaseInfo?
    public var selfUpdatePhase: SelfUpdatePhase = .idle
    public var updateStatusText: String?

    public var toastMessage: String?
    public var translationGeneration: UInt64 = 0

    // Services (Actor-isolated)
    public let settingsStore: SettingsStore
    public let dictionaryStore: DictionaryStore
    public let clipboardService: ClipboardService
    public let perAppLayoutService: PerAppLayoutService
    public let translationHistoryStore: TranslationHistoryStore
    public let layoutMapper: KeyboardLayoutMapper
    public let eventTapService: EventTapService
    public let translationRouter: TranslationRouterService
    public let updateService: UpdateService
    public let selfUpdateInstaller: SelfUpdateInstaller
    public let errorLogService: ErrorLogService

    private var workspaceObserver: NSObjectProtocol?
    private var inputSourceObserver: NSObjectProtocol?
    private var permissionPollTask: Task<Void, Never>?
    private var dailyUpdateTimerTask: Task<Void, Never>?
    private var saveDebounceTask: Task<Void, Never>?
    private var activeTranslationTask: Task<Void, Never>?
    private var pendingHistoryCommitTask: Task<Void, Never>?
    private var finalizedHistoryGeneration: UInt64?
    private var lastCompletedSnapshot: (sourceLang: String, targetLang: String, sourceText: String, translatedText: String)?
    private var lastTranslatedSignature: (text: String, source: String, target: String, tone: String, mode: TranslationRoutingMode)?

    public var localizer: MacRayLocalizer {
        MacRayLocalizer(selectedLanguageCode: settings.uiLanguageCode)
    }

    public func t(_ key: String, fallback: String? = nil) -> String {
        localizer.string(key, fallback: fallback)
    }

    public init() {
        let settingsStore = SettingsStore()
        let dictionaryStore = DictionaryStore()
        let clipboardService = ClipboardService()
        let translationHistoryStore = TranslationHistoryStore()
        let layoutMapper = KeyboardLayoutMapper()
        let initialSettings = MacRaySettings()
        let perAppService = PerAppLayoutService(
            rules: initialSettings.appRules,
            perAppMemoryEnabled: initialSettings.perAppLayoutMemoryEnabled
        )
        let translationRouter = TranslationRouterService()
        let updateService = UpdateService()
        let errorLogService = ErrorLogService()
        let eventTap = EventTapService(
            settings: initialSettings,
            clipboardService: clipboardService,
            dictionaryStore: dictionaryStore,
            perAppLayoutService: perAppService,
            layoutMapper: layoutMapper
        )

        self.settingsStore = settingsStore
        self.dictionaryStore = dictionaryStore
        self.clipboardService = clipboardService
        self.perAppLayoutService = perAppService
        self.translationHistoryStore = translationHistoryStore
        self.layoutMapper = layoutMapper
        self.eventTapService = eventTap
        self.translationRouter = translationRouter
        self.updateService = updateService
        self.selfUpdateInstaller = SelfUpdateInstaller()
        self.errorLogService = errorLogService

        self.settings = initialSettings
        HapticFeedback.isEnabled = initialSettings.hapticFeedbackEnabled
        self.showOnboarding = !initialSettings.hasCompletedOnboarding
        self.hasGeminiAPIKey = KeychainStore.loadSecret(account: KeychainStore.geminiAPIKeyAccount) != nil
        self.hasOpenAIAPIKey = KeychainStore.loadSecret(account: KeychainStore.openAIAPIKeyAccount) != nil

        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            self.lastExternalApplication = front
        }

        bootstrap()
    }

    private func bootstrap() {
        refreshSystemLayouts()
        setupWorkspaceAndInputSourceObservers()

        Task { [weak self] in
            guard let self else { return }
            let loadedSettings = await self.settingsStore.load()
            self.settings = loadedSettings
            HapticFeedback.isEnabled = loadedSettings.hapticFeedbackEnabled
            self.showOnboarding = !loadedSettings.hasCompletedOnboarding
            await self.perAppLayoutService.updateConfiguration(
                rules: loadedSettings.appRules,
                perAppMemoryEnabled: loadedSettings.perAppLayoutMemoryEnabled
            )
            await self.eventTapService.updateSettings(loadedSettings)
            await self.eventTapService.refreshLayoutTables(
                primaryLang: loadedSettings.primaryLanguageCode,
                secondaryLang: loadedSettings.secondaryLanguageCode
            )

            self.customDictionaryWords = await self.dictionaryStore.allCustomWords()
            self.translationHistory = await self.translationHistoryStore.allEntries()

            await self.eventTapService.setSecureStateObserver { [weak self] secure in
                await MainActor.run {
                    guard let self else { return }
                    self.isInSecurePasswordField = secure
                    StatusBarPopoverController.shared.refreshStatusItem(from: self)
                }
            }
            await self.eventTapService.setHotkeyHandler { [weak self] action, contextText in
                await self?.handleGlobalHotkey(action: action, contextText: contextText)
            }
            await self.eventTapService.setInProcessTextReplacer { deleteCount, replacement in
                await MainActor.run {
                    MacRayTranslatorNSTextView.replaceInActiveEditor(
                        deleteUTF16Count: deleteCount,
                        replacement: replacement
                    )
                }
            }

            await self.refreshTranslationPackStatus()
            await self.syncEventTapState()
            StatusBarPopoverController.shared.refreshStatusItem(from: self)
            await self.errorLogService.log(
                .info,
                category: "App",
                message: "Started MacRay [macOS Desktop / arm64] v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild)); bundle=\(Bundle.main.bundleIdentifier ?? "com.kingkemal.macray"); accessibility=\(self.permissions.accessibilityGranted); eventTap=\(self.isEventTapRunning)"
            )

            if !loadedSettings.hasCompletedOnboarding {
                self.openQuickTranslator()
            }

            self.startDailyUpdateCheckLoop()
            await self.bootstrapEcosystemSync()
        }

        permissionPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self else { return }
                let updated = PermissionsService.currentStatus()
                if updated != self.permissions || (updated.accessibilityGranted && self.settings.isMasterEnabled && !self.isEventTapRunning) {
                    self.permissions = updated
                    await self.syncEventTapState()
                }
            }
        }
    }

    // MARK: - Settings Persistence & Sync

    public func persistSettings() {
        let snapshot = settings
        HapticFeedback.isEnabled = snapshot.hapticFeedbackEnabled
        StatusBarPopoverController.shared.refreshStatusItem(from: self)
        saveDebounceTask?.cancel()
        saveDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            try? await settingsStore.save(snapshot)
            await perAppLayoutService.updateConfiguration(
                rules: snapshot.appRules,
                perAppMemoryEnabled: snapshot.perAppLayoutMemoryEnabled
            )
            await eventTapService.updateSettings(snapshot)
            await eventTapService.refreshLayoutTables(
                primaryLang: snapshot.primaryLanguageCode,
                secondaryLang: snapshot.secondaryLanguageCode
            )
            await refreshTranslationPackStatus()
            await syncEventTapState()
            syncLaunchAtLogin(enabled: snapshot.launchAtLogin)
        }
    }

    public func syncEventTapState() async {
        let wasRunning = isEventTapRunning
        if settings.isMasterEnabled && permissions.accessibilityGranted {
            isEventTapRunning = await eventTapService.start()
            if !isEventTapRunning {
                await errorLogService.log(.warn, category: "EventTap", message: "Accessibility granted but CGEventTap could not start")
            } else if !wasRunning {
                await errorLogService.log(.info, category: "EventTap", message: "CGEventTap started cleanly")
            }
        } else {
            await eventTapService.stop()
            isEventTapRunning = false
            if wasRunning {
                await errorLogService.log(.info, category: "EventTap", message: "CGEventTap stopped (master=\(settings.isMasterEnabled), accessibility=\(permissions.accessibilityGranted))")
            }
        }
        StatusBarPopoverController.shared.refreshStatusItem(from: self)
    }

    public func recheckOrGrantAccessibility() {
        let current = PermissionsService.currentStatus()
        permissions = current
        if current.accessibilityGranted {
            Task {
                await eventTapService.stop()
                await syncEventTapState()
                showToast(localizer.languageCode == "ru" ? "Универсальный доступ активен ✓" : "Accessibility active ✓")
            }
        } else {
            PermissionsService.promptAccessibilityPermission()
            PermissionsService.openAccessibilitySettings()
        }
    }

    public func completeOnboarding() {
        settings.hasCompletedOnboarding = true
        showOnboarding = false
        persistSettings()
    }

    public func refreshPermissions() {
        permissions = PermissionsService.currentStatus()
        Task { await syncEventTapState() }
    }

    public func refreshSystemLayouts() {
        installedLayouts = layoutMapper.installedKeyboardLayouts()
        if let current = layoutMapper.currentInputSourceInfo() {
            activeLayoutBadge = current.shortBadge
            activeLayoutName = current.localizedName
            StatusBarPopoverController.shared.refreshStatusItem(from: self)
        }
    }

    public func refreshTranslationPackStatus() async {
        translationPackStatus = await translationRouter.languagePairStatus(
            sourceCode: settings.translationSourceLanguage,
            targetCode: settings.translationTargetLanguage
        )
    }

    // MARK: - Optional AI Keys (macOS Keychain + SynchronizableKeychainStore)

    private func mappedOpenAICredentialRef(for preset: OpenAICompatiblePreset) -> ProviderCredentialRef {
        switch preset {
        case .groq: return .groq
        case .openRouter: return .openRouter
        case .ollama, .custom: return .ollama
        }
    }

    public func saveGeminiAPIKey(_ rawKey: String) {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        geminiKeyTestStatus = nil
        if trimmed.isEmpty {
            KeychainStore.deleteSecret(account: KeychainStore.geminiAPIKeyAccount)
            SynchronizableKeychainStore.shared.deleteAPIKey(for: .gemini)
            hasGeminiAPIKey = false
            showToast(localizer.languageCode == "ru" ? "Ключ Gemini удалён" : "Gemini API key removed")
        } else {
            let ok = KeychainStore.saveSecret(trimmed, account: KeychainStore.geminiAPIKeyAccount)
            _ = SynchronizableKeychainStore.shared.saveAPIKey(trimmed, for: .gemini)
            hasGeminiAPIKey = ok
            showToast(ok
                ? (localizer.languageCode == "ru" ? "Ключ Gemini сохранён в Keychain ✓" : "Gemini API key saved in Keychain ✓")
                : (localizer.languageCode == "ru" ? "Не удалось сохранить ключ в Keychain" : "Failed to save key in Keychain")
            )
        }
    }

    public func clearGeminiAPIKey() {
        saveGeminiAPIKey("")
    }

    public func testGeminiAPIKey(pendingInput: String) {
        let candidate = pendingInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyToTest = candidate.isEmpty
            ? (KeychainStore.loadSecret(account: KeychainStore.geminiAPIKeyAccount) ?? "")
            : candidate
        guard !keyToTest.isEmpty else {
            geminiKeyTestStatus = .failure(
                localizer.languageCode == "ru" ? "✗ Введите или сохраните ключ перед проверкой" : "✗ Enter or save an API key first"
            )
            return
        }

        geminiKeyTestStatus = .testing
        let lang = localizer.languageCode
        Task {
            let result = await translationRouter.testGeminiKey(keyToTest)
            switch result {
            case .success(let resp):
                HapticFeedback.medium()
                let okMsg = lang == "ru"
                    ? "✓ Ключ работает (\(resp.modelUsed))"
                    : (lang == "th" ? "✓ คีย์ใช้งานได้ (\(resp.modelUsed))" : "✓ Key works (\(resp.modelUsed))")
                geminiKeyTestStatus = .success(okMsg)
                await errorLogService.log(.info, category: "Translator", message: "Gemini key test succeeded using model \(resp.modelUsed)")
            case .failure(let err):
                let hint = err.localizedDiagnosticHint(languageCode: lang)
                geminiKeyTestStatus = .failure(hint)
                await errorLogService.log(.warn, category: "Translator", message: "Gemini key test failed: \(err.shortCodeLabel) — \(err.serverMessage)")
            }
        }
    }

    public func applyOpenAIPreset(_ preset: OpenAICompatiblePreset) {
        settings.openAIPreset = preset
        settings.openAIBaseURL = preset.defaultBaseURL
        settings.openAIModel = preset.defaultModel
        openAIKeyTestStatus = nil
        persistSettings()
    }

    public func saveOpenAIAPIKey(_ rawKey: String) {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        openAIKeyTestStatus = nil
        let ref = mappedOpenAICredentialRef(for: settings.openAIPreset)
        if trimmed.isEmpty {
            KeychainStore.deleteSecret(account: KeychainStore.openAIAPIKeyAccount)
            if ref.supportsCloudSync {
                SynchronizableKeychainStore.shared.deleteAPIKey(for: ref)
            }
            hasOpenAIAPIKey = false
            showToast(localizer.languageCode == "ru" ? "Ключ OpenAI-провайдера удалён" : "OpenAI-compatible key removed")
        } else {
            let ok = KeychainStore.saveSecret(trimmed, account: KeychainStore.openAIAPIKeyAccount)
            if ref.supportsCloudSync {
                _ = SynchronizableKeychainStore.shared.saveAPIKey(trimmed, for: ref)
            }
            hasOpenAIAPIKey = ok
            showToast(ok
                ? (localizer.languageCode == "ru" ? "Ключ провайдера сохранён в Keychain ✓" : "Provider API key saved in Keychain ✓")
                : (localizer.languageCode == "ru" ? "Не удалось сохранить ключ в Keychain" : "Failed to save key in Keychain")
            )
        }
    }

    public func clearOpenAIAPIKey() {
        saveOpenAIAPIKey("")
    }

    public func testOpenAIProvider(pendingInput: String) {
        let candidate = pendingInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyToTest: String? = candidate.isEmpty
            ? KeychainStore.loadSecret(account: KeychainStore.openAIAPIKeyAccount)
            : candidate
        let preset = settings.openAIPreset
        let baseURL = settings.openAIBaseURL
        let model = settings.openAIModel

        if preset.requiresAPIKey && (keyToTest?.isEmpty ?? true) {
            openAIKeyTestStatus = .failure(
                localizer.languageCode == "ru" ? "✗ Введите или сохраните API-ключ для \(preset.displayName)" : "✗ Enter or save an API key for \(preset.displayName)"
            )
            return
        }

        openAIKeyTestStatus = .testing
        let lang = localizer.languageCode
        Task {
            let result = await translationRouter.testOpenAIProvider(
                preset: preset,
                baseURL: baseURL,
                model: model,
                apiKey: keyToTest
            )
            switch result {
            case .success:
                HapticFeedback.medium()
                let okMsg = lang == "ru"
                    ? "✓ Ключ работает (\(model))"
                    : (lang == "th" ? "✓ ใช้งานได้ (\(model))" : "✓ Key works (\(model))")
                openAIKeyTestStatus = .success(okMsg)
                await errorLogService.log(.info, category: "Translator", message: "\(preset.displayName) key test succeeded using model \(model)")
            case .failure(let err):
                let hint = err.localizedDiagnosticHint(languageCode: lang)
                openAIKeyTestStatus = .failure(hint)
                await errorLogService.log(.warn, category: "Translator", message: "\(preset.displayName) key test failed: \(err.shortCodeLabel) — \(err.serverMessage)")
            }
        }
    }

    // MARK: - Auto-Update via GitHub Releases & 1-Click Self-Updater

    private func startDailyUpdateCheckLoop() {
        dailyUpdateTimerTask?.cancel()
        dailyUpdateTimerTask = Task { [weak self] in
            // Short 10-second delay after launch so startup remains instantaneous
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            while !Task.isCancelled {
                guard let self else { return }
                if self.settings.autoCheckForUpdates {
                    await self.checkForUpdates(manual: false)
                }
                // Check again once every 24 hours
                try? await Task.sleep(nanoseconds: 86_400_000_000_000)
            }
        }
    }

    public func checkForUpdates(manual: Bool) async {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        if manual {
            updateStatusText = t("update.checking")
        }

        let (result, latestRelease) = await updateService.checkForUpdatesDetailed(
            force: manual,
            lastCheckDate: settings.lastUpdateCheckDate
        )
        isCheckingUpdates = false
        if let latestRelease {
            latestKnownRelease = latestRelease
        }

        switch result {
        case .skippedRecentlyChecked:
            return
        case .upToDate(let current):
            settings.lastUpdateCheckDate = Date()
            persistSettings()
            availableRelease = nil
            updateStatusText = localizer.languageCode == "ru"
                ? "Установлена актуальная версия MacRay v\(current) ✓"
                : "You're up to date (MacRay v\(current)) ✓"
            if manual {
                showToast(updateStatusText ?? "")
            }
        case .noReleasesPublished(let current):
            settings.lastUpdateCheckDate = Date()
            persistSettings()
            availableRelease = nil
            if localizer.languageCode == "ru" {
                updateStatusText = "Релизы на GitHub пока не опубликованы (установлена MacRay v\(current)) ✓"
            } else if localizer.languageCode == "th" {
                updateStatusText = "ยังไม่มีเวอร์ชันเผยแพร่บน GitHub (ติดตั้ง MacRay v\(current) แล้ว) ✓"
            } else {
                updateStatusText = "No GitHub releases published yet (installed MacRay v\(current)) ✓"
            }
            if manual {
                showToast(updateStatusText ?? "")
            }
        case .updateAvailable(let release):
            settings.lastUpdateCheckDate = Date()
            availableRelease = release
            latestKnownRelease = release
            updateStatusText = localizer.languageCode == "ru"
                ? "Доступно обновление MacRay v\(release.versionString)"
                : "New version available: MacRay v\(release.versionString)"

            if settings.lastNotifiedUpdateVersion != release.versionString {
                settings.lastNotifiedUpdateVersion = release.versionString
                postNativeUpdateNotification(for: release)
            }
            persistSettings()

            if manual {
                showToast(updateStatusText ?? "")
            }
        case .rateLimited(let retryAfter):
            let formattedTime: String? = retryAfter.map { date in
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm"
                return fmt.string(from: date)
            }
            if manual {
                if let formattedTime {
                    updateStatusText = localizer.languageCode == "ru"
                        ? "Временный лимит GitHub API — повторите после \(formattedTime)"
                        : "GitHub API rate limit active — try again after \(formattedTime)"
                } else {
                    updateStatusText = localizer.languageCode == "ru"
                        ? "Временный лимит GitHub API — повторите позже"
                        : "GitHub API rate limit active — try again later"
                }
                showToast(updateStatusText ?? "")
            } else {
                let untilNote = formattedTime.map { " until \($0)" } ?? ""
                await errorLogService.log(.info, category: "Update", message: "GitHub Releases check deferred by rate-limit backoff\(untilNote)")
            }
        case .failed(let message):
            if manual {
                await errorLogService.log(.warn, category: "Update", message: "Manual update check failed: \(message)")
                updateStatusText = localizer.languageCode == "ru"
                    ? "Не удалось проверить обновления: \(message)"
                    : "Update check failed: \(message)"
                showToast(updateStatusText ?? "")
            } else {
                await errorLogService.log(.info, category: "Update", message: "Automatic update check deferred: \(message)")
            }
        }
    }

    private func postNativeUpdateNotification(for release: ReleaseInfo) {
        let title = localizer.languageCode == "ru"
            ? "Доступно обновление MacRay v\(release.versionString)"
            : "MacRay v\(release.versionString) Available"
        let formattedNotes = UpdateService.formatReleaseNotes(release.releaseNotes)
        let firstLine = formattedNotes
            .components(separatedBy: .newlines)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        let body = firstLine ?? (localizer.languageCode == "ru"
            ? "Откройте Настройки → Основные, чтобы посмотреть изменения и обновиться в один клик."
            : "Open Settings → General to inspect What's New and update in 1 click.")
        let identifier = "com.kingkemal.macray.update.\(release.versionString)"

        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            try? await center.add(request)
        }
    }

    /// Seamless 1-click in-app self-updater: downloads DMG with progress, silently mounts & verifies
    /// Bundle ID, stages `MacRay.app`, spawns detached swap/relaunch helper, and terminates cleanly.
    /// Gracefully falls back to saving & revealing `MacRay.dmg` in Finder if `/Applications` is not writable.
    public func installAvailableUpdateNow() {
        guard !selfUpdatePhase.isBusy,
              let release = availableRelease,
              let assetURL = release.downloadableAssetURL else {
            if let page = availableRelease?.releasePageURL {
                NSWorkspace.shared.open(page)
            }
            return
        }

        HapticFeedback.medium()
        selfUpdatePhase = .downloading(progress: 0.02)
        isDownloadingUpdate = true

        Task { [weak self] in
            guard let self else { return }
            do {
                let targetApp = try await self.selfUpdateInstaller.downloadAndPrepareInstall(
                    from: assetURL,
                    onPhase: { [weak self] phase in
                        await MainActor.run {
                            self?.selfUpdatePhase = phase
                        }
                    }
                )
                await self.errorLogService.log(.info, category: "Update", message: "Prepared 1-click self-update v\(release.versionString) -> \(targetApp.path); restarting app")
                HapticFeedback.medium()
                try? await Task.sleep(nanoseconds: 150_000_000)
                NSApplication.shared.terminate(nil)
            } catch let updateErr as SelfUpdateError {
                self.isDownloadingUpdate = false
                let message = updateErr.localizedDescription
                self.selfUpdatePhase = .failed(message)
                await self.errorLogService.log(.warn, category: "Update", message: "Self-update fallback: \(message)")
                if case let .destinationNotWritable(localDMG, _) = updateErr {
                    let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    let dest = downloadsDir.appendingPathComponent(release.downloadableAssetName ?? "MacRay.dmg")
                    try? FileManager.default.removeItem(at: dest)
                    if (try? FileManager.default.copyItem(at: localDMG, to: dest)) != nil {
                        NSWorkspace.shared.activateFileViewerSelecting([dest])
                        self.showToast(self.localizer.languageCode == "ru" ? "Нет прав на /Applications — MacRay.dmg открыт в Загрузках" : "Could not write to /Applications — revealed MacRay.dmg in Downloads")
                        return
                    }
                }
                self.showToast(message)
                self.downloadAvailableUpdateAsset()
            } catch {
                self.isDownloadingUpdate = false
                let message = error.localizedDescription
                self.selfUpdatePhase = .failed(message)
                await self.errorLogService.log(.error, category: "Update", message: "Self-update failed: \(message)")
                self.showToast(self.localizer.languageCode == "ru" ? "Не удалось автообновить — скачиваю MacRay.dmg в Загрузки" : "Auto-update failed — saving MacRay.dmg to Downloads")
                self.downloadAvailableUpdateAsset()
            }
        }
    }

    public func downloadAvailableUpdateAsset() {
        guard let release = availableRelease,
              let assetURL = release.downloadableAssetURL,
              let filename = release.downloadableAssetName else {
            if let page = availableRelease?.releasePageURL {
                NSWorkspace.shared.open(page)
            }
            return
        }

        isDownloadingUpdate = true
        Task {
            do {
                let savedURL = try await updateService.downloadAssetToDownloads(from: assetURL, suggestedFilename: filename)
                isDownloadingUpdate = false
                await errorLogService.log(.info, category: "Update", message: "Downloaded release asset \(filename) to Downloads")
                NSWorkspace.shared.activateFileViewerSelecting([savedURL])
                showToast(localizer.languageCode == "ru" ? "Скачано в Загрузки: \(filename)" : "Downloaded to Downloads: \(filename)")
            } catch {
                isDownloadingUpdate = false
                await errorLogService.log(.error, category: "Update", message: "Release asset download failed: \(error.localizedDescription)")
                showToast(error.localizedDescription)
                NSWorkspace.shared.open(release.releasePageURL)
            }
        }
    }

    private func syncLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            // Expected in ad-hoc local builds until signed with a persistent certificate.
        }
    }

    // MARK: - Workspace & Input Source Observers

    private func setupWorkspaceAndInputSourceObservers() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleID = app.bundleIdentifier else {
                return
            }
            let context = ActiveAppContext(
                bundleIdentifier: bundleID,
                appName: app.localizedName ?? bundleID
            )
            Task { @MainActor [weak self] in
                guard let self else { return }
                if bundleID != Bundle.main.bundleIdentifier {
                    self.lastExternalApplication = app
                }
                await self.eventTapService.resetTypingBuffer()
                let previousLayout = self.layoutMapper.currentInputSourceInfo()?.id
                if let targetLayout = await self.perAppLayoutService.handleFrontmostAppChanged(
                    to: context,
                    previousLayoutID: previousLayout
                ), self.settings.perAppLayoutMemoryEnabled {
                    _ = self.layoutMapper.selectLayout(byID: targetLayout)
                    self.refreshSystemLayouts()
                }
            }
        }

        inputSourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshSystemLayouts()
                await self.eventTapService.handleExternalInputSourceChanged()
                if let currentID = self.layoutMapper.currentInputSourceInfo()?.id,
                   let frontmost = PerAppLayoutService.queryFrontmostApplication() {
                    await self.perAppLayoutService.recordLayout(currentID, for: frontmost.bundleIdentifier)
                }
            }
        }
    }

    public func shutdown() async {
        permissionPollTask?.cancel()
        dailyUpdateTimerTask?.cancel()
        saveDebounceTask?.cancel()
        activeTranslationTask?.cancel()
        pendingHistoryCommitTask?.cancel()
        await eventTapService.stop()
        StatusBarPopoverController.shared.closePopover()
    }

    // MARK: - Global Hotkey Dispatch

    private func handleGlobalHotkey(action: HotkeyAction, contextText: String) async {
        switch action {
        case .quickAddWordToDictionary:
            await quickAddWord(contextText)
        case .openTranslatorPopover:
            openQuickTranslator(initialText: settings.translatorAutoGrabSelection ? contextText : nil)
        case .convertLastWordOrSelection, .postFactumSymbolFix, .cycleSelectionCase:
            break
        }
    }

    // MARK: - Dictionary Actions

    public func quickAddWord(_ word: String) async {
        let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            showToast(localizer.languageCode == "ru" ? "Нет последнего слова для добавления" : "No recent word to add")
            return
        }
        do {
            let added = try await dictionaryStore.addWord(cleaned)
            customDictionaryWords = await dictionaryStore.allCustomWords()
            if added {
                _ = await CloudSyncEngine.shared.upsertDictionaryEntry(
                    DictionaryEntry(
                        sourceWord: cleaned,
                        translatedWord: cleaned,
                        sourceLanguage: settings.primaryLanguageCode,
                        targetLanguage: settings.secondaryLanguageCode
                    )
                )
                showToast(localizer.languageCode == "ru" ? "Добавлено в словарь: \(cleaned)" : "Added to dictionary: \(cleaned)")
            } else {
                showToast(localizer.languageCode == "ru" ? "Уже в словаре: \(cleaned)" : "Already in dictionary: \(cleaned)")
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func removeDictionaryWord(_ word: String) {
        Task {
            try? await dictionaryStore.removeWord(word)
            customDictionaryWords = await dictionaryStore.allCustomWords()
            let snapshot = await CloudSyncEngine.shared.currentSnapshot()
            for entry in snapshot.activeDictionaryEntries where entry.sourceWord.caseInsensitiveCompare(word) == .orderedSame {
                _ = await CloudSyncEngine.shared.softDeleteDictionaryEntry(id: entry.id)
            }
        }
    }

    // MARK: - Two-Column Hola-Style Translator (Multi-Provider Routing)

    public func openQuickTranslator(initialText: String? = nil) {
        if let initialText {
            let trimmed = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                translatorSourceText = trimmed
            }
        }
        isShowingSettingsInWindow = false
        StatusBarPopoverController.shared.showPopover(state: self)
        if !translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            triggerPopoverTranslation()
        }
    }

    public func toggleTranslatorPin() {
        HapticFeedback.light()
        isTranslatorPinned.toggle()
        StatusBarPopoverController.shared.setPinned(isTranslatorPinned)
    }

    public func toggleFloatingDetached() {
        HapticFeedback.light()
        StatusBarPopoverController.shared.setFloatingDetached(!isFloatingPanelDetached, state: self)
    }

    public func toggleExpandedWindow() {
        HapticFeedback.light()
        StatusBarPopoverController.shared.toggleExpandedWindow(state: self)
    }

    public func toggleVoiceInput() {
        HapticFeedback.medium()
        let groqKey: String? = (settings.openAIPreset == .groq ? KeychainStore.loadSecret(account: KeychainStore.openAIAPIKeyAccount) : nil)
            ?? SynchronizableKeychainStore.shared.loadAPIKey(for: .groq)
        let sourceLang = settings.translationSourceLanguage == "auto"
            ? settings.primaryLanguageCode
            : settings.translationSourceLanguage

        voiceService.toggleRecording(
            languageCode: sourceLang,
            groqAPIKey: groqKey,
            onUpdate: { [weak self] partial in
                self?.translatorSourceText = partial
            },
            onComplete: { [weak self] finalText in
                guard let self else { return }
                self.translatorSourceText = finalText
                self.triggerPopoverTranslation(finalizeHistory: true)
            }
        )
    }

    public func selectTonePreset(_ presetID: String) {
        HapticFeedback.light()
        selectedToneID = presetID
        activeRefinementID = nil
        if !translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            triggerPopoverTranslation(finalizeHistory: true, force: true)
        }
    }

    public func applyRefinementPreset(_ preset: TonePreset) {
        let baseText = translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
            : translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseText.isEmpty else { return }

        HapticFeedback.medium()
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        translationGeneration &+= 1
        let requestGeneration = translationGeneration
        activeRefinementID = preset.id
        isTranslatingInPopover = true

        let routeConfig = buildCurrentTranslationConfig()
        guard let streamSpec = buildStreamingSpec(for: routeConfig) else {
            isTranslatingInPopover = false
            activeRefinementID = nil
            showToast(localizer.languageCode == "ru" ? "Для ИИ-доработки добавьте ключ ИИ в Настройках" : "Add an AI API key in Settings for AI refinements")
            return
        }

        let targetLangName = TranslatorLanguageOption.label(for: settings.translationTargetLanguage)
        let prompt = """
        You are an expert editor. Rewrite the provided text in \(targetLangName) (\(settings.translationTargetLanguage)).
        Instruction: \(preset.systemPrompt)
        Output ONLY the rewritten text cleanly with no commentary or quotes.
        """
        let previousOutput = translatorOutputText

        activeTranslationTask = Task { [weak self] in
            guard let self else { return }
            let eligibility = await self.translationRouter.checkProviderEligibility(
                providerKey: streamSpec.providerKey,
                providerDisplayName: streamSpec.providerDisplayName,
                text: baseText,
                baseURL: streamSpec.baseURL,
                model: streamSpec.model
            )
            guard eligibility.allowed else {
                self.isStreamingAI = false
                self.isTranslatingInPopover = false
                self.activeRefinementID = nil
                self.translatorFallbackShortHint = eligibility.shortHint
                self.translatorFallbackDetail = eligibility.fallbackReason
                let isRU = self.localizer.languageCode == "ru"
                let isTooLarge = eligibility.shortHint?.contains("413") == true
                self.showToast(
                    isTooLarge
                        ? (isRU ? "Текст слишком большой для лимита \(streamSpec.providerDisplayName)" : "Text exceeds \(streamSpec.providerDisplayName) size limit")
                        : (isRU ? "Временный лимит запросов \(streamSpec.providerDisplayName) — попробуйте чуть позже" : "\(streamSpec.providerDisplayName) rate limit active — try again shortly")
                )
                return
            }

            self.isStreamingAI = true
            self.translatorOutputText = ""
            do {
                let req = MacRayAIRequest(
                    provider: streamSpec.provider,
                    apiKey: streamSpec.apiKey,
                    model: streamSpec.model,
                    baseURL: streamSpec.baseURL,
                    systemPrompt: prompt,
                    userText: baseText,
                    timeoutSeconds: 18
                )
                var accumulated = ""
                for try await chunk in await MacRayAIClient.shared.streamText(req) {
                    guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                    accumulated += chunk
                    self.translatorOutputText = accumulated
                    self.translatorEngineSource = streamSpec.engineBadge
                }
                guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                await self.translationRouter.clearProviderCooldown(streamSpec.providerKey)
                self.isStreamingAI = false
                self.activeRefinementID = nil
                await self.handlePopoverTranslationSuccess(
                    sourceText: self.translatorSourceText,
                    translatedText: accumulated.trimmingCharacters(in: .whitespacesAndNewlines),
                    resolvedSource: self.translatorDetectedSourceCode,
                    source: streamSpec.engineBadge,
                    generation: requestGeneration
                )
            } catch {
                guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                self.isStreamingAI = false
                self.isTranslatingInPopover = false
                self.activeRefinementID = nil
                if self.translatorOutputText.isEmpty {
                    self.translatorOutputText = previousOutput
                }
                let parsed = self.parseStreamingError(error, providerDisplayName: streamSpec.providerDisplayName)
                let recorded = await self.translationRouter.recordProviderFailure(
                    providerKey: streamSpec.providerKey,
                    providerDisplayName: streamSpec.providerDisplayName,
                    statusCode: parsed.statusCode,
                    serverMessage: parsed.message,
                    retryAfterSeconds: parsed.retryAfterSeconds
                )
                self.translatorFallbackShortHint = recorded.shortHint
                self.translatorFallbackDetail = recorded.fallbackReason
                let isRU = self.localizer.languageCode == "ru"
                if parsed.statusCode == 413 {
                    self.showToast(isRU ? "Текст слишком большой для лимита \(streamSpec.providerDisplayName)" : "Text exceeds \(streamSpec.providerDisplayName) request size limit")
                } else if parsed.statusCode == 429 {
                    self.showToast(isRU ? "Лимит запросов \(streamSpec.providerDisplayName) — попробуйте чуть позже" : "\(streamSpec.providerDisplayName) rate limit reached — please wait")
                } else {
                    self.showToast(recorded.shortHint)
                }
            }
        }
    }

    public func swapTranslatorLanguages() {
        HapticFeedback.light()
        commitCurrentTranslationToHistory()
        lastCompletedSnapshot = nil

        let swapped = TranslatorLanguageLogic.computeSwap(
            sourceLanguage: settings.translationSourceLanguage,
            targetLanguage: settings.translationTargetLanguage,
            detectedSourceCode: translatorDetectedSourceCode,
            sourceText: translatorSourceText,
            outputText: translatorOutputText
        )

        settings.translationSourceLanguage = swapped.newSourceLanguage
        settings.translationTargetLanguage = swapped.newTargetLanguage
        translatorDetectedSourceCode = swapped.newSourceLanguage
        translatorSourceText = swapped.newSourceText
        translatorOutputText = swapped.newOutputText

        persistSettings()
        if !translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            triggerPopoverTranslation(finalizeHistory: true)
        }
    }

    public func pasteClipboardIntoTranslator() {
        if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !clip.isEmpty {
            HapticFeedback.light()
            lastCompletedSnapshot = nil
            translatorSourceText = clip
            triggerPopoverTranslation(finalizeHistory: true)
        }
    }

    public func clearTranslator() {
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        pendingHistoryCommitTask?.cancel()
        pendingHistoryCommitTask = nil
        finalizedHistoryGeneration = nil
        lastCompletedSnapshot = nil
        lastTranslatedSignature = nil
        translationGeneration &+= 1
        translatorSourceText = ""
        translatorOutputText = ""
        translatorDetectedSourceCode = nil
        translatorFallbackShortHint = nil
        translatorFallbackDetail = nil
        translatorStatusNote = nil
        isTranslatingInPopover = false
    }

    /// Commits the exact completed translation snapshot to local history immediately (never mixes pre/post-swap pairs).
    public func commitCurrentTranslationToHistory() {
        pendingHistoryCommitTask?.cancel()
        pendingHistoryCommitTask = nil
        guard settings.translationHistoryEnabled,
              let snap = lastCompletedSnapshot else {
            return
        }
        let srcText = snap.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let dstText = snap.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !srcText.isEmpty,
              !dstText.isEmpty,
              srcText.caseInsensitiveCompare(dstText) != .orderedSame else {
            return
        }
        Task {
            translationHistory = await translationHistoryStore.record(
                sourceLanguageCode: snap.sourceLang,
                targetLanguageCode: snap.targetLang,
                sourceText: srcText,
                translatedText: dstText
            )
        }
    }

    public func resetAutoSwitchTypingBuffer() {
        Task {
            await eventTapService.resetTypingBuffer()
        }
    }

    private func buildCurrentTranslationConfig() -> TranslationRequestConfig {
        let localGemini = KeychainStore.loadSecret(account: KeychainStore.geminiAPIKeyAccount)
            ?? SynchronizableKeychainStore.shared.loadAPIKey(for: .gemini)
        let syncedRef = mappedOpenAICredentialRef(for: settings.openAIPreset)
        let localOpenAI = KeychainStore.loadSecret(account: KeychainStore.openAIAPIKeyAccount)
            ?? (syncedRef.supportsCloudSync ? SynchronizableKeychainStore.shared.loadAPIKey(for: syncedRef) : nil)
        return TranslationRequestConfig(
            routingMode: settings.translationRoutingMode,
            geminiAPIKey: localGemini,
            openAIPreset: settings.openAIPreset,
            openAIBaseURL: settings.openAIBaseURL,
            openAIModel: settings.openAIModel,
            openAIAPIKey: localOpenAI
        )
    }

    /// Adaptive typing debounce so fast typing never floods cloud AI providers (Groq/Gemini/OpenRouter)
    /// while keeping local Apple Offline translations snappy.
    public func recommendedTypingDebounceNanoseconds(for trimmedText: String) -> UInt64 {
        let routeConfig = buildCurrentTranslationConfig()
        let usesCloudAI: Bool = {
            switch routeConfig.routingMode {
            case .appleOfflineOnly:
                return false
            case .geminiAPI:
                return routeConfig.hasGeminiKey
            case .openAICompatible:
                return routeConfig.canAttemptOpenAIProvider && routeConfig.openAIPreset != .ollama
            case .auto:
                return routeConfig.hasGeminiKey
                    || (routeConfig.hasOpenAIKey && routeConfig.canAttemptOpenAIProvider && routeConfig.openAIPreset != .ollama)
            }
        }()
        if !usesCloudAI {
            return 380_000_000
        }
        return trimmedText.count > 300 ? 1_100_000_000 : 850_000_000
    }

    private func buildStreamingSpec(for config: TranslationRequestConfig) -> (
        provider: ProviderCredentialRef,
        providerKey: String,
        providerDisplayName: String,
        apiKey: String,
        model: String,
        baseURL: String,
        engineBadge: TranslationEngineSource
    )? {
        switch config.routingMode {
        case .appleOfflineOnly:
            return nil
        case .geminiAPI:
            guard let key = config.geminiAPIKey, !key.isEmpty else { return nil }
            return (
                .gemini,
                TranslationRouterService.geminiProviderKey,
                "Gemini",
                key,
                ProviderCredentialRef.gemini.defaultModel,
                ProviderCredentialRef.gemini.defaultBaseURL,
                .geminiAI
            )
        case .openAICompatible:
            guard config.canAttemptOpenAIProvider else { return nil }
            let ref = mappedOpenAICredentialRef(for: config.openAIPreset)
            return (
                ref,
                TranslationRouterService.providerKey(for: config.openAIPreset),
                config.openAIPreset.displayName,
                config.openAIAPIKey ?? "",
                config.openAIModel,
                config.openAIBaseURL,
                .openAICompatible(config.openAIPreset)
            )
        case .auto:
            if config.canAttemptOpenAIProvider {
                let ref = mappedOpenAICredentialRef(for: config.openAIPreset)
                return (
                    ref,
                    TranslationRouterService.providerKey(for: config.openAIPreset),
                    config.openAIPreset.displayName,
                    config.openAIAPIKey ?? "",
                    config.openAIModel,
                    config.openAIBaseURL,
                    .openAICompatible(config.openAIPreset)
                )
            }
            if let key = config.geminiAPIKey, !key.isEmpty {
                return (
                    .gemini,
                    TranslationRouterService.geminiProviderKey,
                    "Gemini",
                    key,
                    ProviderCredentialRef.gemini.defaultModel,
                    ProviderCredentialRef.gemini.defaultBaseURL,
                    .geminiAI
                )
            }
            return nil
        }
    }

    private func parseStreamingError(
        _ error: Error,
        providerDisplayName: String
    ) -> (statusCode: Int?, message: String, retryAfterSeconds: TimeInterval?) {
        if let aiErr = error as? MacRayAIClientError {
            switch aiErr {
            case .httpError(let statusCode, let rawBody):
                let parsedMsg = TranslationProviderError.parseServerErrorMessage(
                    from: Data(rawBody.utf8),
                    statusCode: statusCode
                )
                let retryAfter = TranslationProviderError.parseRetryAfterSeconds(serverMessage: parsedMsg)
                return (statusCode, parsedMsg, retryAfter)
            default:
                return (nil, aiErr.localizedDescription, nil)
            }
        }
        if let providerErr = error as? TranslationProviderError {
            return (providerErr.statusCode, providerErr.serverMessage, providerErr.retryAfterSeconds)
        }
        return (nil, "\(providerDisplayName) error: \(error.localizedDescription)", nil)
    }

    /// Routes translation according to `settings.translationRoutingMode` with smart auto-flip when
    /// target-language text is pasted into a manually locked source slot, monotonic generation guard,
    /// HTTP 413/429 protection, single-attempt deduplication, and calm fallback to Apple Offline.
    public func triggerPopoverTranslation(finalizeHistory: Bool = false, force: Bool = false) {
        let trimmed = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            activeTranslationTask?.cancel()
            activeTranslationTask = nil
            pendingHistoryCommitTask?.cancel()
            pendingHistoryCommitTask = nil
            lastCompletedSnapshot = nil
            lastTranslatedSignature = nil
            translatorOutputText = ""
            translatorDetectedSourceCode = nil
            translatorStatusNote = nil
            isTranslatingInPopover = false
            return
        }

        // Skip redundant re-requests when the exact text + language pair + tone + routing mode already succeeded
        let candidateSignature = (
            text: trimmed,
            source: settings.translationSourceLanguage,
            target: settings.translationTargetLanguage,
            tone: selectedToneID,
            mode: settings.translationRoutingMode
        )
        if !force,
           !isTranslatingInPopover,
           !translatorOutputText.isEmpty,
           let lastSig = lastTranslatedSignature,
           lastSig == candidateSignature {
            if finalizeHistory {
                commitCurrentTranslationToHistory()
            }
            return
        }

        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        pendingHistoryCommitTask?.cancel()
        pendingHistoryCommitTask = nil
        lastCompletedSnapshot = nil
        translationGeneration &+= 1
        let requestGeneration = translationGeneration
        finalizedHistoryGeneration = finalizeHistory ? requestGeneration : nil

        // Smart Auto-Flip: if user pastes/types text clearly in the target language while source is manually locked
        // (e.g. left=Русский, right=ไทย, pasted Thai text), automatically flip left <-> right before translating!
        let autoFlip = TranslatorLanguageLogic.resolveAutoFlipIfTargetLanguagePasted(
            text: trimmed,
            sourceLanguage: settings.translationSourceLanguage,
            targetLanguage: settings.translationTargetLanguage
        )
        if autoFlip.didFlip {
            withAnimation(.snappy(duration: 0.22)) {
                settings.translationSourceLanguage = autoFlip.newSource
                settings.translationTargetLanguage = autoFlip.newTarget
            }
            persistSettings()
            HapticFeedback.light()
        }

        let resolvedSource = settings.translationSourceLanguage == "auto"
            ? TranslationRouterService.detectLanguageCode(
                for: trimmed,
                fallback: settings.translationTargetLanguage == "ru" ? "en" : "ru"
            )
            : settings.translationSourceLanguage
        translatorDetectedSourceCode = resolvedSource

        if resolvedSource == settings.translationTargetLanguage {
            translatorOutputText = trimmed
            translatorEngineSource = .appleOffline
            translatorStatusNote = nil
            isTranslatingInPopover = false
            lastTranslatedSignature = (
                text: trimmed,
                source: settings.translationSourceLanguage,
                target: settings.translationTargetLanguage,
                tone: selectedToneID,
                mode: settings.translationRoutingMode
            )
            return
        }

        isTranslatingInPopover = true
        translatorStatusNote = nil
        translatorFallbackShortHint = nil
        translatorFallbackDetail = nil

        let routeConfig = buildCurrentTranslationConfig()
        let shouldAttemptAI: Bool = {
            switch routeConfig.routingMode {
            case .appleOfflineOnly: return false
            case .geminiAPI: return routeConfig.hasGeminiKey
            case .openAICompatible: return routeConfig.canAttemptOpenAIProvider
            case .auto: return routeConfig.hasGeminiKey || (routeConfig.hasOpenAIKey && routeConfig.canAttemptOpenAIProvider)
            }
        }()

        if shouldAttemptAI {
            let target = settings.translationTargetLanguage
            let tonePrompt = availableTonePresets.first(where: { $0.id == selectedToneID })?.systemPrompt
                ?? "Use natural, accurate everyday language."
            let streamingSpec = buildStreamingSpec(for: routeConfig)

            activeTranslationTask = Task { [weak self] in
                guard let self else { return }
                var attemptedProviders: Set<String> = []
                var primaryFallbackReason: String?
                var primaryShortHint: String?

                if let streamingSpec {
                    attemptedProviders.insert(streamingSpec.providerKey)
                    let eligibility = await self.translationRouter.checkProviderEligibility(
                        providerKey: streamingSpec.providerKey,
                        providerDisplayName: streamingSpec.providerDisplayName,
                        text: trimmed,
                        baseURL: streamingSpec.baseURL,
                        model: streamingSpec.model
                    )

                    if eligibility.allowed {
                        let srcName = TranslatorLanguageOption.label(for: resolvedSource)
                        let dstName = TranslatorLanguageOption.label(for: target)
                        let systemPrompt = """
                        You are MacRay, a precision translator. Translate the user text from \(srcName) (\(resolvedSource)) into \(dstName) (\(target)).
                        Style / tone: \(tonePrompt)
                        Preserve line breaks, formatting, code identifiers, and URLs cleanly. Output ONLY the translated text.
                        """
                        let req = MacRayAIRequest(
                            provider: streamingSpec.provider,
                            apiKey: streamingSpec.apiKey,
                            model: streamingSpec.model,
                            baseURL: streamingSpec.baseURL,
                            systemPrompt: systemPrompt,
                            userText: trimmed,
                            timeoutSeconds: 18
                        )

                        for attempt in 0..<2 {
                            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                            self.isStreamingAI = true
                            var streamedOutput = ""
                            do {
                                for try await chunk in await MacRayAIClient.shared.streamText(req) {
                                    guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                                    streamedOutput += chunk
                                    self.translatorOutputText = streamedOutput
                                    self.translatorEngineSource = streamingSpec.engineBadge
                                }
                                self.isStreamingAI = false
                                let finalClean = streamedOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !finalClean.isEmpty {
                                    guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                                    await self.translationRouter.clearProviderCooldown(streamingSpec.providerKey)
                                    await self.handlePopoverTranslationSuccess(
                                        sourceText: trimmed,
                                        translatedText: finalClean,
                                        resolvedSource: resolvedSource,
                                        source: streamingSpec.engineBadge,
                                        fallbackShortHint: nil,
                                        fallbackDetail: nil,
                                        generation: requestGeneration
                                    )
                                    return
                                }
                                primaryFallbackReason = "\(streamingSpec.providerDisplayName) returned empty response"
                                primaryShortHint = "\(streamingSpec.providerDisplayName) empty"
                                break
                            } catch {
                                self.isStreamingAI = false
                                if Task.isCancelled { return }
                                let parsed = self.parseStreamingError(
                                    error,
                                    providerDisplayName: streamingSpec.providerDisplayName
                                )
                                // Single short cancellable retry for brief HTTP 429 windows (<= 2.5s)
                                if parsed.statusCode == 429,
                                   attempt == 0,
                                   let delay = parsed.retryAfterSeconds,
                                   delay > 0,
                                   delay <= 2.5 {
                                    let clampedDelay = max(0.6, min(delay, 2.5))
                                    try? await Task.sleep(nanoseconds: UInt64(clampedDelay * 1_000_000_000))
                                    continue
                                }
                                let recorded = await self.translationRouter.recordProviderFailure(
                                    providerKey: streamingSpec.providerKey,
                                    providerDisplayName: streamingSpec.providerDisplayName,
                                    statusCode: parsed.statusCode,
                                    serverMessage: parsed.message,
                                    retryAfterSeconds: parsed.retryAfterSeconds
                                )
                                primaryFallbackReason = recorded.fallbackReason
                                primaryShortHint = recorded.shortHint
                                break
                            }
                        }
                    } else {
                        primaryFallbackReason = eligibility.fallbackReason
                        primaryShortHint = eligibility.shortHint
                    }
                }

                // Only try secondary AI providers in `.auto` mode — NEVER double-call the provider that just failed!
                let (aiResult, secondaryReason, secondaryHint) = await self.translationRouter.tryAIProviders(
                    trimmed,
                    sourceCode: resolvedSource,
                    targetCode: target,
                    config: routeConfig,
                    skipProviders: attemptedProviders
                )
                guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                if let aiResult, !aiResult.translatedText.isEmpty {
                    await self.handlePopoverTranslationSuccess(
                        sourceText: trimmed,
                        translatedText: aiResult.translatedText,
                        resolvedSource: resolvedSource,
                        source: aiResult.source,
                        fallbackShortHint: nil,
                        fallbackDetail: nil,
                        generation: requestGeneration
                    )
                } else {
                    let finalReason = [primaryFallbackReason, secondaryReason]
                        .compactMap { $0 }
                        .joined(separator: "; ")
                    let finalHint = primaryShortHint ?? secondaryHint
                    self.translatorFallbackShortHint = finalHint
                    self.translatorFallbackDetail = finalReason.isEmpty ? nil : finalReason
                    if !finalReason.isEmpty {
                        let dedupKey = "\(finalHint ?? "ai-fallback"):\(resolvedSource)->\(target)"
                        if await self.translationRouter.shouldEmitFallbackLog(dedupKey: dedupKey) {
                            await self.errorLogService.log(
                                .warn,
                                category: "Translator",
                                message: "AI provider fallback to Apple Offline (\(resolvedSource)->\(target)): \(finalReason)"
                            )
                        }
                    }
                    self.triggerNativeAppleTranslationSession(sourceCode: resolvedSource, targetCode: target)
                }
            }
            return
        }

        triggerNativeAppleTranslationSession(
            sourceCode: resolvedSource,
            targetCode: settings.translationTargetLanguage
        )
    }

    private func triggerNativeAppleTranslationSession(sourceCode: String, targetCode: String) {
        let sourceLang = Locale.Language(identifier: sourceCode)
        let targetLang = Locale.Language(identifier: targetCode)
        if translationConfiguration?.source == sourceLang && translationConfiguration?.target == targetLang {
            translationConfiguration?.invalidate()
        } else {
            translationConfiguration = TranslationSession.Configuration(source: sourceLang, target: targetLang)
        }
    }

    public func handlePopoverTranslationSuccess(
        sourceText: String,
        translatedText: String,
        resolvedSource: String? = nil,
        source: TranslationEngineSource = .appleOffline,
        fallbackShortHint: String? = nil,
        fallbackDetail: String? = nil,
        generation: UInt64? = nil
    ) async {
        if let generation, generation != translationGeneration { return }
        let src = resolvedSource ?? translatorDetectedSourceCode ?? settings.translationSourceLanguage
        translatorOutputText = translatedText
        translatorEngineSource = source
        if source.isAIProvider {
            translatorFallbackShortHint = nil
            translatorFallbackDetail = nil
        } else if let fallbackShortHint {
            translatorFallbackShortHint = fallbackShortHint
            translatorFallbackDetail = fallbackDetail
        }
        translatorStatusNote = nil
        isTranslatingInPopover = false
        let targetCode = settings.translationTargetLanguage
        let cleanSrc = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDst = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isMeaningfulTranslation = !cleanSrc.isEmpty
            && !cleanDst.isEmpty
            && cleanSrc.caseInsensitiveCompare(cleanDst) != .orderedSame

        if isMeaningfulTranslation {
            lastCompletedSnapshot = (src, targetCode, cleanSrc, cleanDst)
            lastTranslatedSignature = (
                text: cleanSrc,
                source: settings.translationSourceLanguage,
                target: targetCode,
                tone: selectedToneID,
                mode: settings.translationRoutingMode
            )
        } else {
            lastCompletedSnapshot = nil
        }

        if settings.translationHistoryEnabled, isMeaningfulTranslation {
            let recordProvider = mappedCredentialRef(for: source)
            let toneSnapshot = selectedToneID
            let modeSnapshot: TranslationMode = activeRefinementID != nil ? .refine : .standard

            if let generation, finalizedHistoryGeneration == generation {
                finalizedHistoryGeneration = nil
                translationHistory = await translationHistoryStore.record(
                    sourceLanguageCode: src,
                    targetLanguageCode: targetCode,
                    sourceText: cleanSrc,
                    translatedText: cleanDst
                )
                _ = await CloudSyncEngine.shared.appendTranslationRecord(
                    MacRayCore.TranslationRecord(
                        sourceText: cleanSrc,
                        translatedText: cleanDst,
                        sourceLanguage: src,
                        targetLanguage: targetCode,
                        provider: recordProvider,
                        model: settings.openAIModel,
                        toneId: toneSnapshot,
                        mode: modeSnapshot
                    )
                )
            } else {
                // Only record live-typed phrases once the user pauses (2.2s) and merge progressive prefixes
                let capturedGen = translationGeneration
                pendingHistoryCommitTask?.cancel()
                pendingHistoryCommitTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 2_200_000_000)
                    guard !Task.isCancelled, let self, self.translationGeneration == capturedGen else { return }
                    guard self.settings.translationHistoryEnabled, cleanSrc.count >= 2 else { return }
                    self.translationHistory = await self.translationHistoryStore.record(
                        sourceLanguageCode: src,
                        targetLanguageCode: targetCode,
                        sourceText: cleanSrc,
                        translatedText: cleanDst
                    )
                    _ = await CloudSyncEngine.shared.appendTranslationRecord(
                        MacRayCore.TranslationRecord(
                            sourceText: cleanSrc,
                            translatedText: cleanDst,
                            sourceLanguage: src,
                            targetLanguage: targetCode,
                            provider: recordProvider,
                            model: self.settings.openAIModel,
                            toneId: toneSnapshot,
                            mode: modeSnapshot
                        )
                    )
                }
            }
        }
        await refreshTranslationPackStatus()
    }

    public func handlePopoverTranslationFailure(
        sourceText: String,
        errorMessage: String,
        generation: UInt64? = nil
    ) async {
        if let generation, generation != translationGeneration { return }
        let fallback = await translationRouter.translate(
            sourceText,
            sourceCode: settings.translationSourceLanguage,
            targetCode: settings.translationTargetLanguage,
            config: TranslationRequestConfig(routingMode: .appleOfflineOnly)
        )
        if let generation, generation != translationGeneration { return }
        isTranslatingInPopover = false
        if !fallback.translatedText.isEmpty {
            await handlePopoverTranslationSuccess(
                sourceText: sourceText,
                translatedText: fallback.translatedText,
                resolvedSource: fallback.sourceLanguageCode,
                source: fallback.source,
                generation: generation
            )
        } else {
            let statusMsg = fallback.statusMessage ?? errorMessage
            await errorLogService.log(
                .warn,
                category: "Translator",
                message: "Translation failed for \(settings.translationSourceLanguage)->\(settings.translationTargetLanguage): \(statusMsg)"
            )
            translatorStatusNote = localizedTranslationStatus(statusMsg)
        }
    }

    // MARK: - Local Diagnostics & Error Log (Zero Secrets / Zero Typed Text)

    public func openErrorLogFile() {
        Task {
            let url = await errorLogService.ensureLogFileExists()
            NSWorkspace.shared.open(url)
        }
    }

    public func copyErrorReportToClipboard() {
        Task {
            let providerSummary = "\(settings.translationRoutingMode.rawValue) (OpenAI preset: \(settings.openAIPreset.displayName), model: \(settings.openAIModel), keyConfigured: \(hasOpenAIAPIKey))"
            let report = await errorLogService.buildDiagnosticReport(
                appVersion: AppUpdateConfig.currentVersion,
                buildNumber: AppUpdateConfig.currentBuild,
                macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
                accessibilityGranted: permissions.accessibilityGranted,
                eventTapRunning: isEventTapRunning,
                hasGeminiKeyConfigured: hasGeminiAPIKey,
                bundleIdentifier: Bundle.main.bundleIdentifier ?? "com.kingkemal.macray",
                aiProviderSummary: providerSummary
            )
            await clipboardService.copyPlainText(report)
            if localizer.languageCode == "ru" {
                showToast("Отчёт об ошибке скопирован в буфер ✓")
            } else if localizer.languageCode == "th" {
                showToast("คัดลอกรายงานข้อผิดพลาดแล้ว ✓")
            } else {
                showToast("Error report copied to clipboard ✓")
            }
        }
    }

    private func localizedTranslationStatus(_ rawStatus: String) -> String {
        switch rawStatus {
        case "NEEDS_SYSTEM_PACK_DOWNLOAD":
            return t("translator.status.needsPack")
        case "UNSUPPORTED_LANGUAGE_PAIR":
            return t("translator.status.unsupportedPair")
        default:
            return rawStatus
        }
    }

    public func pasteTranslationIntoActiveApp(_ text: String? = nil) {
        let value = (text ?? translatorOutputText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        HapticFeedback.medium()
        commitCurrentTranslationToHistory()

        if !isTranslatorPinned {
            StatusBarPopoverController.shared.closePopover()
        }

        let targetApp = lastExternalApplication
        Task {
            let pasted = await eventTapService.activateAppAndPaste(value, targetApp: targetApp)
            if !pasted {
                await clipboardService.copyPlainText(value)
                showToast(localizer.languageCode == "ru" ? "Скопировано в буфер (выдайте Универсальный доступ для автовставки)" : "Copied to clipboard (grant Accessibility for auto-paste)")
            }
        }
    }

    public func clearTranslationHistory() {
        Task {
            await translationHistoryStore.clearAll()
            translationHistory = []
            _ = await CloudSyncEngine.shared.clearTranslationHistory()
        }
    }

    // MARK: - Ecosystem CloudKit Sync, Apple ID & Entitlement Bridge

    private func mappedCredentialRef(for source: TranslationEngineSource) -> ProviderCredentialRef {
        switch source {
        case .appleOffline: return .appleOffline
        case .geminiAI: return .gemini
        case .openAICompatible(let preset): return mappedOpenAICredentialRef(for: preset)
        }
    }

    public func bootstrapEcosystemSync() async {
        appleAuth.restoreCachedSession()
        await appleAuth.refreshCredentialState()

        if KeychainStore.loadSecret(account: KeychainStore.geminiAPIKeyAccount) == nil,
           let syncedGemini = SynchronizableKeychainStore.shared.loadAPIKey(for: .gemini) {
            _ = KeychainStore.saveSecret(syncedGemini, account: KeychainStore.geminiAPIKeyAccount)
            hasGeminiAPIKey = true
        }
        let openAIRef = mappedOpenAICredentialRef(for: settings.openAIPreset)
        if openAIRef.supportsCloudSync,
           KeychainStore.loadSecret(account: KeychainStore.openAIAPIKeyAccount) == nil,
           let syncedOpenAI = SynchronizableKeychainStore.shared.loadAPIKey(for: openAIRef) {
            _ = KeychainStore.saveSecret(syncedOpenAI, account: KeychainStore.openAIAPIKeyAccount)
            hasOpenAIAPIKey = true
        }

        cloudSyncMode = await CloudSyncEngine.shared.start()
        await syncEcosystemSnapshot()
    }

    public func syncEcosystemNow() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isSyncingCloud = true
            defer { self.isSyncingCloud = false }
            await CloudSyncEngine.shared.fetchNow()
            await self.syncEcosystemSnapshot()
            self.showToast(self.localizer.languageCode == "ru" ? "Синхронизация завершена ✓" : "Ecosystem sync complete ✓")
        }
    }

    public func signInWithApple() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.appleAuth.signIn()
            if let err = self.appleAuth.lastErrorMessage {
                self.showToast(err)
            } else if self.appleAuth.isSignedIn {
                await self.syncEcosystemSnapshot()
            }
        }
    }

    public func signOutFromApple() {
        appleAuth.signOut()
        ecosystemEntitlement = nil
    }

    private func syncEcosystemSnapshot() async {
        let existingLocalWords = await dictionaryStore.allCustomWords()
        let existingLocalEntries = existingLocalWords.map {
            DictionaryEntry(
                sourceWord: $0,
                translatedWord: $0,
                sourceLanguage: settings.primaryLanguageCode,
                targetLanguage: settings.secondaryLanguageCode
            )
        }
        let currentSnap = await CloudSyncEngine.shared.currentSnapshot()
        let existingSet = Set(currentSnap.dictionaryEntries.map { $0.sourceWord.lowercased() })
        let missingEntries = existingLocalEntries.filter { !existingSet.contains($0.sourceWord.lowercased()) }
        if !missingEntries.isEmpty {
            _ = await CloudSyncEngine.shared.mergeDictionaryEntries(missingEntries)
        }

        let updatedSnap = await CloudSyncEngine.shared.currentSnapshot()
        let deletedWordsLower = Set(updatedSnap.dictionaryEntries.filter(\.isDeleted).map { $0.sourceWord.lowercased() })
        let survivingLocalWords = existingLocalWords.filter { !deletedWordsLower.contains($0.lowercased()) }
        let mergedWords = Array(Set(survivingLocalWords).union(updatedSnap.activeDictionaryEntries.map { $0.sourceWord })).sorted()
        if mergedWords != existingLocalWords {
            try? await dictionaryStore.replaceAllCustomWords(mergedWords)
            customDictionaryWords = await dictionaryStore.allCustomWords()
        }

        if settings.translationHistoryEnabled {
            let syncedHistoryEntries = updatedSnap.translationHistory.map {
                TranslationHistoryEntry(
                    id: $0.id,
                    sourceLanguageCode: $0.sourceLanguage,
                    targetLanguageCode: $0.targetLanguage,
                    sourceText: $0.sourceText,
                    translatedText: $0.translatedText,
                    timestamp: $0.createdAt
                )
            }
            if !syncedHistoryEntries.isEmpty {
                translationHistory = await translationHistoryStore.mergeSyncedEntries(syncedHistoryEntries)
            }
        }

        availableTonePresets = updatedSnap.activeTonePresets.isEmpty
            ? MacRayCore.TonePreset.builtInPresets
            : updatedSnap.activeTonePresets
        ecosystemEntitlement = await EntitlementSyncBridge.shared.currentSyncedEntitlement()
    }

    // MARK: - Backup Export / Import (Local JSON)

    public func exportBackupInteractive() {
        Task {
            do {
                let words = await dictionaryStore.allCustomWords()
                let data = try await settingsStore.exportBackup(dictionaryWords: words)
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.json]
                panel.nameFieldStringValue = "MacRay-Backup.json"
                if panel.runModal() == .OK, let url = panel.url {
                    try data.write(to: url, options: .atomic)
                    showToast(localizer.languageCode == "ru" ? "Резервная копия сохранена" : "Backup exported successfully")
                }
            } catch {
                await errorLogService.log(.error, category: "Backup", message: "Export failed: \(error.localizedDescription)")
                showToast(error.localizedDescription)
            }
        }
    }

    public func importBackupInteractive() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task {
            do {
                let data = try Data(contentsOf: url)
                let bundle = try await settingsStore.importBackup(from: data)
                try await dictionaryStore.replaceAllCustomWords(bundle.customDictionaryWords)
                self.settings = bundle.settings
                self.customDictionaryWords = await dictionaryStore.allCustomWords()
                persistSettings()
                showToast(localizer.languageCode == "ru" ? "Резервная копия восстановлена" : "Backup imported successfully")
            } catch {
                await errorLogService.log(.error, category: "Backup", message: "Import failed: \(error.localizedDescription)")
                showToast(error.localizedDescription)
            }
        }
    }

    public func copyToClipboard(_ text: String) {
        Task {
            await clipboardService.copyPlainText(text)
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }
}
