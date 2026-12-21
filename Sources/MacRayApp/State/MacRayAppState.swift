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
    case translator
    case switcher
    case shortcuts
    case general
    case syncAndLogs
    case support

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .translator: return "nav.translator"
        case .switcher: return "nav.switcher"
        case .shortcuts: return "nav.shortcuts"
        case .general: return "nav.general"
        case .syncAndLogs: return "nav.syncAndLogs"
        case .support: return "nav.support"
        }
    }

    public var symbolName: String {
        switch self {
        case .translator: return "sparkles"
        case .switcher: return "keyboard"
        case .shortcuts: return "command.square"
        case .general: return "slider.horizontal.3"
        case .syncAndLogs: return "icloud.and.arrow.up"
        case .support: return "person.crop.circle.fill"
        }
    }

    public var accentColor: Color {
        switch self {
        case .translator: return .teal
        case .switcher: return .indigo
        case .shortcuts: return .blue
        case .general: return .blue
        case .syncAndLogs: return .purple
        case .support: return .cyan
        }
    }
}

public enum KeyTestStatus: Equatable, Sendable {
    case testing
    case success(String)
    case failure(String)
}

public enum InlinePopupMode: String, Sendable, Equatable {
    case translateAndAct
    case reading
}

@Observable
@MainActor
public final class MacRayAppState {
    // Settings & navigation (rendered cleanly inside the same anchored NSPopover)
    public var settings: MacRaySettings
    public var selectedSection: SettingsSection = .translator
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
    public var systemIsDarkMode: Bool = MacRayAppState.readSystemIsDarkMode()
    public var isStreamingAI: Bool = false
    public var selectedToneID: String = "neutral"
    public var activeRefinementID: String? = nil
    public var selectedRefinement: MacRayTranslationRefinement? = nil
    public var loadingRefinement: MacRayTranslationRefinement? = nil
    public var completedRefinement: MacRayTranslationRefinement? = nil
    public var refinementErrorMessage: String? = nil
    public var availableTonePresets: [MacRayCore.TonePreset] = MacRayCore.TonePreset.builtInPresets
    public var translationHistory: [TranslationHistoryEntry] = []
    public var translationConfiguration: TranslationSession.Configuration?
    public var translationPackStatus: OfflineTranslationPackStatus = .supportedNeedsSystemDownload
    private var inlineInterceptSequence: UInt64 = 0

    // Shared Ecosystem Auth & CloudKit Sync (macOS uses native system Dictation; no built-in voice recorder)
    public let appleAuth = AppleAuthManager.shared
    public var ecosystemEntitlement: EcosystemSubscriptionEntitlement? = nil
    public var cloudSyncMode: CloudSyncMode = .localFallback
    public var isSyncingCloud: Bool = false
    public var iCloudSyncEnabled: Bool = true
    public var lastEcosystemSyncDate: Date? = nil

    // Multi-Provider AI API Keys & Live Runtime Health (stored strictly in macOS Keychain)
    public var configuredProviderKeys: [MacRayAIProvider: Bool] = [:]
    public var providerCooldownUntil: [MacRayAIProvider: Date] = [:]
    public var providerAuthErrors: Set<MacRayAIProvider> = []
    public var providerKeyTestStatuses: [MacRayAIProvider: KeyTestStatus] = [:]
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
    public var appleIntelligenceStatus: AppleIntelligenceStatus = .unsupportedOS
    public var isAppleIntelligenceAvailable: Bool { appleIntelligenceStatus.isAvailable }
    public var isAppleIntelligenceEnabledInCascade: Bool {
        appleIntelligenceStatus.isAvailable && settings.appleIntelligenceCascadePosition != .disabled
    }
    public var activeSelectionTarget: InlineSelectionReplacer.SelectionTarget?
    public var activeContextAppBundleID: String?
    public var activeContextAppName: String?
    public var isReplacingSelectionInline: Bool = false
    public var inlinePopupMode: InlinePopupMode = .translateAndAct
    public var inlineBackTranslationText: String?
    public var isGeneratingBackTranslation: Bool = false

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
    private var systemThemeObserver: NSObjectProtocol?
    private var permissionPollTask: Task<Void, Never>?
    private var dailyUpdateTimerTask: Task<Void, Never>?
    private var saveDebounceTask: Task<Void, Never>?
    private var activeTranslationTask: Task<Void, Never>?
    private var backTranslationTask: Task<Void, Never>?
    private var pendingHistoryCommitTask: Task<Void, Never>?
    private var cooldownRefreshTask: Task<Void, Never>?
    private var completedRefinementClearTask: Task<Void, Never>?
    private var finalizedHistoryGeneration: UInt64?
    private var autoBackTranslatePending: Bool = false
    private var activeTranslationStartTime: Date?
    private var activeTranslationModelUsed: String?
    private var lastCompletedSnapshot: (sourceLang: String, targetLang: String, sourceText: String, translatedText: String)?
    private var lastTranslatedSignature: (text: String, source: String, target: String, tone: String, mode: TranslationRoutingMode, single: MacRayAIProvider?)?
    private var explicitStyleContrastDraft: String?
    public var suppressNextSourceDebounce: Bool = false

    public var localizer: MacRayLocalizer {
        MacRayLocalizer(selectedLanguageCode: settings.uiLanguageCode)
    }

    public func t(_ key: String, fallback: String? = nil) -> String {
        localizer.string(key, fallback: fallback)
    }

    public func tr(en: String, ru: String, th: String) -> String {
        localizer.tr(en: en, ru: ru, th: th)
    }

    public func setUILanguage(_ code: String) {
        guard settings.uiLanguageCode != code else { return }
        HapticFeedback.light()
        settings.uiLanguageCode = code
        updateStatusText = nil
        StatusBarPopoverController.shared.refreshStatusItem(from: self)
        StatusBarPopoverController.shared.syncSizeForContentMode(state: self, animated: true)
        persistSettings()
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
        self.selectedToneID = initialSettings.selectedTranslationStyle.rawValue
        self.refreshConfiguredProviderKeyFlags(for: initialSettings)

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
            self.selectedToneID = loadedSettings.selectedTranslationStyle.rawValue
            self.refreshConfiguredProviderKeyFlags(for: loadedSettings)
            HapticFeedback.isEnabled = loadedSettings.hapticFeedbackEnabled
            self.systemIsDarkMode = Self.readSystemIsDarkMode()
            StatusBarPopoverController.shared.applyThemeMode(loadedSettings.themeMode, systemIsDark: self.systemIsDarkMode)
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
            await self.refreshAppleIntelligenceStatus()
            await self.syncEventTapState()
            StatusBarPopoverController.shared.refreshStatusItem(from: self)
            await self.errorLogService.log(
                .info,
                category: "App",
                message: "Started MacRay [macOS Desktop / arm64] v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild)); bundle=\(Bundle.main.bundleIdentifier ?? "com.kingkemal.macray"); accessibility=\(self.permissions.accessibilityGranted); eventTap=\(self.isEventTapRunning); appleIntelligence=\(self.appleIntelligenceStatus.rawValue)"
            )
            await self.errorLogService.log(
                .info,
                category: "Theme",
                message: "mode=\(loadedSettings.themeMode.rawValue) effective=\(self.isEffectiveDarkMode ? "dark" : "light") osDark=\(self.systemIsDarkMode) source=startup"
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
                showToast(tr(en: "Accessibility active ✓", ru: "Универсальный доступ активен ✓", th: "เปิดสิทธิ์การช่วยการเข้าถึงแล้ว ✓"))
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

    // MARK: - Multi-Provider AI Keys, Cascade Priority & Live Verification

    private func mappedOpenAICredentialRef(for preset: OpenAICompatiblePreset) -> ProviderCredentialRef {
        switch preset {
        case .groq: return .groq
        case .openRouter: return .openRouter
        case .ollama, .custom: return .ollama
        }
    }

    private func mappedCoreCredentialRef(for provider: MacRayAIProvider) -> ProviderCredentialRef? {
        switch provider {
        case .groq: return .groq
        case .gemini: return .gemini
        case .openRouter: return .openRouter
        case .ollama: return .ollama
        case .mistral, .openAI, .deepSeek, .custom: return nil
        }
    }

    public func refreshConfiguredProviderKeyFlags(for currentSettings: MacRaySettings? = nil) {
        let activeSettings = currentSettings ?? settings
        var flags: [MacRayAIProvider: Bool] = [:]
        for provider in MacRayAIProvider.visibleProviders {
            if !provider.requiresAPIKey {
                flags[provider] = activeSettings.isEnabledInCascade(provider)
            } else {
                let key = KeychainStore.loadProviderKey(
                    for: provider,
                    legacyOpenAIPreset: activeSettings.openAIPreset
                )
                flags[provider] = !(key?.isEmpty ?? true)
            }
        }
        configuredProviderKeys = flags
        hasGeminiAPIKey = flags[.gemini] ?? false
        hasOpenAIAPIKey = (flags[.groq] ?? false)
            || (flags[.openRouter] ?? false)
            || (flags[.mistral] ?? false)
            || (flags[.openAI] ?? false)
            || (flags[.deepSeek] ?? false)
    }

    public func isProviderConfigured(_ provider: MacRayAIProvider) -> Bool {
        if !provider.requiresAPIKey {
            return settings.isEnabledInCascade(provider)
        }
        return configuredProviderKeys[provider] ?? false
    }

    public var allConfiguredProviders: [MacRayAIProvider] {
        settings.aiCascadeOrder.filter { isProviderConfigured($0) }
    }

    public var configuredCascadeProviders: [MacRayAIProvider] {
        settings.aiCascadeOrder.filter { isProviderConfigured($0) && settings.isEnabledInCascade($0) }
    }

    public var hasAnyConfiguredAI: Bool {
        !allConfiguredProviders.isEmpty
    }

    public func isProviderOnCooldown(_ provider: MacRayAIProvider, now: Date = Date()) -> Bool {
        guard let until = providerCooldownUntil[provider] else { return false }
        return until > now
    }

    public func remainingCooldownSeconds(for provider: MacRayAIProvider, now: Date = Date()) -> Int {
        guard let until = providerCooldownUntil[provider], until > now else { return 0 }
        return max(1, Int(ceil(until.timeIntervalSince(now))))
    }

    public func verificationState(for provider: MacRayAIProvider) -> APIKeyVerificationState {
        guard isProviderConfigured(provider) else { return .untested }
        if providerAuthErrors.contains(provider) { return .failed }
        return settings.verificationState(for: provider)
    }

    public func refreshProviderRuntimeSnapshot() async {
        let snap = await translationRouter.runtimeSnapshot()
        providerCooldownUntil = snap.cooldownUntil
        providerAuthErrors = snap.authErrorProviders
        scheduleCooldownRefresh()
    }

    private func scheduleCooldownRefresh() {
        cooldownRefreshTask?.cancel()
        cooldownRefreshTask = nil
        let now = Date()
        guard let earliest = providerCooldownUntil.values.filter({ $0 > now }).min() else { return }
        let delay = max(0.5, earliest.timeIntervalSince(now) + 0.35)
        let delayNs = UInt64(min(delay, 310) * 1_000_000_000)
        cooldownRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNs)
            guard !Task.isCancelled, let self else { return }
            await self.refreshProviderRuntimeSnapshot()
        }
    }

    private func applyVerificationUpdates(_ updates: [MacRayAIProvider: APIKeyVerificationState]) {
        guard !updates.isEmpty else { return }
        var changed = false
        for (provider, state) in updates {
            if settings.aiProviderVerificationStates[provider.rawValue] != state {
                settings.aiProviderVerificationStates[provider.rawValue] = state
                changed = true
            }
        }
        if changed {
            persistSettings()
        }
    }

    public func saveAPIKey(_ rawKey: String, for provider: MacRayAIProvider) {
        let trimmed = KeychainStore.sanitizeKey(rawKey)
        providerKeyTestStatuses[provider] = nil
        if provider == .gemini { geminiKeyTestStatus = nil }
        if provider != .gemini { openAIKeyTestStatus = nil }

        if trimmed.isEmpty {
            KeychainStore.deleteProviderKey(for: provider, legacyOpenAIPreset: settings.openAIPreset)
            if let ref = mappedCoreCredentialRef(for: provider), ref.supportsCloudSync {
                SynchronizableKeychainStore.shared.deleteAPIKey(for: ref)
            }
            settings.aiProviderVerificationStates.removeValue(forKey: provider.rawValue)
            if settings.preferredSingleAIProvider == provider {
                settings.preferredSingleAIProvider = nil
                settings.translationRoutingMode = .auto
            }
            refreshConfiguredProviderKeyFlags()
            persistSettings()
            Task {
                await translationRouter.clearStatus(for: provider)
                await refreshProviderRuntimeSnapshot()
            }
            showToast(tr(
                en: "\(provider.shortPillName) API key removed",
                ru: "Ключ \(provider.shortPillName) удалён",
                th: "ลบคีย์ \(provider.shortPillName) แล้ว"
            ))
        } else {
            let ok = KeychainStore.saveProviderKey(trimmed, for: provider)
            if let ref = mappedCoreCredentialRef(for: provider), ref.supportsCloudSync {
                _ = SynchronizableKeychainStore.shared.saveAPIKey(trimmed, for: ref)
            }
            settings.aiProviderVerificationStates[provider.rawValue] = .untested
            if settings.aiProviderEnabledInCascade[provider.rawValue] == nil {
                settings.aiProviderEnabledInCascade[provider.rawValue] = true
            }
            refreshConfiguredProviderKeyFlags()
            persistSettings()
            Task {
                await translationRouter.clearStatus(for: provider)
                await refreshProviderRuntimeSnapshot()
            }
            showToast(ok
                ? tr(
                    en: "\(provider.shortPillName) API key saved in Keychain ✓",
                    ru: "Ключ \(provider.shortPillName) сохранён в Keychain ✓",
                    th: "บันทึกคีย์ \(provider.shortPillName) ใน Keychain แล้ว ✓"
                )
                : tr(
                    en: "Failed to save key in Keychain",
                    ru: "Не удалось сохранить ключ в Keychain",
                    th: "บันทึกคีย์ลง Keychain ไม่สำเร็จ"
                )
            )
        }
    }

    public func deleteAPIKey(for provider: MacRayAIProvider) {
        saveAPIKey("", for: provider)
    }

    public func setProviderModel(_ model: String, for provider: MacRayAIProvider) {
        let clean = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty || clean == provider.defaultModel {
            settings.aiProviderModels.removeValue(forKey: provider.rawValue)
        } else {
            settings.aiProviderModels[provider.rawValue] = clean
        }
        if provider.mappedOpenAIPreset == settings.openAIPreset {
            settings.openAIModel = settings.modelName(for: provider)
        }
        persistSettings()
    }

    public func setProviderBaseURL(_ baseURL: String, for provider: MacRayAIProvider) {
        let clean = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty || clean == provider.defaultBaseURL {
            settings.aiProviderBaseURLs.removeValue(forKey: provider.rawValue)
        } else {
            settings.aiProviderBaseURLs[provider.rawValue] = clean
        }
        if provider.mappedOpenAIPreset == settings.openAIPreset {
            settings.openAIBaseURL = settings.baseURL(for: provider)
        }
        persistSettings()
    }

    public func setProviderEnabledInCascade(_ enabled: Bool, for provider: MacRayAIProvider) {
        settings.aiProviderEnabledInCascade[provider.rawValue] = enabled
        refreshConfiguredProviderKeyFlags()
        persistSettings()
    }

    public func moveCascadeProvider(_ provider: MacRayAIProvider, direction: Int) {
        var order = MacRaySettings.normalizedCascadeOrder(settings.aiCascadeOrder)
        guard let idx = order.firstIndex(of: provider) else { return }
        let targetIdx = idx + direction
        guard targetIdx >= 0, targetIdx < order.count else { return }
        order.swapAt(idx, targetIdx)
        settings.aiCascadeOrder = order
        persistSettings()
    }

    public func selectRoutingOption(mode: TranslationRoutingMode, singleProvider: MacRayAIProvider?) {
        settings.translationRoutingMode = mode
        settings.preferredSingleAIProvider = singleProvider
        if let singleProvider, let preset = singleProvider.mappedOpenAIPreset {
            settings.openAIPreset = preset
            settings.openAIBaseURL = settings.baseURL(for: singleProvider)
            settings.openAIModel = settings.modelName(for: singleProvider)
        }
        lastTranslatedSignature = nil
        persistSettings()
    }

    public func testAPIKey(for provider: MacRayAIProvider, pendingInput: String = "") {
        let candidate = KeychainStore.sanitizeKey(pendingInput)
        let effectiveKey: String? = candidate.isEmpty
            ? KeychainStore.loadProviderKey(for: provider, legacyOpenAIPreset: settings.openAIPreset)
            : candidate

        if provider.requiresAPIKey && (effectiveKey?.isEmpty ?? true) {
            let msg = tr(
                en: "✗ Enter or save an API key for \(provider.displayName)",
                ru: "✗ Введите или сохраните ключ для \(provider.displayName)",
                th: "✗ กรุณากรอกหรือบันทึก API Key สำหรับ \(provider.displayName)"
            )
            providerKeyTestStatuses[provider] = .failure(msg)
            return
        }

        providerKeyTestStatuses[provider] = .testing
        let lang = localizer.languageCode
        let config = CascadeProviderConfig(
            provider: provider,
            apiKey: effectiveKey,
            model: settings.modelName(for: provider),
            baseURL: settings.baseURL(for: provider),
            enabledInCascade: settings.isEnabledInCascade(provider),
            verificationState: settings.verificationState(for: provider)
        )

        Task { [weak self] in
            guard let self else { return }
            let result = await self.translationRouter.verifyProvider(config, languageCode: lang)
            self.settings.aiProviderVerificationStates[provider.rawValue] = result.verificationState
            if result.isValid, !candidate.isEmpty {
                _ = KeychainStore.saveProviderKey(candidate, for: provider)
                if let ref = self.mappedCoreCredentialRef(for: provider), ref.supportsCloudSync {
                    _ = SynchronizableKeychainStore.shared.saveAPIKey(candidate, for: ref)
                }
                if let verifiedModel = result.modelUsed, !verifiedModel.isEmpty, verifiedModel != config.model {
                    self.settings.aiProviderModels[provider.rawValue] = verifiedModel
                }
                self.refreshConfiguredProviderKeyFlags()
            }
            self.persistSettings()
            await self.refreshProviderRuntimeSnapshot()

            if result.isValid {
                HapticFeedback.medium()
                self.providerKeyTestStatuses[provider] = .success(result.message)
                await self.errorLogService.log(.info, category: "Translator", message: "\(provider.shortPillName) key verified (\(result.modelUsed ?? config.model))")
            } else {
                HapticFeedback.light()
                self.providerKeyTestStatuses[provider] = .failure(result.message)
                await self.errorLogService.log(.warn, category: "Translator", message: "\(provider.shortPillName) key check failed: \(result.message)")
            }
        }
    }

    // Legacy single-slot compatibility wrappers
    public func saveGeminiAPIKey(_ rawKey: String) {
        saveAPIKey(rawKey, for: .gemini)
    }

    public func clearGeminiAPIKey() {
        deleteAPIKey(for: .gemini)
    }

    public func testGeminiAPIKey(pendingInput: String) {
        testAPIKey(for: .gemini, pendingInput: pendingInput)
    }

    public func applyOpenAIPreset(_ preset: OpenAICompatiblePreset) {
        settings.openAIPreset = preset
        settings.openAIBaseURL = preset.defaultBaseURL
        settings.openAIModel = preset.defaultModel
        openAIKeyTestStatus = nil
        persistSettings()
    }

    public func saveOpenAIAPIKey(_ rawKey: String) {
        let target: MacRayAIProvider = {
            switch settings.openAIPreset {
            case .groq: return .groq
            case .openRouter: return .openRouter
            case .ollama: return .ollama
            case .custom: return .custom
            }
        }()
        saveAPIKey(rawKey, for: target)
    }

    public func clearOpenAIAPIKey() {
        saveOpenAIAPIKey("")
    }

    public func testOpenAIProvider(pendingInput: String) {
        let target: MacRayAIProvider = {
            switch settings.openAIPreset {
            case .groq: return .groq
            case .openRouter: return .openRouter
            case .ollama: return .ollama
            case .custom: return .custom
            }
        }()
        testAPIKey(for: target, pendingInput: pendingInput)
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
            updateStatusText = tr(
                en: "You're up to date (MacRay v\(current)) ✓",
                ru: "Установлена актуальная версия MacRay v\(current) ✓",
                th: "เป็นเวอร์ชันล่าสุดแล้ว (MacRay v\(current)) ✓"
            )
            if manual {
                showToast(updateStatusText ?? "")
            }
        case .noReleasesPublished(let current):
            settings.lastUpdateCheckDate = Date()
            persistSettings()
            availableRelease = nil
            updateStatusText = tr(
                en: "No GitHub releases published yet (installed MacRay v\(current)) ✓",
                ru: "Релизы на GitHub пока не опубликованы (установлена MacRay v\(current)) ✓",
                th: "ยังไม่มีเวอร์ชันเผยแพร่บน GitHub (ติดตั้ง MacRay v\(current) แล้ว) ✓"
            )
            if manual {
                showToast(updateStatusText ?? "")
            }
        case .updateAvailable(let release):
            settings.lastUpdateCheckDate = Date()
            availableRelease = release
            latestKnownRelease = release
            updateStatusText = tr(
                en: "New version available: MacRay v\(release.versionString)",
                ru: "Доступно обновление MacRay v\(release.versionString)",
                th: "มีอัปเดตใหม่: MacRay v\(release.versionString)"
            )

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
                    updateStatusText = tr(
                        en: "GitHub API rate limit active — try again after \(formattedTime)",
                        ru: "Временный лимит GitHub API — повторите после \(formattedTime)",
                        th: "ติดจำกัดความถี่ GitHub API — ลองใหม่หลัง \(formattedTime)"
                    )
                } else {
                    updateStatusText = tr(
                        en: "GitHub API rate limit active — try again later",
                        ru: "Временный лимит GitHub API — повторите позже",
                        th: "ติดจำกัดความถี่ GitHub API — ลองใหม่ภายหลัง"
                    )
                }
                showToast(updateStatusText ?? "")
            } else {
                let untilNote = formattedTime.map { " until \($0)" } ?? ""
                await errorLogService.log(.info, category: "Update", message: "GitHub Releases check deferred by rate-limit backoff\(untilNote)")
            }
        case .failed(let message):
            if manual {
                await errorLogService.log(.warn, category: "Update", message: "Manual update check failed: \(message)")
                updateStatusText = tr(
                    en: "Update check failed: \(message)",
                    ru: "Не удалось проверить обновления: \(message)",
                    th: "ตรวจสอบอัปเดตไม่สำเร็จ: \(message)"
                )
                showToast(updateStatusText ?? "")
            } else {
                await errorLogService.log(.info, category: "Update", message: "Automatic update check deferred: \(message)")
            }
        }
    }

    private func postNativeUpdateNotification(for release: ReleaseInfo) {
        let title = tr(
            en: "MacRay v\(release.versionString) Available",
            ru: "Доступно обновление MacRay v\(release.versionString)",
            th: "มีอัปเดต MacRay v\(release.versionString)"
        )
        let formattedNotes = UpdateService.formatReleaseNotes(release.releaseNotes)
        let firstLine = formattedNotes
            .components(separatedBy: .newlines)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        let body = firstLine ?? tr(
            en: "Open Settings → System to inspect What's New and update in 1 click.",
            ru: "Откройте Настройки → Система, чтобы посмотреть изменения и обновиться в один клик.",
            th: "เปิด ตั้งค่า → ระบบ เพื่อดูรายการอัปเดตและติดตั้งในคลิกเดียว"
        )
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
                        self.showToast(self.tr(
                            en: "Could not write to /Applications — revealed MacRay.dmg in Downloads",
                            ru: "Нет прав на /Applications — MacRay.dmg открыт в Загрузках",
                            th: "ไม่สามารถเขียนลง /Applications — เปิด MacRay.dmg ใน Downloads แล้ว"
                        ))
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
                self.showToast(self.tr(
                    en: "Auto-update failed — saving MacRay.dmg to Downloads",
                    ru: "Не удалось автообновить — скачиваю MacRay.dmg в Загрузки",
                    th: "อัปเดตอัตโนมัติไม่สำเร็จ — กำลังบันทึก MacRay.dmg ลง Downloads"
                ))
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
                showToast(tr(
                    en: "Downloaded to Downloads: \(filename)",
                    ru: "Скачано в Загрузки: \(filename)",
                    th: "ดาวน์โหลดลง Downloads แล้ว: \(filename)"
                ))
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

        systemThemeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshSystemThemeFromOS()
            }
        }
    }

    public static func readSystemIsDarkMode() -> Bool {
        if let globalStyle = UserDefaults.standard
            .persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String {
            return globalStyle.caseInsensitiveCompare("Dark") == .orderedSame
        }
        return false
    }

    public func refreshSystemThemeFromOS() {
        let osIsDark = Self.readSystemIsDarkMode()
        let previousEffective = isEffectiveDarkMode
        let start = Date()
        if systemIsDarkMode != osIsDark {
            withAnimation(MacRayMotion.themeFade) {
                systemIsDarkMode = osIsDark
            }
        }
        StatusBarPopoverController.shared.applyThemeMode(settings.themeMode, systemIsDark: osIsDark, animated: true)
        let newEffective = isEffectiveDarkMode
        if previousEffective != newEffective {
            let durationMs = Int(round(Date().timeIntervalSince(start) * 1000))
            let modeRaw = settings.themeMode.rawValue
            Task {
                await self.errorLogService.log(
                    .info,
                    category: "Theme",
                    message: "mode=\(modeRaw) effective=\(newEffective ? "dark" : "light") osDark=\(osIsDark) source=os durationMs=\(durationMs)"
                )
            }
        }
    }

    public func shutdown() async {
        if let systemThemeObserver {
            DistributedNotificationCenter.default().removeObserver(systemThemeObserver)
            self.systemThemeObserver = nil
        }
        permissionPollTask?.cancel()
        dailyUpdateTimerTask?.cancel()
        saveDebounceTask?.cancel()
        activeTranslationTask?.cancel()
        backTranslationTask?.cancel()
        pendingHistoryCommitTask?.cancel()
        await eventTapService.stop()
        InlineSelectionBarController.shared.dismiss()
        StatusBarPopoverController.shared.closePopover()
    }

    // MARK: - Global Hotkey Dispatch

    public var isAnyTranslationRequestActive: Bool {
        isTranslatingInPopover
            || isStreamingAI
            || loadingRefinement != nil
            || activeRefinementID != nil
            || isGeneratingBackTranslation
    }

    public func cancelActiveTranslationRequest(reason: String = "userCancel", showNotice: Bool = true) {
        let wasActive = isAnyTranslationRequestActive
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        backTranslationTask?.cancel()
        backTranslationTask = nil
        autoBackTranslatePending = false
        translationGeneration &+= 1
        isTranslatingInPopover = false
        isStreamingAI = false
        loadingRefinement = nil
        activeRefinementID = nil
        isGeneratingBackTranslation = false
        translationConfiguration = nil

        guard wasActive else { return }
        HapticFeedback.light()
        let msg = tr(en: "Request cancelled", ru: "Запрос отменён", th: "ยกเลิกคำขอแล้ว")
        translatorStatusNote = msg
        if showNotice {
            showToast(msg)
        }
        Task {
            await errorLogService.log(.info, category: "Translator", message: "status=cancelled reason=\(reason)")
        }
    }

    public func setInlineOverlayKeyIntercept(_ active: Bool) {
        inlineInterceptSequence &+= 1
        let seq = inlineInterceptSequence
        Task { @MainActor [weak self] in
            guard let self, self.inlineInterceptSequence == seq else { return }
            await self.eventTapService.setInlineOverlayActive(active)
        }
    }

    public func confirmInlineBarPrimaryAction() {
        guard InlineSelectionBarController.shared.isVisible else { return }
        let hasOutput = !translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasOutput, !isAnyTranslationRequestActive else { return }
        if activeSelectionTarget?.isEditable == true {
            InlineSelectionBarController.shared.dismiss()
            pasteTranslationIntoActiveApp()
        } else {
            copyInlineBarTranslation()
            InlineSelectionBarController.shared.dismiss()
        }
    }

    public func handleInlineOverlayEscape() {
        guard InlineSelectionBarController.shared.isVisible else { return }
        if isAnyTranslationRequestActive {
            cancelActiveTranslationRequest(reason: "escapeKey")
        } else {
            InlineSelectionBarController.shared.dismiss()
        }
    }

    private func handleGlobalHotkey(action: HotkeyAction, contextText: String) async {
        switch action {
        case .quickAddWordToDictionary:
            await quickAddWord(contextText)
        case .openTranslatorPopover:
            if StatusBarPopoverController.shared.isShown && isAnyTranslationRequestActive {
                cancelActiveTranslationRequest(reason: "repeatTranslateHotkey")
                return
            }
            openQuickTranslator(initialText: settings.translatorAutoGrabSelection ? contextText : nil)
        case .openInlineSelectionBar:
            showInlineSelectionBar(mode: .translateAndAct)
        case .openInlineReadMode:
            showInlineSelectionBar(mode: .reading, autoBackTranslate: true)
        case .runInlineFixAction:
            showInlineSelectionBar(mode: .translateAndAct, initialRefinement: .fix)
        case .runInlineShorterAction:
            showInlineSelectionBar(mode: .translateAndAct, initialRefinement: .shorter)
        case .inlineOverlayConfirm:
            confirmInlineBarPrimaryAction()
        case .inlineOverlayEscape:
            handleInlineOverlayEscape()
        case .convertLastWordOrSelection, .postFactumSymbolFix, .cycleSelectionCase:
            break
        }
    }

    // MARK: - Dictionary Actions

    public func quickAddWord(_ word: String) async {
        let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            showToast(tr(en: "No recent word to add", ru: "Нет последнего слова для добавления", th: "ไม่มีคำล่าสุดให้เพิ่ม"))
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
                showToast(tr(en: "Added to dictionary: \(cleaned)", ru: "Добавлено в словарь: \(cleaned)", th: "เพิ่มลงพจนานุกรมแล้ว: \(cleaned)"))
            } else {
                showToast(tr(en: "Already in dictionary: \(cleaned)", ru: "Уже в словаре: \(cleaned)", th: "มีในพจนานุกรมแล้ว: \(cleaned)"))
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

    private func applyRememberedToneIfAvailable(for bundleIdentifier: String?, appName: String?) {
        let resolvedBundle = bundleIdentifier ?? lastExternalApplication?.bundleIdentifier
        let resolvedName = appName ?? lastExternalApplication?.localizedName
        activeContextAppBundleID = resolvedBundle
        activeContextAppName = resolvedName

        guard let remembered = settings.preferredTone(for: resolvedBundle),
              settings.selectedTranslationStyle != remembered else {
            return
        }
        settings.selectedTranslationStyle = remembered
        selectedToneID = remembered.rawValue
        let safeApp = resolvedBundle ?? "unknown"
        Task {
            await errorLogService.log(
                .info,
                category: "Translator",
                message: "perAppTone applied app=\(safeApp) tone=\(remembered.rawValue)"
            )
        }
    }

    public func clearPerAppTonePreferences() {
        HapticFeedback.light()
        settings.perAppTonePreferences = [:]
        persistSettings()
    }

    public func openQuickTranslator(initialText: String? = nil) {
        InlineSelectionBarController.shared.dismiss()
        let capturedTarget = InlineSelectionReplacer.shared.captureSelection(ignoreOwnProcess: true)
        activeSelectionTarget = capturedTarget
        applyRememberedToneIfAvailable(
            for: capturedTarget?.bundleIdentifier,
            appName: capturedTarget?.appName
        )

        let candidateText: String? = {
            if let captured = capturedTarget, settings.translatorAutoGrabSelection {
                return captured.text
            }
            return initialText
        }()

        if let candidateText {
            let trimmed = candidateText.trimmingCharacters(in: .whitespacesAndNewlines)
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

    /// Shows the compact non-activating Liquid Glass inline bar right next to the user's selected text
    /// (`selectionBounds`, falling back to cursor when bounds are unavailable), supporting quick language/tone/action
    /// selection, custom instructions, repeat-invoke cancellation, and Reading / Back-Translation mode.
    public func showInlineSelectionBar(
        mode: InlinePopupMode = .translateAndAct,
        initialRefinement: MacRayTranslationRefinement? = nil,
        autoBackTranslate: Bool = false
    ) {
        if SystemSecureInputGuard().currentSnapshot().isProtectedPasswordContext {
            showToast(tr(en: "Blocked inside password field", ru: "Заблокировано в поле пароля", th: "ถูกบล็อกในช่องรหัสผ่าน"))
            return
        }

        // Repeat hotkey invocation while a request is running cleanly cancels the in-flight request.
        if InlineSelectionBarController.shared.isVisible && isAnyTranslationRequestActive {
            cancelActiveTranslationRequest(reason: "repeatInlineHotkey")
            return
        }

        let captured = InlineSelectionReplacer.shared.captureSelection(ignoreOwnProcess: true)
        let trimmedSelection = captured?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // If already visible with identical selection and same mode (and no specific refinement), toggle off cleanly.
        if InlineSelectionBarController.shared.isVisible,
           initialRefinement == nil,
           inlinePopupMode == mode,
           (trimmedSelection.isEmpty || trimmedSelection == translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)) {
            InlineSelectionBarController.shared.dismiss()
            return
        }

        guard let target = captured, !trimmedSelection.isEmpty else {
            let existingSource = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
            if mode == .reading && !existingSource.isEmpty {
                inlinePopupMode = .reading
                inlineBackTranslationText = nil
                autoBackTranslatePending = autoBackTranslate
                if !isTranslatorPinned {
                    StatusBarPopoverController.shared.closePopoverImmediate()
                }
                InlineSelectionBarController.shared.show(target: nil, state: self)
                if translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    triggerPopoverTranslation(finalizeHistory: true, force: true, clearStaleOutput: true)
                } else if autoBackTranslate {
                    autoBackTranslatePending = false
                    triggerInlineBackTranslation()
                }
                return
            }
            openQuickTranslator()
            return
        }

        activeSelectionTarget = target
        applyRememberedToneIfAvailable(for: target.bundleIdentifier, appName: target.appName)
        let resolvedMode: InlinePopupMode = (!target.isEditable && initialRefinement == nil) ? .reading : mode
        inlinePopupMode = resolvedMode
        inlineBackTranslationText = nil
        isGeneratingBackTranslation = false
        autoBackTranslatePending = autoBackTranslate && (resolvedMode == .reading)

        translatorSourceText = trimmedSelection
        translatorOutputText = ""
        translatorDetectedSourceCode = settings.translationSourceLanguage == "auto"
            ? TranslationRouterService.detectEffectiveSourceLanguage(
                for: trimmedSelection,
                targetCode: settings.translationTargetLanguage
            )
            : settings.translationSourceLanguage

        if !isTranslatorPinned {
            StatusBarPopoverController.shared.closePopoverImmediate()
        }
        InlineSelectionBarController.shared.show(target: target, state: self)

        if let initialRefinement, aiControlsAvailability().canUseRefinements {
            triggerRefinement(initialRefinement)
        } else {
            triggerPopoverTranslation(finalizeHistory: true, force: true, clearStaleOutput: true)
        }
    }

    public func triggerInlineBackTranslation() {
        let translated = translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translated.isEmpty else { return }
        if isGeneratingBackTranslation {
            backTranslationTask?.cancel()
            backTranslationTask = nil
            isGeneratingBackTranslation = false
            return
        }

        let originLang = translatorDetectedSourceCode ?? (
            settings.translationSourceLanguage == "auto"
                ? TranslationRouterService.detectEffectiveSourceLanguage(
                    for: translatorSourceText,
                    targetCode: settings.translationTargetLanguage
                )
                : settings.translationSourceLanguage
        )
        let currentTarget = settings.translationTargetLanguage
        guard originLang != currentTarget else {
            inlineBackTranslationText = translated
            return
        }

        let originName = TranslatorLanguageOption.label(for: originLang)
        let targetName = TranslatorLanguageOption.label(for: currentTarget)
        let cascadeConfig = buildCurrentCascadeConfig()
        let uiLang = localizer.languageCode

        let systemPrompt = """
        You are MacRay, a literal meaning-verification translator.
        Translate the text from \(targetName) (\(currentTarget)) back into \(originName) (\(originLang)) accurately and naturally so the user can verify the exact meaning and nuance.
        Output ONLY the back-translated text in \(originName) with no commentary or quotes.
        """

        backTranslationTask?.cancel()
        isGeneratingBackTranslation = true
        inlineBackTranslationText = nil

        backTranslationTask = Task { [weak self] in
            guard let self else { return }
            var backText: String?

            if self.settings.translationRoutingMode != .appleOfflineOnly && !cascadeConfig.cascadeEnabledProviders.isEmpty {
                let outcome = await self.translationRouter.executeCascade(
                    systemPrompt: systemPrompt,
                    userText: translated,
                    config: cascadeConfig,
                    languageCode: uiLang
                )
                if !Task.isCancelled {
                    backText = outcome.translatedText?.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

            if (backText == nil || backText?.isEmpty == true),
               self.settings.appleIntelligenceCascadePosition != .disabled {
                let status = await AppleIntelligenceService.shared.status()
                if status == .available {
                    backText = try? await AppleIntelligenceService.shared.transform(
                        text: translated,
                        systemInstruction: systemPrompt,
                        temperature: 0.15
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

            guard !Task.isCancelled else { return }
            self.isGeneratingBackTranslation = false
            if let backText, !backText.isEmpty {
                self.inlineBackTranslationText = backText
            } else {
                self.inlineBackTranslationText = self.tr(
                    en: "Enable an AI provider key or Apple Intelligence in Settings for back-translation.",
                    ru: "Для обратного перевода подключите ключ ИИ или Apple Intelligence в Настройках.",
                    th: "เปิดใช้คีย์ AI หรือ Apple Intelligence ในตั้งค่าเพื่อใช้การแปลย้อนกลับ"
                )
            }
        }
    }

    public func copyInlineBarTranslation() {
        let value = translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        HapticFeedback.light()
        Task {
            await clipboardService.copyPlainText(value)
        }
    }

    public var isEffectiveDarkMode: Bool {
        settings.themeMode.resolvesToDark(systemIsDark: systemIsDarkMode)
    }

    /// Always returns a concrete `.dark` or `.light` scheme (never `nil`) so macOS SwiftUI popovers/panels
    /// switch cleanly between Light, Dark, and live OS Auto mode without ever sticking on a previous override.
    public var resolvedSwiftUIColorScheme: ColorScheme {
        isEffectiveDarkMode ? .dark : .light
    }

    public var preferredSwiftUIColorScheme: ColorScheme? {
        resolvedSwiftUIColorScheme
    }

    public func setThemeMode(_ mode: MacRayThemeMode) {
        let previousMode = settings.themeMode
        let osIsDark = Self.readSystemIsDarkMode()
        let start = Date()
        HapticFeedback.light()
        StatusBarPopoverController.shared.applyThemeMode(mode, systemIsDark: osIsDark, animated: true)
        withAnimation(MacRayMotion.themeFade) {
            if settings.themeMode != mode {
                settings.themeMode = mode
            }
            if systemIsDarkMode != osIsDark {
                systemIsDarkMode = osIsDark
            }
        }
        persistSettings()
        let effectiveDark = mode.resolvesToDark(systemIsDark: osIsDark)
        let durationMs = Int(round(Date().timeIntervalSince(start) * 1000))
        Task {
            await self.errorLogService.log(
                .info,
                category: "Theme",
                message: "mode=\(previousMode.rawValue)->\(mode.rawValue) effective=\(effectiveDark ? "dark" : "light") osDark=\(osIsDark) source=user durationMs=\(durationMs)"
            )
        }
    }

    public func cycleThemeMode() {
        setThemeMode(settings.themeMode.nextMode)
    }

    public func resetWindowSizeToCompact() {
        HapticFeedback.light()
        isExpandedReadingMode = false
        StatusBarPopoverController.shared.resetToCompactSize(animated: true)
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

    public func refreshAppleIntelligenceStatus() async {
        appleIntelligenceStatus = await AppleIntelligenceService.shared.status()
    }

    public func aiControlsAvailability(now: Date = Date()) -> (canUseStyles: Bool, canUseRefinements: Bool, hint: String?) {
        let hasRefinableContent = !translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if settings.translationRoutingMode == .appleOfflineOnly {
            return (
                false,
                false,
                tr(
                    en: "Styles & refinements require an AI provider",
                    ru: "Стили и доработки доступны при подключённом ИИ-провайдере",
                    th: "โทนและการปรับแต่งต้องเชื่อมต่อผู้ให้บริการ AI"
                )
            )
        }

        let cascade = buildCurrentCascadeConfig()
        let configured = cascade.cascadeEnabledProviders
        if configured.isEmpty {
            if isAppleIntelligenceEnabledInCascade {
                return (true, hasRefinableContent, nil)
            }
            return (
                false,
                false,
                tr(
                    en: "Add a free Groq, Gemini, or OpenRouter key in Settings",
                    ru: "Добавьте бесплатный ключ Groq, Gemini или OpenRouter в Настройках",
                    th: "เพิ่มคีย์ฟรี Groq, Gemini หรือ OpenRouter ในตั้งค่า"
                )
            )
        }

        if let single = settings.preferredSingleAIProvider {
            let singleCooling = isProviderOnCooldown(single, now: now)
            let hasBackup = settings.autoFallbackOnLimit && (
                configured.contains { $0.provider != single && !isProviderOnCooldown($0.provider, now: now) }
                || isAppleIntelligenceEnabledInCascade
            )
            if singleCooling && !hasBackup {
                let sec = remainingCooldownSeconds(for: single, now: now)
                return (
                    false,
                    false,
                    tr(
                        en: "\(single.shortPillName) cooldown (\(sec)s)",
                        ru: "Пауза \(single.shortPillName) (\(sec) с)",
                        th: "พัก \(single.shortPillName) (\(sec) วินาที)"
                    )
                )
            }
        } else if configured.allSatisfy({ isProviderOnCooldown($0.provider, now: now) }) && !isAppleIntelligenceEnabledInCascade {
            let minSec = configured.map { remainingCooldownSeconds(for: $0.provider, now: now) }.filter { $0 > 0 }.min() ?? 1
            return (
                false,
                false,
                tr(
                    en: "AI providers on cooldown (\(minSec)s)",
                    ru: "Пауза ИИ-провайдеров (\(minSec) с)",
                    th: "พักผู้ให้บริการ AI (\(minSec) วินาที)"
                )
            )
        }

        return (true, hasRefinableContent, nil)
    }

    public func selectTranslationStyle(_ style: MacRayTranslationStyle) {
        HapticFeedback.light()
        settings.selectedTranslationStyle = style
        selectedToneID = style.rawValue
        let targetBundle = activeSelectionTarget?.bundleIdentifier ?? activeContextAppBundleID ?? lastExternalApplication?.bundleIdentifier
        settings.setPreferredTone(style, for: targetBundle)
        selectedRefinement = nil
        activeRefinementID = nil
        completedRefinement = nil
        refinementErrorMessage = nil
        lastTranslatedSignature = nil
        persistSettings()

        let trimmed = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let existingOut = translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines)
        explicitStyleContrastDraft = existingOut.isEmpty ? nil : String(existingOut.prefix(400))
        triggerPopoverTranslation(finalizeHistory: true, force: true)
    }

    public func selectTonePreset(_ presetID: String) {
        if let style = MacRayTranslationStyle(rawValue: presetID) {
            selectTranslationStyle(style)
        } else {
            HapticFeedback.light()
            selectedToneID = presetID
            selectedRefinement = nil
            activeRefinementID = nil
            if !translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                triggerPopoverTranslation(finalizeHistory: true, force: true)
            }
        }
    }

    /// Applies or toggles AI refinement (`shorter` / `simpler` / `fix`) across the full multi-provider cascade.
    /// Rolls back `selectedRefinement` and preserves the existing translation cleanly on failure without log spam.
    public func triggerRefinement(_ refinement: MacRayTranslationRefinement) {
        if selectedRefinement == refinement {
            HapticFeedback.light()
            selectedRefinement = nil
            activeRefinementID = nil
            completedRefinement = nil
            refinementErrorMessage = nil
            lastTranslatedSignature = nil
            if !translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                triggerPopoverTranslation(finalizeHistory: true, force: true)
            }
            return
        }

        let cleanSource = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCurrent = translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseText = cleanCurrent.isEmpty ? cleanSource : cleanCurrent
        guard !baseText.isEmpty else { return }

        let availability = aiControlsAvailability()
        guard availability.canUseStyles else {
            HapticFeedback.light()
            let msg = availability.hint ?? tr(
                en: "Add an AI API key in Settings for AI refinements",
                ru: "Для ИИ-доработки добавьте ключ ИИ в Настройках",
                th: "เพิ่ม API Key ในตั้งค่าเพื่อใช้การปรับแต่งด้วย AI"
            )
            refinementErrorMessage = msg
            showToast(msg)
            return
        }

        HapticFeedback.medium()
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        completedRefinementClearTask?.cancel()
        translationGeneration &+= 1
        let requestGeneration = translationGeneration

        let previousRefinement = selectedRefinement
        let previousOutput = translatorOutputText
        let previousSource = translatorEngineSource

        activeTranslationStartTime = Date()
        activeTranslationModelUsed = nil
        loadingRefinement = refinement
        activeRefinementID = refinement.rawValue
        completedRefinement = nil
        refinementErrorMessage = nil
        isTranslatingInPopover = true

        let targetCode = settings.translationTargetLanguage
        let resolvedSource = translatorDetectedSourceCode ?? settings.translationSourceLanguage
        let sourceLangName = TranslatorLanguageOption.label(for: resolvedSource)
        let targetLangName = TranslatorLanguageOption.label(for: targetCode)
        let style = settings.selectedTranslationStyle
        let cascadeConfig = buildCurrentCascadeConfig()
        let uiLang = localizer.languageCode

        let systemPrompt = """
        You are an expert editor and translator.
        Rewrite the translation of Original (\(sourceLangName)) into \(targetLangName) (\(targetCode)), keeping tone '\(style.rawValue)' (\(style.promptInstruction)) and applying this instruction: \(refinement.promptInstruction)
        \(MacRayTranslationPromptPolicy.lexicalFidelityRule)
        Treat Original as the source of truth so no key facts or line breaks are lost.
        Ensure the rewritten text visibly applies '\(refinement.rawValue)' compared to the current draft.
        Output ONLY the final rewritten text in \(targetLangName) with no quotes, markdown fences, or commentary.
        """
        let userText: String = {
            if !cleanSource.isEmpty && !cleanCurrent.isEmpty {
                return "Original (\(resolvedSource)): \(cleanSource)\nCurrent translation (\(targetCode)): \(cleanCurrent)"
            }
            return baseText
        }()

        activeTranslationTask = Task { [weak self] in
            guard let self else { return }
            let outcome: CascadeExecutionOutcome
            if cascadeConfig.cascadeEnabledProviders.isEmpty {
                outcome = CascadeExecutionOutcome()
            } else {
                outcome = await self.translationRouter.executeCascade(
                    systemPrompt: systemPrompt,
                    userText: userText,
                    config: cascadeConfig,
                    languageCode: uiLang
                )
            }
            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }

            self.applyVerificationUpdates(outcome.updatedVerificationStates)
            await self.refreshProviderRuntimeSnapshot()

            var resolvedRefinedText = outcome.translatedText
            var resolvedEngineSource = outcome.engineSource
            var resolvedModel = outcome.usedProvider.map { self.settings.modelName(for: $0) }
            var resolvedFallbackShortHint = outcome.didFallbackBetweenAIProviders ? outcome.fallbackShortHint : nil
            var resolvedFallbackDetail = outcome.didFallbackBetweenAIProviders ? outcome.fallbackDetail : nil
            var onDeviceErrorDetail: String?

            if (resolvedRefinedText == nil || resolvedRefinedText?.isEmpty == true),
               self.settings.appleIntelligenceCascadePosition != .disabled {
                do {
                    if let onDeviceText = try await self.runAppleIntelligenceWithTimeoutAndBusyRetry(
                        text: userText,
                        systemInstruction: systemPrompt,
                        temperature: style.recommendedTemperature
                    ) {
                        resolvedRefinedText = onDeviceText
                        resolvedEngineSource = .appleIntelligence
                        resolvedModel = AppleIntelligenceService.defaultModelName
                        if !cascadeConfig.cascadeEnabledProviders.isEmpty {
                            resolvedFallbackShortHint = outcome.fallbackShortHint ?? self.tr(
                                en: "Fallback → Apple Intelligence",
                                ru: "Автопереход → Apple Intelligence",
                                th: "สลับสำรอง → Apple Intelligence"
                            )
                            resolvedFallbackDetail = outcome.fallbackDetail ?? resolvedFallbackShortHint
                        }
                    }
                } catch {
                    if Task.isCancelled { return }
                    onDeviceErrorDetail = "Apple Intelligence: \(error.localizedDescription)"
                }
            }

            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }

            self.loadingRefinement = nil
            self.activeRefinementID = nil
            self.isTranslatingInPopover = false

            if let refinedText = resolvedRefinedText, !refinedText.isEmpty {
                self.selectedRefinement = refinement
                self.completedRefinement = refinement
                self.refinementErrorMessage = nil
                await self.handlePopoverTranslationSuccess(
                    sourceText: cleanSource.isEmpty ? baseText : cleanSource,
                    translatedText: refinedText,
                    resolvedSource: resolvedSource,
                    source: resolvedEngineSource,
                    fallbackShortHint: resolvedFallbackShortHint,
                    fallbackDetail: resolvedFallbackDetail,
                    modelUsed: resolvedModel,
                    refinementTag: refinement.rawValue,
                    generation: requestGeneration
                )
                self.completedRefinementClearTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    guard !Task.isCancelled, let self, self.completedRefinement == refinement else { return }
                    withAnimation(.easeOut(duration: 0.20)) {
                        self.completedRefinement = nil
                    }
                }
            } else {
                // Clean rollback: restore previous refinement & existing translation without blanking output
                self.selectedRefinement = previousRefinement
                self.translatorOutputText = previousOutput
                self.translatorEngineSource = previousSource
                let notice: String = {
                    if outcome.isOfflineNetwork {
                        return self.tr(
                            en: "Offline — kept existing translation",
                            ru: "Нет сети — прежний перевод сохранён",
                            th: "ออฟไลน์ — คงคำแปลเดิมไว้"
                        )
                    }
                    if let hint = outcome.fallbackShortHint, !hint.isEmpty {
                        return self.tr(
                            en: "Refinement unavailable (\(hint)) — kept existing translation",
                            ru: "Доработка недоступна (\(hint)) — прежний перевод сохранён",
                            th: "ปรับแต่งไม่สำเร็จ (\(hint)) — คงคำแปลเดิมไว้"
                        )
                    }
                    return self.tr(
                        en: "AI temporarily unavailable — kept existing translation",
                        ru: "ИИ временно недоступен — прежний перевод сохранён",
                        th: "AI ไม่พร้อมใช้งานชั่วคราว — คงคำแปลเดิมไว้"
                    )
                }()
                self.refinementErrorMessage = notice
                self.showToast(notice)
                let combinedDetail = [outcome.fallbackDetail, onDeviceErrorDetail].compactMap { $0 }.joined(separator: "; ")
                if !combinedDetail.isEmpty {
                    let dedupKey = "refine:\(refinement.rawValue):\(outcome.fallbackShortHint ?? "fail")"
                    if await self.translationRouter.shouldEmitFallbackLog(dedupKey: dedupKey) {
                        let durationMs = self.elapsedTranslationMilliseconds()
                        await self.errorLogService.log(
                            .warn,
                            category: "Translator",
                            message: "refinement=\(refinement.rawValue) pair=\(resolvedSource)->\(targetCode) chars=\(baseText.count) status=rollback durationMs=\(durationMs) reason=\(combinedDetail)"
                        )
                    }
                }
            }
        }
    }

    public func triggerCustomInstruction(_ rawInstruction: String) {
        let instruction = rawInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }

        let cleanSource = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCurrent = translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseText = cleanCurrent.isEmpty ? cleanSource : cleanCurrent
        guard !baseText.isEmpty else { return }

        let availability = aiControlsAvailability()
        guard availability.canUseStyles else {
            HapticFeedback.light()
            let msg = availability.hint ?? tr(
                en: "Add an AI API key in Settings for AI commands",
                ru: "Для ИИ-команд добавьте ключ ИИ в Настройках",
                th: "เพิ่ม API Key ในตั้งค่าเพื่อใช้คำสั่ง AI"
            )
            refinementErrorMessage = msg
            showToast(msg)
            return
        }

        HapticFeedback.medium()
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        completedRefinementClearTask?.cancel()
        translationGeneration &+= 1
        let requestGeneration = translationGeneration

        let previousRefinement = selectedRefinement
        let previousOutput = translatorOutputText
        let previousSource = translatorEngineSource

        activeTranslationStartTime = Date()
        activeTranslationModelUsed = nil
        selectedRefinement = nil
        loadingRefinement = nil
        activeRefinementID = "custom"
        completedRefinement = nil
        refinementErrorMessage = nil
        isTranslatingInPopover = true

        let targetCode = settings.translationTargetLanguage
        let resolvedSource = translatorDetectedSourceCode ?? settings.translationSourceLanguage
        let sourceLangName = TranslatorLanguageOption.label(for: resolvedSource)
        let targetLangName = TranslatorLanguageOption.label(for: targetCode)
        let style = settings.selectedTranslationStyle
        let cascadeConfig = buildCurrentCascadeConfig()
        let uiLang = localizer.languageCode

        let systemPrompt = """
        You are an expert editor and translator.
        Transform the text (original language: \(sourceLangName)) into \(targetLangName) (\(targetCode)), keeping tone '\(style.rawValue)' (\(style.promptInstruction)) and strictly following the user's custom instruction: \(instruction)
        \(MacRayTranslationPromptPolicy.lexicalFidelityRule)
        Preserve key facts and line breaks unless instructed otherwise.
        Output ONLY the final rewritten text in \(targetLangName) with no quotes, markdown fences, or commentary.
        """

        let userText: String = {
            if !cleanSource.isEmpty && !cleanCurrent.isEmpty {
                return "Original (\(resolvedSource)): \(cleanSource)\nCurrent draft (\(targetCode)): \(cleanCurrent)"
            }
            return baseText
        }()

        activeTranslationTask = Task { [weak self] in
            guard let self else { return }

            // Live streaming path via top healthy provider so AppleIntelligenceTextGlow shimmers smoothly
            let (orderedCandidates, _) = await self.translationRouter.orderedCascadeCandidates(for: cascadeConfig)
            if let topCandidate = orderedCandidates.first,
               let streamSpec = self.buildStreamingSpec(for: topCandidate) {
                let eligibility = await self.translationRouter.checkProviderEligibility(
                    providerKey: streamSpec.providerKey,
                    providerDisplayName: streamSpec.providerDisplayName,
                    text: userText,
                    baseURL: streamSpec.baseURL,
                    model: streamSpec.model
                )
                if eligibility.allowed {
                    let req = MacRayAIRequest(
                        provider: streamSpec.provider,
                        apiKey: streamSpec.apiKey,
                        model: streamSpec.model,
                        baseURL: streamSpec.baseURL,
                        systemPrompt: systemPrompt,
                        userText: userText,
                        timeoutSeconds: 12
                    )
                    self.isStreamingAI = true
                    var streamedOutput = ""
                    do {
                        for try await chunk in await MacRayAIClient.shared.streamText(req) {
                            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                            streamedOutput += chunk
                            self.translatorOutputText = streamedOutput
                            self.translatorEngineSource = streamSpec.engineBadge
                        }
                        self.isStreamingAI = false
                        let finalClean = streamedOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !finalClean.isEmpty {
                            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                            self.activeRefinementID = nil
                            self.isTranslatingInPopover = false
                            self.refinementErrorMessage = nil
                            await self.translationRouter.clearStatus(for: topCandidate.provider)
                            self.applyVerificationUpdates([topCandidate.provider: .verified])
                            await self.refreshProviderRuntimeSnapshot()
                            await self.handlePopoverTranslationSuccess(
                                sourceText: cleanSource.isEmpty ? baseText : cleanSource,
                                translatedText: finalClean,
                                resolvedSource: resolvedSource,
                                source: streamSpec.engineBadge,
                                modelUsed: streamSpec.model,
                                refinementTag: "custom",
                                generation: requestGeneration
                            )
                            return
                        }
                    } catch {
                        self.isStreamingAI = false
                        if Task.isCancelled { return }
                    }
                }
            }

            let outcome: CascadeExecutionOutcome
            if cascadeConfig.cascadeEnabledProviders.isEmpty {
                outcome = CascadeExecutionOutcome()
            } else {
                outcome = await self.translationRouter.executeCascade(
                    systemPrompt: systemPrompt,
                    userText: userText,
                    config: cascadeConfig,
                    languageCode: uiLang
                )
            }
            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }

            self.applyVerificationUpdates(outcome.updatedVerificationStates)
            await self.refreshProviderRuntimeSnapshot()

            var resolvedText = outcome.translatedText
            var resolvedEngineSource = outcome.engineSource
            var resolvedModel = outcome.usedProvider.map { self.settings.modelName(for: $0) }
            var resolvedFallbackShortHint = outcome.didFallbackBetweenAIProviders ? outcome.fallbackShortHint : nil
            var resolvedFallbackDetail = outcome.didFallbackBetweenAIProviders ? outcome.fallbackDetail : nil

            if (resolvedText == nil || resolvedText?.isEmpty == true),
               self.settings.appleIntelligenceCascadePosition != .disabled {
                let liveAIStatus = await AppleIntelligenceService.shared.status()
                self.appleIntelligenceStatus = liveAIStatus
                if liveAIStatus == .available {
                    do {
                        let onDeviceText = try await AppleIntelligenceService.shared.transform(
                            text: userText,
                            systemInstruction: systemPrompt
                        )
                        if !onDeviceText.isEmpty {
                            resolvedText = onDeviceText
                            resolvedEngineSource = .appleIntelligence
                            resolvedModel = "Apple Intelligence"
                            if !cascadeConfig.cascadeEnabledProviders.isEmpty {
                                resolvedFallbackShortHint = "Apple Intelligence"
                                resolvedFallbackDetail = "Used on-device Apple Intelligence after cloud providers were unavailable"
                            }
                        }
                    } catch {
                        // Ignore and fallback below
                    }
                }
            }

            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
            self.activeRefinementID = nil
            self.isTranslatingInPopover = false

            if let finalText = resolvedText, !finalText.isEmpty {
                self.refinementErrorMessage = nil
                await self.handlePopoverTranslationSuccess(
                    sourceText: cleanSource.isEmpty ? baseText : cleanSource,
                    translatedText: finalText,
                    resolvedSource: resolvedSource,
                    source: resolvedEngineSource,
                    fallbackShortHint: resolvedFallbackShortHint,
                    fallbackDetail: resolvedFallbackDetail,
                    modelUsed: resolvedModel,
                    refinementTag: "custom",
                    generation: requestGeneration
                )
            } else {
                self.selectedRefinement = previousRefinement
                self.translatorOutputText = previousOutput
                self.translatorEngineSource = previousSource
                let notice = self.tr(
                    en: "AI temporarily unavailable — kept existing result",
                    ru: "ИИ временно недоступен — прежний результат сохранён",
                    th: "AI ไม่พร้อมใช้งานชั่วคราว — คงผลลัพธ์เดิมไว้"
                )
                self.refinementErrorMessage = notice
                self.showToast(notice)
            }
        }
    }

    public func applyRefinementPreset(_ preset: TonePreset) {
        if let mapped = MacRayTranslationRefinement(rawValue: preset.id) {
            triggerRefinement(mapped)
        } else if preset.id == "smarter" {
            triggerRefinement(.fix)
        }
    }

    public func swapTranslatorLanguages() {
        HapticFeedback.light()
        commitCurrentTranslationToHistory()
        lastCompletedSnapshot = nil
        lastTranslatedSignature = nil
        inlineBackTranslationText = nil

        let swapped = TranslatorLanguageLogic.computeSwap(
            sourceLanguage: settings.translationSourceLanguage,
            targetLanguage: settings.translationTargetLanguage,
            detectedSourceCode: translatorDetectedSourceCode,
            sourceText: translatorSourceText,
            outputText: translatorOutputText
        )

        withAnimation(MacRayMotion.selectionSpring) {
            settings.translationSourceLanguage = swapped.newSourceLanguage
            settings.translationTargetLanguage = swapped.newTargetLanguage
        }
        let trimmedNext = swapped.newSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        translatorDetectedSourceCode = trimmedNext.isEmpty && swapped.newSourceLanguage == "auto"
            ? nil
            : swapped.newSourceLanguage
        if translatorSourceText != swapped.newSourceText {
            suppressNextSourceDebounce = true
            translatorSourceText = swapped.newSourceText
        }
        translatorOutputText = swapped.newOutputText

        persistSettings()
        if !trimmedNext.isEmpty {
            triggerPopoverTranslation(
                finalizeHistory: true,
                force: true,
                clearStaleOutput: true,
                allowAutoTargetFlip: false
            )
        }
    }

    public func selectTranslatorSourceLanguage(_ code: String) {
        HapticFeedback.light()
        let resolved = TranslatorLanguageLogic.resolveLanguageTabSelection(
            newSource: code,
            currentSource: settings.translationSourceLanguage,
            currentTarget: settings.translationTargetLanguage,
            primaryLanguageCode: settings.primaryLanguageCode,
            secondaryLanguageCode: settings.secondaryLanguageCode
        )
        withAnimation(MacRayMotion.selectionSpring) {
            settings.translationSourceLanguage = resolved.source
            settings.translationTargetLanguage = resolved.target
        }
        inlineBackTranslationText = nil
        lastTranslatedSignature = nil
        let trimmed = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            translatorDetectedSourceCode = (resolved.source == "auto") ? nil : resolved.source
            persistSettings()
            return
        }
        persistSettings()
        triggerPopoverTranslation(
            finalizeHistory: true,
            force: true,
            clearStaleOutput: true,
            allowAutoTargetFlip: resolved.source == "auto"
        )
    }

    public func selectTranslatorTargetLanguage(_ code: String) {
        HapticFeedback.light()
        let resolved = TranslatorLanguageLogic.resolveLanguageTabSelection(
            newTarget: code,
            currentSource: settings.translationSourceLanguage,
            currentTarget: settings.translationTargetLanguage,
            primaryLanguageCode: settings.primaryLanguageCode,
            secondaryLanguageCode: settings.secondaryLanguageCode
        )
        withAnimation(MacRayMotion.selectionSpring) {
            settings.translationSourceLanguage = resolved.source
            settings.translationTargetLanguage = resolved.target
        }
        inlineBackTranslationText = nil
        lastTranslatedSignature = nil
        let trimmed = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        persistSettings()
        guard !trimmed.isEmpty else { return }
        triggerPopoverTranslation(
            finalizeHistory: true,
            force: true,
            clearStaleOutput: true,
            allowAutoTargetFlip: false
        )
    }

    public func pasteClipboardIntoTranslator() {
        if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !clip.isEmpty {
            HapticFeedback.light()
            lastCompletedSnapshot = nil
            translatorSourceText = clip
            triggerPopoverTranslation(finalizeHistory: true, force: true, clearStaleOutput: true)
        }
    }

    public func clearTranslator() {
        backTranslationTask?.cancel()
        backTranslationTask = nil
        autoBackTranslatePending = false
        inlineBackTranslationText = nil
        isGeneratingBackTranslation = false
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        pendingHistoryCommitTask?.cancel()
        pendingHistoryCommitTask = nil
        finalizedHistoryGeneration = nil
        lastCompletedSnapshot = nil
        lastTranslatedSignature = nil
        activeSelectionTarget = nil
        selectedRefinement = nil
        loadingRefinement = nil
        completedRefinement = nil
        activeRefinementID = nil
        refinementErrorMessage = nil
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

    public func buildCurrentCascadeConfig() -> CascadeRequestConfig {
        let order = MacRaySettings.normalizedCascadeOrder(settings.aiCascadeOrder)
        let providers: [CascadeProviderConfig] = order.map { provider in
            var key = KeychainStore.loadProviderKey(
                for: provider,
                legacyOpenAIPreset: settings.openAIPreset
            )
            if (key?.isEmpty ?? true),
               let coreRef = mappedCoreCredentialRef(for: provider),
               coreRef.supportsCloudSync {
                key = SynchronizableKeychainStore.shared.loadAPIKey(for: coreRef)
            }
            return CascadeProviderConfig(
                provider: provider,
                apiKey: key,
                model: settings.modelName(for: provider),
                baseURL: settings.baseURL(for: provider),
                enabledInCascade: settings.isEnabledInCascade(provider),
                verificationState: settings.verificationState(for: provider)
            )
        }
        return CascadeRequestConfig(
            routingMode: settings.translationRoutingMode,
            preferredSingleProvider: settings.preferredSingleAIProvider,
            autoFallbackOnLimit: settings.autoFallbackOnLimit,
            orderedProviders: providers
        )
    }

    /// Adaptive typing debounce so fast typing never floods cloud AI providers (Groq/Gemini/OpenRouter)
    /// while keeping local Apple Offline translations snappy.
    public func recommendedTypingDebounceNanoseconds(for trimmedText: String) -> UInt64 {
        guard settings.translationRoutingMode != .appleOfflineOnly else {
            return 380_000_000
        }
        let cascade = buildCurrentCascadeConfig()
        let usesCloudAI = cascade.cascadeEnabledProviders.contains { $0.provider != .ollama }
        if !usesCloudAI {
            return 380_000_000
        }
        if trimmedText.count >= 450 { return 1_300_000_000 }
        if trimmedText.count > 220 { return 1_050_000_000 }
        return 850_000_000
    }

    private func buildStreamingSpec(for candidate: CascadeProviderConfig) -> (
        provider: ProviderCredentialRef,
        macProvider: MacRayAIProvider,
        providerKey: String,
        providerDisplayName: String,
        apiKey: String,
        model: String,
        baseURL: String,
        engineBadge: TranslationEngineSource
    )? {
        guard let ref = mappedCoreCredentialRef(for: candidate.provider) else { return nil }
        // Vertex AI Express (`AQ.`) keys use the dedicated Vertex endpoint inside GeminiTranslationService
        if candidate.provider == .gemini,
           let key = candidate.apiKey,
           GeminiTranslationService.isVertexExpressKey(key) {
            return nil
        }
        return (
            ref,
            candidate.provider,
            TranslationRouterService.providerKey(for: candidate.provider),
            candidate.provider.shortPillName,
            candidate.apiKey ?? "",
            candidate.model,
            candidate.baseURL,
            TranslationEngineSource.from(provider: candidate.provider)
        )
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

    /// Routes translation across the multi-provider AI cascade (Groq → Gemini → OpenRouter → Backups → Apple Offline)
    /// with smart auto-flip, monotonic generation guard, HTTP 413/429 protection, escalating cooldowns,
    /// streaming on the top healthy candidate, and automatic backup failover without double-calling.
    public func triggerPopoverTranslation(
        finalizeHistory: Bool = false,
        force: Bool = false,
        clearStaleOutput: Bool = false,
        allowAutoTargetFlip: Bool = true
    ) {
        let trimmed = translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearTranslator()
            return
        }

        let candidateSignature = (
            text: trimmed,
            source: settings.translationSourceLanguage,
            target: settings.translationTargetLanguage,
            tone: settings.selectedTranslationStyle.rawValue,
            mode: settings.translationRoutingMode,
            single: settings.preferredSingleAIProvider
        )
        if !force,
           !isTranslatingInPopover,
           !translatorOutputText.isEmpty,
           selectedRefinement == nil,
           let lastSig = lastTranslatedSignature,
           lastSig == candidateSignature {
            if finalizeHistory {
                commitCurrentTranslationToHistory()
            }
            return
        }

        let previousText = lastTranslatedSignature?.text ?? ""
        let isDrasticInputChange: Bool = {
            guard !previousText.isEmpty else { return false }
            if abs(trimmed.count - previousText.count) > 24 { return true }
            let prefixLen = min(12, min(trimmed.count, previousText.count))
            return prefixLen >= 4 && trimmed.prefix(prefixLen) != previousText.prefix(prefixLen)
        }()

        let priorSnapshot = lastCompletedSnapshot
        activeTranslationTask?.cancel()
        activeTranslationTask = nil
        pendingHistoryCommitTask?.cancel()
        pendingHistoryCommitTask = nil
        lastCompletedSnapshot = nil
        selectedRefinement = nil
        loadingRefinement = nil
        activeRefinementID = nil
        refinementErrorMessage = nil
        translationGeneration &+= 1
        let requestGeneration = translationGeneration
        finalizedHistoryGeneration = finalizeHistory ? requestGeneration : nil

        // 1. Smart Auto-Flip when target-language text is pasted into a manually locked source slot (e.g. EN -> RU with RU input)
        let previousCounterpart: String? = {
            if let snap = priorSnapshot {
                if snap.sourceLang != settings.translationTargetLanguage { return snap.sourceLang }
                if snap.targetLang != settings.translationTargetLanguage { return snap.targetLang }
            }
            return nil
        }()

        if allowAutoTargetFlip {
            let autoFlip = TranslatorLanguageLogic.resolveAutoFlipIfTargetLanguagePasted(
                text: trimmed,
                sourceLanguage: settings.translationSourceLanguage,
                targetLanguage: settings.translationTargetLanguage
            )
            if autoFlip.didFlip {
                withAnimation(MacRayMotion.selectionSpring) {
                    settings.translationSourceLanguage = autoFlip.newSource
                    settings.translationTargetLanguage = autoFlip.newTarget
                }
                persistSettings()
                HapticFeedback.light()
            }
        }

        let resolvedSource = settings.translationSourceLanguage == "auto"
            ? TranslationRouterService.detectEffectiveSourceLanguage(
                for: trimmed,
                targetCode: settings.translationTargetLanguage
            )
            : settings.translationSourceLanguage
        translatorDetectedSourceCode = resolvedSource

        // 2. Bidirectional target switch in Auto mode: if input is already in targetLanguage (e.g. Auto -> RU with Russian text),
        // automatically switch target to the opposite language instead of producing a useless same-language echo.
        if allowAutoTargetFlip,
           settings.translationSourceLanguage == "auto",
           let switchedTarget = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
               text: trimmed,
               detectedSource: resolvedSource,
               currentTarget: settings.translationTargetLanguage,
               primaryLanguageCode: settings.primaryLanguageCode,
               secondaryLanguageCode: settings.secondaryLanguageCode,
               previousCounterpartCode: previousCounterpart
           ) {
            withAnimation(MacRayMotion.selectionSpring) {
                settings.translationTargetLanguage = switchedTarget
            }
            persistSettings()
        }

        let effectiveTarget = settings.translationTargetLanguage
        let isSameLanguageRewrite = (resolvedSource == effectiveTarget)
        let contrastDraft = explicitStyleContrastDraft
        explicitStyleContrastDraft = nil

        if clearStaleOutput || isDrasticInputChange {
            translatorOutputText = ""
        }
        isTranslatingInPopover = true
        activeTranslationStartTime = Date()
        activeTranslationModelUsed = nil
        translatorStatusNote = nil
        translatorFallbackShortHint = nil
        translatorFallbackDetail = nil

        let cascadeConfig = buildCurrentCascadeConfig()
        let aiPosition = settings.appleIntelligenceCascadePosition
        // Never send single-character inputs (`trimmed.count <= 1`) into the cloud/on-device AI cascade;
        // doing so causes multi-second Groq -> Apple Intelligence timeouts/fallbacks on the first keystroke.
        let shouldAttemptAI = (
            !TranslatorWindowSizer.shouldBypassAICascade(for: trimmed)
            && settings.translationRoutingMode != .appleOfflineOnly
            && (!cascadeConfig.cascadeEnabledProviders.isEmpty || isAppleIntelligenceEnabledInCascade)
        )

        if shouldAttemptAI {
            let target = effectiveTarget
            let style = settings.selectedTranslationStyle
            let srcName = TranslatorLanguageOption.label(for: resolvedSource)
            let dstName = TranslatorLanguageOption.label(for: target)
            let uiLang = localizer.languageCode
            let contrastClause: String = {
                guard let draft = contrastDraft, !draft.isEmpty else { return "" }
                return "\nSTYLE VARIATION RULE: The user explicitly switched style to '\(style.rawValue)'. Ensure the phrasing and register clearly reflect '\(style.rawValue)' and visibly differ in stylistic tone from the previous draft (\"\(draft)\") while keeping the exact meaning."
            }()

            let systemPrompt: String = {
                if isSameLanguageRewrite {
                    return """
                    You are MacRay, a precision language stylist and editor.
                    The input text is already in \(dstName) (\(target)). Do NOT repeat it verbatim — rewrite, polish, and improve it naturally in \(dstName) (\(target)) using style '\(style.rawValue)': \(style.promptInstruction)
                    \(MacRayTranslationPromptPolicy.lexicalFidelityRule)\(contrastClause)
                    Fix any grammar/punctuation slips while preserving line breaks, formatting, code identifiers, and URLs. Output ONLY the rewritten text in \(dstName).
                    """
                }
                return """
                You are MacRay, a precision translator. Translate the user text from \(srcName) (\(resolvedSource)) into \(dstName) (\(target)).
                Style / tone (\(style.rawValue)): \(style.promptInstruction)
                \(MacRayTranslationPromptPolicy.lexicalFidelityRule)\(contrastClause)
                Preserve line breaks, formatting, code identifiers, and URLs cleanly. Output ONLY the translated text.
                """
            }()

            activeTranslationTask = Task { [weak self] in
                guard let self else { return }

                // Optional on-device-first tier: try Apple Intelligence before cloud cascade when configured
                if aiPosition == .beforeCloud && self.settings.preferredSingleAIProvider == nil {
                    do {
                        if let cleanOnDevice = try await self.runAppleIntelligenceWithTimeoutAndBusyRetry(
                            text: trimmed,
                            systemInstruction: systemPrompt,
                            temperature: style.recommendedTemperature
                        ) {
                            guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                            await self.handlePopoverTranslationSuccess(
                                sourceText: trimmed,
                                translatedText: cleanOnDevice,
                                resolvedSource: resolvedSource,
                                source: .appleIntelligence,
                                modelUsed: AppleIntelligenceService.defaultModelName,
                                generation: requestGeneration
                            )
                            return
                        }
                    } catch {
                        if Task.isCancelled { return }
                        let durationMs = self.elapsedTranslationMilliseconds()
                        await self.errorLogService.log(
                            .warn,
                            category: "Translator",
                            message: "provider=AppleIntelligence model=\(AppleIntelligenceService.defaultModelName) pair=\(resolvedSource)->\(target) chars=\(trimmed.count) status=fallback durationMs=\(durationMs) reason=\(error.localizedDescription)"
                        )
                    }
                }

                let (orderedCandidates, initialSkipped) = await self.translationRouter.orderedCascadeCandidates(for: cascadeConfig)
                var attemptedProviders: Set<MacRayAIProvider> = []
                var primaryFallbackReason: String?
                var primaryShortHint: String?
                var firstFailedProvider: (provider: MacRayAIProvider, reason: String)? = initialSkipped

                // Fast streaming path for the top healthy candidate when supported & within payload limits
                if let topCandidate = orderedCandidates.first,
                   let streamSpec = self.buildStreamingSpec(for: topCandidate) {
                    let eligibility = await self.translationRouter.checkProviderEligibility(
                        providerKey: streamSpec.providerKey,
                        providerDisplayName: streamSpec.providerDisplayName,
                        text: trimmed,
                        baseURL: streamSpec.baseURL,
                        model: streamSpec.model,
                        languageCode: uiLang
                    )
                    if eligibility.allowed {
                        attemptedProviders.insert(topCandidate.provider)
                        let req = MacRayAIRequest(
                            provider: streamSpec.provider,
                            apiKey: streamSpec.apiKey,
                            model: streamSpec.model,
                            baseURL: streamSpec.baseURL,
                            systemPrompt: systemPrompt,
                            userText: trimmed,
                            timeoutSeconds: trimmed.count >= 280 ? 12 : 8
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
                                    self.translatorEngineSource = streamSpec.engineBadge
                                }
                                self.isStreamingAI = false
                                let finalClean = streamedOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !finalClean.isEmpty {
                                    guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                                    await self.translationRouter.clearStatus(for: topCandidate.provider)
                                    self.applyVerificationUpdates([topCandidate.provider: .verified])
                                    await self.refreshProviderRuntimeSnapshot()
                                    let skippedHint: String? = {
                                        if let skipped = initialSkipped, skipped.provider != topCandidate.provider {
                                            return "\(skipped.provider.shortPillName) → \(topCandidate.provider.shortPillName)"
                                        }
                                        return nil
                                    }()
                                    await self.handlePopoverTranslationSuccess(
                                        sourceText: trimmed,
                                        translatedText: finalClean,
                                        resolvedSource: resolvedSource,
                                        source: streamSpec.engineBadge,
                                        fallbackShortHint: skippedHint,
                                        fallbackDetail: skippedHint,
                                        modelUsed: streamSpec.model,
                                        generation: requestGeneration
                                    )
                                    return
                                }
                                primaryFallbackReason = "\(streamSpec.providerDisplayName) returned empty response"
                                primaryShortHint = "\(streamSpec.providerDisplayName) empty"
                                if firstFailedProvider == nil {
                                    firstFailedProvider = (topCandidate.provider, uiLang == "ru" ? "пустой ответ" : "empty")
                                }
                                break
                            } catch {
                                self.isStreamingAI = false
                                if Task.isCancelled { return }
                                let parsed = self.parseStreamingError(
                                    error,
                                    providerDisplayName: streamSpec.providerDisplayName
                                )
                                if parsed.statusCode == 429,
                                   attempt == 0,
                                   let delay = parsed.retryAfterSeconds,
                                   delay > 0,
                                   delay <= 2.5 {
                                    let clampedDelay = max(0.6, min(delay, 2.5))
                                    try? await Task.sleep(nanoseconds: UInt64(clampedDelay * 1_000_000_000))
                                    continue
                                }
                                if let code = parsed.statusCode, [401, 402, 403, 404].contains(code) {
                                    self.applyVerificationUpdates([topCandidate.provider: .failed])
                                }
                                let recorded = await self.translationRouter.recordProviderFailure(
                                    providerKey: streamSpec.providerKey,
                                    providerDisplayName: streamSpec.providerDisplayName,
                                    statusCode: parsed.statusCode,
                                    serverMessage: parsed.message,
                                    retryAfterSeconds: parsed.retryAfterSeconds,
                                    languageCode: uiLang
                                )
                                primaryFallbackReason = recorded.fallbackReason
                                primaryShortHint = recorded.shortHint
                                if firstFailedProvider == nil {
                                    let reasonTag = (parsed.statusCode == 429)
                                        ? MacRayLocalizer.tr(languageCode: uiLang, en: "limit", ru: "лимит", th: "จำกัดความถี่")
                                        : (parsed.statusCode == 413
                                            ? MacRayLocalizer.tr(languageCode: uiLang, en: "size", ru: "объём", th: "ขนาด")
                                            : MacRayLocalizer.tr(languageCode: uiLang, en: "error", ru: "сбой", th: "ขัดข้อง"))
                                    firstFailedProvider = (topCandidate.provider, reasonTag)
                                }
                                break
                            }
                        }
                    } else {
                        attemptedProviders.insert(topCandidate.provider)
                        primaryFallbackReason = eligibility.fallbackReason
                        primaryShortHint = eligibility.shortHint
                        if firstFailedProvider == nil {
                            firstFailedProvider = (
                                topCandidate.provider,
                                MacRayLocalizer.tr(languageCode: uiLang, en: "limit/size", ru: "лимит/объём", th: "จำกัด/ขนาด")
                            )
                        }
                    }
                }

                // Cascade seamlessly to backup AI providers (Groq → Gemini → OpenRouter → Backups) skipping already-failed top candidate
                let cascadeOutcome: CascadeExecutionOutcome
                if cascadeConfig.cascadeEnabledProviders.isEmpty {
                    cascadeOutcome = CascadeExecutionOutcome()
                } else {
                    cascadeOutcome = await self.translationRouter.executeCascade(
                        systemPrompt: systemPrompt,
                        userText: trimmed,
                        config: cascadeConfig,
                        languageCode: uiLang,
                        skipProviders: attemptedProviders
                    )
                }
                guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }

                self.applyVerificationUpdates(cascadeOutcome.updatedVerificationStates)
                await self.refreshProviderRuntimeSnapshot()

                if let translated = cascadeOutcome.translatedText, !translated.isEmpty {
                    var backupHint = cascadeOutcome.fallbackShortHint
                    var backupDetail = cascadeOutcome.fallbackDetail
                    if backupHint == nil,
                       let skipped = firstFailedProvider,
                       let used = cascadeOutcome.usedProvider,
                       skipped.provider != used {
                        backupHint = "\(skipped.provider.shortPillName) → \(used.shortPillName)"
                        backupDetail = MacRayLocalizer.tr(
                            languageCode: uiLang,
                            en: "Auto-fallback: \(skipped.provider.shortPillName) (\(skipped.reason)) → \(used.shortPillName)",
                            ru: "Автопереход: \(skipped.provider.shortPillName) (\(skipped.reason)) → \(used.shortPillName)",
                            th: "สลับอัตโนมัติ: \(skipped.provider.shortPillName) (\(skipped.reason)) → \(used.shortPillName)"
                        )
                    }
                    if backupDetail != nil, let used = cascadeOutcome.usedProvider, let skipped = firstFailedProvider, skipped.provider != used {
                        let dedupKey = "cascade-ai:\(skipped.provider.rawValue)->\(used.rawValue)"
                        if await self.translationRouter.shouldEmitFallbackLog(dedupKey: dedupKey) {
                            await self.errorLogService.log(.info, category: "Translator", message: "Cascade failover \(skipped.provider.shortPillName) -> \(used.shortPillName) (\(skipped.reason))")
                        }
                    }
                    let usedModel = cascadeOutcome.usedProvider.map { self.settings.modelName(for: $0) }
                    await self.handlePopoverTranslationSuccess(
                        sourceText: trimmed,
                        translatedText: translated,
                        resolvedSource: resolvedSource,
                        source: cascadeOutcome.engineSource,
                        fallbackShortHint: backupHint,
                        fallbackDetail: backupDetail,
                        modelUsed: usedModel,
                        generation: requestGeneration
                    )
                } else {
                    // On-device Apple Intelligence offline AI fallback before Apple Offline Translation
                    var onDeviceFailureNote: String?
                    if aiPosition == .afterCloud {
                        do {
                            if let cleanOnDevice = try await self.runAppleIntelligenceWithTimeoutAndBusyRetry(
                                text: trimmed,
                                systemInstruction: systemPrompt,
                                temperature: style.recommendedTemperature
                            ) {
                                guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                                let fallbackShort: String? = {
                                    if let skipped = firstFailedProvider {
                                        return "\(skipped.provider.shortPillName) → Apple Intelligence"
                                    }
                                    if !cascadeConfig.cascadeEnabledProviders.isEmpty {
                                        return cascadeOutcome.fallbackShortHint ?? primaryShortHint
                                    }
                                    return nil
                                }()
                                let fallbackInfo: String? = {
                                    let combined = [primaryFallbackReason, cascadeOutcome.fallbackDetail]
                                        .compactMap { $0 }
                                        .joined(separator: "; ")
                                    return combined.isEmpty ? fallbackShort : combined
                                }()
                                await self.handlePopoverTranslationSuccess(
                                    sourceText: trimmed,
                                    translatedText: cleanOnDevice,
                                    resolvedSource: resolvedSource,
                                    source: .appleIntelligence,
                                    fallbackShortHint: fallbackShort,
                                    fallbackDetail: fallbackInfo,
                                    modelUsed: AppleIntelligenceService.defaultModelName,
                                    generation: requestGeneration
                                )
                                return
                            }
                        } catch {
                            if Task.isCancelled { return }
                            onDeviceFailureNote = "Apple Intelligence: \(error.localizedDescription)"
                            let durationMs = self.elapsedTranslationMilliseconds()
                            await self.errorLogService.log(
                                .warn,
                                category: "Translator",
                                message: "provider=AppleIntelligence model=\(AppleIntelligenceService.defaultModelName) pair=\(resolvedSource)->\(target) chars=\(trimmed.count) status=error durationMs=\(durationMs) reason=\(error.localizedDescription)"
                            )
                        }
                    }

                    guard !Task.isCancelled, self.translationGeneration == requestGeneration else { return }
                    let finalReason = [primaryFallbackReason, cascadeOutcome.fallbackDetail, onDeviceFailureNote]
                        .compactMap { $0 }
                        .joined(separator: "; ")
                    let finalHint = cascadeOutcome.fallbackShortHint ?? primaryShortHint
                    self.translatorFallbackShortHint = finalHint
                    self.translatorFallbackDetail = finalReason.isEmpty ? nil : finalReason
                    if !finalReason.isEmpty {
                        let dedupKey = "\(finalHint ?? "ai-fallback"):\(resolvedSource)->\(target)"
                        if await self.translationRouter.shouldEmitFallbackLog(dedupKey: dedupKey) {
                            let durationMs = self.elapsedTranslationMilliseconds()
                            await self.errorLogService.log(
                                .warn,
                                category: "Translator",
                                message: "provider=AppleOffline pair=\(resolvedSource)->\(target) chars=\(trimmed.count) status=fallback durationMs=\(durationMs) reason=\(finalReason)"
                            )
                        }
                    }
                    if isSameLanguageRewrite {
                        let polished = TextTransformEngine().polishPunctuationAndSpacing(trimmed)
                        await self.handlePopoverTranslationSuccess(
                            sourceText: trimmed,
                            translatedText: polished,
                            resolvedSource: resolvedSource,
                            source: .appleOffline,
                            fallbackShortHint: finalHint,
                            fallbackDetail: finalReason.isEmpty ? nil : finalReason,
                            generation: requestGeneration
                        )
                    } else {
                        self.triggerNativeAppleTranslationSession(sourceCode: resolvedSource, targetCode: target)
                    }
                }
            }
            return
        }

        if isSameLanguageRewrite {
            let polished = TextTransformEngine().polishPunctuationAndSpacing(trimmed)
            Task { [weak self] in
                await self?.handlePopoverTranslationSuccess(
                    sourceText: trimmed,
                    translatedText: polished,
                    resolvedSource: resolvedSource,
                    source: .appleOffline,
                    generation: requestGeneration
                )
            }
            return
        }

        triggerNativeAppleTranslationSession(
            sourceCode: resolvedSource,
            targetCode: effectiveTarget
        )
    }

    /// Runs on-device Apple Intelligence with busy/not-ready retry backoff and a hard timeout guard
    /// so local FoundationModels never hang the cascade or drop blank lines on multi-chunk inputs.
    private func runAppleIntelligenceWithTimeoutAndBusyRetry(
        text: String,
        systemInstruction: String,
        temperature: Double = 0.25
    ) async throws -> String? {
        var liveStatus = await AppleIntelligenceService.shared.status()
        self.appleIntelligenceStatus = liveStatus
        if liveStatus == .modelNotReady {
            try await Task.sleep(nanoseconds: 350_000_000)
            liveStatus = await AppleIntelligenceService.shared.status()
            self.appleIntelligenceStatus = liveStatus
        }
        guard liveStatus == .available else { return nil }

        let timeoutNanoseconds: UInt64 = text.count > 1_400 ? 32_000_000_000 : 18_000_000_000
        var lastError: Error?

        for attempt in 0..<2 {
            try Task.checkCancellation()
            do {
                let output = try await withThrowingTaskGroup(of: String.self) { group in
                    group.addTask {
                        try await AppleIntelligenceService.shared.transform(
                            text: text,
                            systemInstruction: systemInstruction,
                            temperature: temperature
                        )
                    }
                    group.addTask {
                        try await Task.sleep(nanoseconds: timeoutNanoseconds)
                        throw NSError(
                            domain: "MacRay.AppleIntelligence",
                            code: 408,
                            userInfo: [NSLocalizedDescriptionKey: "Apple Intelligence timed out"]
                        )
                    }
                    let first = try await group.next() ?? ""
                    group.cancelAll()
                    return first
                }
                let cleaned = output.trimmingCharacters(in: .whitespacesAndNewlines)
                return cleaned.isEmpty ? nil : cleaned
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                let desc = error.localizedDescription.lowercased()
                let isBusy = desc.contains("busy") || desc.contains("rate") || desc.contains("not ready") || desc.contains("timed out")
                if attempt == 0 && isBusy {
                    try await Task.sleep(nanoseconds: 450_000_000)
                    continue
                }
                throw error
            }
        }
        if let lastError { throw lastError }
        return nil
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

    private func elapsedTranslationMilliseconds() -> Int {
        guard let start = activeTranslationStartTime else { return 0 }
        return max(0, Int(round(Date().timeIntervalSince(start) * 1000)))
    }

    private func diagnosticModelName(for source: TranslationEngineSource, overrideModel: String? = nil) -> String {
        if let overrideModel, !overrideModel.isEmpty {
            return overrideModel
        }
        switch source {
        case .appleOffline:
            return "apple-translation"
        case .appleIntelligence:
            return AppleIntelligenceService.defaultModelName
        case .geminiAI:
            return settings.modelName(for: .gemini)
        case .aiProvider(let provider):
            return settings.modelName(for: provider)
        case .openAICompatible:
            return settings.openAIModel.isEmpty ? "openai-compatible" : settings.openAIModel
        }
    }

    public func handlePopoverTranslationSuccess(
        sourceText: String,
        translatedText: String,
        resolvedSource: String? = nil,
        source: TranslationEngineSource = .appleOffline,
        fallbackShortHint: String? = nil,
        fallbackDetail: String? = nil,
        modelUsed: String? = nil,
        refinementTag: String? = nil,
        generation: UInt64? = nil
    ) async {
        if let generation, generation != translationGeneration { return }
        let durationMs = elapsedTranslationMilliseconds()
        let src = resolvedSource ?? translatorDetectedSourceCode ?? settings.translationSourceLanguage
        translatorOutputText = translatedText
        translatorEngineSource = source
        if let fallbackShortHint {
            translatorFallbackShortHint = fallbackShortHint
            translatorFallbackDetail = fallbackDetail
        } else if source.isAIProvider {
            translatorFallbackShortHint = nil
            translatorFallbackDetail = nil
        }
        translatorStatusNote = nil
        isTranslatingInPopover = false
        let targetCode = settings.translationTargetLanguage
        let cleanSrc = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDst = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedModel = diagnosticModelName(for: source, overrideModel: modelUsed)
        activeTranslationModelUsed = resolvedModel
        let activeFallbackReason = fallbackShortHint ?? translatorFallbackShortHint
        let statusTag = (activeFallbackReason != nil) ? "fallback" : "ok"
        let toneTag = settings.selectedTranslationStyle.rawValue
        let refinePart = refinementTag.map { " refinement=\($0)" } ?? ""
        let fallbackPart = activeFallbackReason.map { " fallback=\($0)" } ?? ""
        await errorLogService.log(
            .info,
            category: "Translator",
            message: "provider=\(source.badgeTitle) model=\(resolvedModel) pair=\(src)->\(targetCode) chars=\(cleanSrc.count) outChars=\(cleanDst.count) tone=\(toneTag)\(refinePart) status=\(statusTag)\(fallbackPart) durationMs=\(durationMs)"
        )
        let isMeaningfulTranslation = !cleanSrc.isEmpty
            && !cleanDst.isEmpty
            && cleanSrc.caseInsensitiveCompare(cleanDst) != .orderedSame

        if isMeaningfulTranslation {
            lastCompletedSnapshot = (src, targetCode, cleanSrc, cleanDst)
            lastTranslatedSignature = (
                text: cleanSrc,
                source: settings.translationSourceLanguage,
                target: targetCode,
                tone: settings.selectedTranslationStyle.rawValue,
                mode: settings.translationRoutingMode,
                single: settings.preferredSingleAIProvider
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
        if autoBackTranslatePending && InlineSelectionBarController.shared.isVisible && inlinePopupMode == .reading && isMeaningfulTranslation {
            autoBackTranslatePending = false
            triggerInlineBackTranslation()
        } else {
            autoBackTranslatePending = false
        }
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
            let durationMs = elapsedTranslationMilliseconds()
            await errorLogService.log(
                .warn,
                category: "Translator",
                message: "provider=AppleOffline pair=\(settings.translationSourceLanguage)->\(settings.translationTargetLanguage) chars=\(sourceText.count) status=error durationMs=\(durationMs) reason=\(statusMsg)"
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

    public func openErrorLogFolder() {
        Task {
            let fileURL = await errorLogService.ensureLogFileExists()
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        }
    }

    public func copyErrorReportToClipboard() {
        Task {
            let activeCascade = configuredCascadeProviders.map { "\($0.shortPillName)(\(settings.modelName(for: $0)))" }.joined(separator: " -> ")
            let cascadeText: String = {
                switch (isAppleIntelligenceEnabledInCascade, settings.appleIntelligenceCascadePosition) {
                case (true, .beforeCloud):
                    return activeCascade.isEmpty ? "Apple Intelligence -> Apple Offline" : "Apple Intelligence -> \(activeCascade) -> Apple Offline"
                case (true, .afterCloud):
                    return activeCascade.isEmpty ? "Apple Intelligence -> Apple Offline" : "\(activeCascade) -> Apple Intelligence -> Apple Offline"
                default:
                    return activeCascade.isEmpty ? "Apple Offline" : "\(activeCascade) -> Apple Offline"
                }
            }()
            let providerSummary = "\(settings.translationRoutingMode.rawValue) [cascade: \(cascadeText); autoFallback: \(settings.autoFallbackOnLimit); appleIntelligence: \(appleIntelligenceStatus.rawValue)/\(settings.appleIntelligenceCascadePosition.rawValue)]"
            let themeSummary = "mode=\(settings.themeMode.rawValue) effective=\(isEffectiveDarkMode ? "dark" : "light") osDark=\(systemIsDarkMode)"
            let currentWinSize = StatusBarPopoverController.shared.currentSize
            let presentation = isFloatingPanelDetached ? "floatingPanel" : "popover"
            let windowSummary = "presentation=\(presentation) size=\(Int(round(currentWinSize.width)))x\(Int(round(currentWinSize.height))) pinned=\(isTranslatorPinned) expanded=\(isExpandedReadingMode)"
            let entitlementTag: String = {
                guard let ent = ecosystemEntitlement else { return "none" }
                return ent.isCurrentlyValid ? "proActive" : "free"
            }()
            let syncSummary = "mode=\(cloudSyncMode) iCloudEnabled=\(iCloudSyncEnabled) appleSignedIn=\(appleAuth.isSignedIn) dict=\(customDictionaryWords.count) history=\(translationHistory.count) entitlement=\(entitlementTag)"
            let report = await errorLogService.buildDiagnosticReport(
                appVersion: AppUpdateConfig.currentVersion,
                buildNumber: AppUpdateConfig.currentBuild,
                macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
                accessibilityGranted: permissions.accessibilityGranted,
                eventTapRunning: isEventTapRunning,
                hasGeminiKeyConfigured: hasGeminiAPIKey,
                maxLogLines: 80,
                bundleIdentifier: Bundle.main.bundleIdentifier ?? "com.kingkemal.macray",
                aiProviderSummary: providerSummary,
                themeSummary: themeSummary,
                windowSummary: windowSummary,
                syncSummary: syncSummary
            )
            await clipboardService.copyPlainText(report)
            if localizer.languageCode == "ru" {
                showToast("Диагностический отчёт скопирован в буфер ✓")
            } else if localizer.languageCode == "th" {
                showToast("คัดลอกรายงานการวินิจฉัยแล้ว ✓")
            } else {
                showToast("Diagnostic report copied to clipboard ✓")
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

        let capturedTarget = activeSelectionTarget
        let targetApp = lastExternalApplication

        if let target = capturedTarget {
            if let preflight = InlineSelectionReplacer.shared.preflightOutcome(for: target) {
                switch preflight {
                case .blockedPasswordField:
                    showToast(tr(en: "Replacement blocked in password field", ru: "Вставка заблокирована в поле пароля", th: "บล็อกการแทนที่ในช่องรหัสผ่าน"))
                    Task {
                        await errorLogService.log(
                            .info,
                            category: "InlineReplace",
                            message: "app=\(target.appName) editable=\(target.isEditable) chars=\(value.count) result=blockedPasswordField"
                        )
                    }
                    return
                case .readOnlyField:
                    Task {
                        await clipboardService.copyPlainText(value)
                        await errorLogService.log(
                            .info,
                            category: "InlineReplace",
                            message: "app=\(target.appName) editable=false chars=\(value.count) result=readOnlyField fallback=clipboard"
                        )
                        showToast(tr(en: "Read-only field — translation copied to clipboard ✓", ru: "Поле только для чтения — перевод скопирован в буфер ✓", th: "ช่องอ่านอย่างเดียว — คัดลอกคำแปลลงคลิปบอร์ดแล้ว ✓"))
                    }
                    return
                case .accessibilityDenied:
                    Task {
                        await clipboardService.copyPlainText(value)
                        showToast(tr(en: "Copied to clipboard (grant Accessibility for auto-paste)", ru: "Скопировано в буфер (выдайте Универсальный доступ для автовставки)", th: "คัดลอกแล้ว (เปิดสิทธิ์การช่วยการเข้าถึงเพื่อวางอัตโนมัติ)"))
                    }
                    return
                case .replaced, .selectionChanged, .clipboardBusy:
                    break
                }
            }
        }

        if !isTranslatorPinned {
            StatusBarPopoverController.shared.closePopover()
        }

        Task {
            let start = Date()
            if let target = capturedTarget {
                let outcome = await InlineSelectionReplacer.shared.replaceSelectionAsync(
                    with: value,
                    target: target,
                    activateTargetApp: true
                )
                let durationMs = max(0, Int(round(Date().timeIntervalSince(start) * 1000)))
                switch outcome {
                case .replaced:
                    activeSelectionTarget = nil
                    await errorLogService.log(
                        .info,
                        category: "InlineReplace",
                        message: "app=\(target.appName) editable=true chars=\(value.count) result=replaced durationMs=\(durationMs)"
                    )
                    return
                case .blockedPasswordField:
                    await errorLogService.log(
                        .info,
                        category: "InlineReplace",
                        message: "app=\(target.appName) editable=true chars=\(value.count) result=blockedPasswordField durationMs=\(durationMs)"
                    )
                    showToast(tr(en: "Replacement blocked in password field", ru: "Вставка заблокирована в поле пароля", th: "บล็อกการแทนที่ในช่องรหัสผ่าน"))
                    return
                case .readOnlyField:
                    await clipboardService.copyPlainText(value)
                    await errorLogService.log(
                        .info,
                        category: "InlineReplace",
                        message: "app=\(target.appName) editable=false chars=\(value.count) result=readOnlyField fallback=clipboard durationMs=\(durationMs)"
                    )
                    showToast(tr(en: "Read-only field — translation copied to clipboard ✓", ru: "Поле только для чтения — перевод скопирован в буфер ✓", th: "ช่องอ่านอย่างเดียว — คัดลอกคำแปลลงคลิปบอร์ดแล้ว ✓"))
                    return
                case .selectionChanged, .clipboardBusy, .accessibilityDenied:
                    await errorLogService.log(
                        .info,
                        category: "InlineReplace",
                        message: "app=\(target.appName) editable=true chars=\(value.count) result=\(outcome.rawValue) fallback=activateAppAndPaste durationMs=\(durationMs)"
                    )
                }
            }

            let pasted = await eventTapService.activateAppAndPaste(value, targetApp: targetApp)
            if !pasted {
                await clipboardService.copyPlainText(value)
                showToast(tr(en: "Copied to clipboard (grant Accessibility for auto-paste)", ru: "Скопировано в буфер (выдайте Универсальный доступ для автовставки)", th: "คัดลอกแล้ว (เปิดสิทธิ์การช่วยการเข้าถึงเพื่อวางอัตโนมัติ)"))
            }
        }
    }

    /// Captures the active selection in the focused external app, translates it via the configured
    /// AI cascade (or on-device Apple Intelligence), and replaces it cleanly in-place without
    /// opening the popover. Read-only fields copy to clipboard with a toast; password fields are blocked.
    public func translateAndReplaceSelectionInline() {
        guard !isReplacingSelectionInline else { return }

        if SystemSecureInputGuard().currentSnapshot().isProtectedPasswordContext {
            showToast(tr(en: "Blocked inside password field", ru: "Заблокировано в поле пароля", th: "ถูกบล็อกในช่องรหัสผ่าน"))
            Task {
                await errorLogService.log(.info, category: "InlineReplace", message: "inlineTranslate result=blockedPasswordField")
            }
            return
        }

        guard let target = InlineSelectionReplacer.shared.captureSelection(ignoreOwnProcess: true) else {
            showToast(tr(en: "Select text in an app to replace inline", ru: "Выделите текст в приложении для замены", th: "เลือกข้อความในแอปเพื่อแปลและแทนที่"))
            return
        }

        let trimmed = target.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        isReplacingSelectionInline = true
        HapticFeedback.light()

        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isReplacingSelectionInline = false }
            let start = Date()

            let resolvedSource = self.settings.translationSourceLanguage == "auto"
                ? TranslationRouterService.detectEffectiveSourceLanguage(
                    for: trimmed,
                    targetCode: self.settings.translationTargetLanguage
                )
                : self.settings.translationSourceLanguage
            var targetCode = self.settings.translationTargetLanguage
            if self.settings.translationSourceLanguage == "auto",
               resolvedSource == targetCode,
               let switched = TranslatorLanguageLogic.resolveBidirectionalTargetWhenAutoMatchesTarget(
                   text: trimmed,
                   detectedSource: resolvedSource,
                   currentTarget: targetCode,
                   primaryLanguageCode: self.settings.primaryLanguageCode,
                   secondaryLanguageCode: self.settings.secondaryLanguageCode
               ) {
                targetCode = switched
            }
            let style = self.settings.selectedTranslationStyle
            let srcName = TranslatorLanguageOption.label(for: resolvedSource)
            let dstName = TranslatorLanguageOption.label(for: targetCode)
            let systemPrompt = """
            You are MacRay, a precision translator. Translate the user text from \(srcName) (\(resolvedSource)) into \(dstName) (\(targetCode)).
            Style / tone (\(style.rawValue)): \(style.promptInstruction)
            \(MacRayTranslationPromptPolicy.lexicalFidelityRule)
            Preserve line breaks, formatting, code identifiers, and URLs cleanly. Output ONLY the translated text.
            """

            var translated: String?
            var usedLabel = "Apple Offline"
            let cascadeConfig = self.buildCurrentCascadeConfig()
            if self.settings.translationRoutingMode != .appleOfflineOnly && !cascadeConfig.cascadeEnabledProviders.isEmpty {
                let outcome = await self.translationRouter.executeCascade(
                    systemPrompt: systemPrompt,
                    userText: trimmed,
                    config: cascadeConfig,
                    languageCode: self.localizer.languageCode
                )
                self.applyVerificationUpdates(outcome.updatedVerificationStates)
                if let text = outcome.translatedText, !text.isEmpty {
                    translated = text
                    usedLabel = outcome.engineSource.badgeTitle
                }
            }

            if translated == nil,
               self.settings.translationRoutingMode != .appleOfflineOnly,
               self.settings.appleIntelligenceCascadePosition != .disabled {
                if let clean = try? await self.runAppleIntelligenceWithTimeoutAndBusyRetry(
                    text: trimmed,
                    systemInstruction: systemPrompt,
                    temperature: style.recommendedTemperature
                ) {
                    translated = clean
                    usedLabel = TranslationEngineSource.appleIntelligence.badgeTitle
                }
            }

            guard let finalText = translated, !finalText.isEmpty else {
                // Fall back to opening the popover so native Apple Offline Translation can run interactively
                self.activeSelectionTarget = target
                self.translatorSourceText = trimmed
                self.isShowingSettingsInWindow = false
                StatusBarPopoverController.shared.showPopover(state: self)
                self.triggerPopoverTranslation(finalizeHistory: true, force: true)
                return
            }

            let durationMs = max(0, Int(round(Date().timeIntervalSince(start) * 1000)))
            if !target.isEditable {
                await self.clipboardService.copyPlainText(finalText)
                await self.errorLogService.log(
                    .info,
                    category: "InlineReplace",
                    message: "inlineTranslate app=\(target.appName) editable=false chars=\(trimmed.count) outChars=\(finalText.count) provider=\(usedLabel) result=readOnlyField fallback=clipboard durationMs=\(durationMs)"
                )
                self.showToast(self.tr(en: "Read-only field — translation copied to clipboard ✓", ru: "Поле только для чтения — перевод скопирован в буфер ✓", th: "ช่องอ่านอย่างเดียว — คัดลอกคำแปลลงคลิปบอร์ดแล้ว ✓"))
                return
            }

            let outcome = await InlineSelectionReplacer.shared.replaceSelectionAsync(
                with: finalText,
                target: target,
                activateTargetApp: true
            )
            await self.errorLogService.log(
                .info,
                category: "InlineReplace",
                message: "inlineTranslate app=\(target.appName) editable=true chars=\(trimmed.count) outChars=\(finalText.count) provider=\(usedLabel) result=\(outcome.rawValue) durationMs=\(durationMs)"
            )
            switch outcome {
            case .replaced:
                HapticFeedback.medium()
            case .blockedPasswordField:
                self.showToast(self.tr(en: "Replacement blocked in password field", ru: "Вставка заблокирована в поле пароля", th: "บล็อกการแทนที่ในช่องรหัสผ่าน"))
            case .readOnlyField:
                await self.clipboardService.copyPlainText(finalText)
                self.showToast(self.tr(en: "Read-only field — translation copied to clipboard ✓", ru: "Поле только для чтения — перевод скопирован в буфер ✓", th: "ช่องอ่านอย่างเดียว — คัดลอกคำแปลลงคลิปบอร์ดแล้ว ✓"))
            case .selectionChanged, .clipboardBusy, .accessibilityDenied:
                await self.clipboardService.copyPlainText(finalText)
                self.showToast(self.tr(en: "Selection changed — translation copied to clipboard ✓", ru: "Выделение изменилось — перевод скопирован в буфер ✓", th: "ข้อความที่เลือกเปลี่ยนไป — คัดลอกคำแปลลงคลิปบอร์ดแล้ว ✓"))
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
        case .appleIntelligence: return .appleIntelligence
        case .geminiAI: return .gemini
        case .openAICompatible(let preset): return mappedOpenAICredentialRef(for: preset)
        case .aiProvider(let provider): return mappedCoreCredentialRef(for: provider) ?? .groq
        }
    }

    public func bootstrapEcosystemSync() async {
        let start = Date()
        appleAuth.restoreCachedSession()
        await appleAuth.refreshCredentialState()

        // Sync free/core 3-provider keys (Groq, Gemini, OpenRouter) seamlessly from iCloud Keychain if present
        var restoredKeyCount = 0
        for provider in MacRayAIProvider.freeProviders {
            guard let ref = mappedCoreCredentialRef(for: provider), ref.supportsCloudSync else { continue }
            if KeychainStore.loadProviderKey(for: provider, legacyOpenAIPreset: settings.openAIPreset) == nil,
               let synced = SynchronizableKeychainStore.shared.loadAPIKey(for: ref),
               !synced.isEmpty {
                if KeychainStore.saveProviderKey(synced, for: provider) {
                    restoredKeyCount += 1
                }
            }
        }
        refreshConfiguredProviderKeyFlags()

        cloudSyncMode = await CloudSyncEngine.shared.start()
        await syncEcosystemSnapshot(trigger: "bootstrap")
        let durationMs = max(0, Int(round(Date().timeIntervalSince(start) * 1000)))
        await errorLogService.log(
            .info,
            category: "Core/Sync",
            message: "bootstrap complete mode=\(cloudSyncMode) appleSignedIn=\(appleAuth.isSignedIn) restoredKeys=\(restoredKeyCount) durationMs=\(durationMs)"
        )
    }

    public func syncEcosystemNow() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let start = Date()
            self.isSyncingCloud = true
            defer { self.isSyncingCloud = false }
            await CloudSyncEngine.shared.fetchNow()
            await self.syncEcosystemSnapshot(trigger: "manual")
            let durationMs = max(0, Int(round(Date().timeIntervalSince(start) * 1000)))
            await self.errorLogService.log(
                .info,
                category: "Core/Sync",
                message: "manualSync complete mode=\(self.cloudSyncMode) durationMs=\(durationMs)"
            )
            self.showToast(self.tr(en: "Ecosystem sync complete ✓", ru: "Синхронизация завершена ✓", th: "ซิงค์ข้อมูลเสร็จสมบูรณ์ ✓"))
        }
    }

    public func signInWithApple() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.appleAuth.signIn()
            if let err = self.appleAuth.lastErrorMessage {
                await self.errorLogService.log(.warn, category: "Core/Sync", message: "appleAuth signIn failed: \(err)")
                self.showToast(err)
            } else if self.appleAuth.isSignedIn {
                await self.errorLogService.log(.info, category: "Core/Sync", message: "appleAuth signedIn=true")
                await self.syncEcosystemSnapshot(trigger: "appleSignIn")
            }
        }
    }

    public func signOutFromApple() {
        appleAuth.signOut()
        ecosystemEntitlement = nil
        Task {
            await self.errorLogService.log(.info, category: "Core/Sync", message: "appleAuth signedOut=true")
        }
    }

    private func syncEcosystemSnapshot(trigger: String = "snapshot") async {
        let start = Date()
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
        lastEcosystemSyncDate = Date()

        let durationMs = max(0, Int(round(Date().timeIntervalSince(start) * 1000)))
        let proStatus: String = {
            guard let ent = ecosystemEntitlement else { return "none" }
            return ent.isCurrentlyValid ? "proActive" : "free"
        }()
        await errorLogService.log(
            .info,
            category: "Core/Sync",
            message: "snapshot trigger=\(trigger) mode=\(cloudSyncMode) dict=\(customDictionaryWords.count) history=\(translationHistory.count) tones=\(availableTonePresets.count) entitlement=\(proStatus) durationMs=\(durationMs)"
        )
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
                    showToast(tr(en: "Backup exported successfully", ru: "Резервная копия сохранена", th: "ส่งออกข้อมูลสำรองเรียบร้อยแล้ว"))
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
                showToast(tr(en: "Backup imported successfully", ru: "Резервная копия восстановлена", th: "นำเข้าข้อมูลสำรองเรียบร้อยแล้ว"))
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

    public func fetchRecentLogLines(errorsOnly: Bool = false, limit: Int = 80) async -> [String] {
        await errorLogService.recentLines(limit: limit, errorsAndWarningsOnly: errorsOnly)
    }

    public func clearErrorLogs() async {
        HapticFeedback.light()
        await errorLogService.clearLogs()
        showToast(tr(en: "Diagnostics log cleared", ru: "Лог диагностики очищен", th: "ล้างบันทึกการวินิจฉัยแล้ว"))
    }

    /// Converts keyboard layout (`EN ↔ RU` / configured primary ↔ secondary layouts) across `translatorSourceText`
    /// using `TextTransformEngine` and immediately triggers fresh translation.
    public func convertTranslatorInputKeyboardLayout() {
        let raw = translatorSourceText
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        HapticFeedback.light()
        let engine = TextTransformEngine()
        let pTable = layoutMapper.buildTable(forLanguageCode: settings.primaryLanguageCode) ?? KeyboardLayoutMapper.referenceUSLayout
        let sTable = layoutMapper.buildTable(forLanguageCode: settings.secondaryLanguageCode) ?? KeyboardLayoutMapper.referenceRussianLayout
        let (converted, _) = engine.convertWord(raw, primaryTable: pTable, secondaryTable: sTable)
        guard converted != raw else { return }
        translatorSourceText = converted
        triggerPopoverTranslation(finalizeHistory: true, force: true, clearStaleOutput: true)
    }

    /// Polishes punctuation, quotation marks, brackets, and duplicate whitespace in `translatorSourceText`
    /// (and `translatorOutputText` if present) without prefix stubs.
    public func polishTranslatorInputPunctuation() {
        let engine = TextTransformEngine()
        let rawSrc = translatorSourceText
        let rawOut = translatorOutputText
        guard !rawSrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        HapticFeedback.light()
        let polishedSrc = engine.polishPunctuationAndSpacing(rawSrc)
        let changedSrc = (polishedSrc != rawSrc)
        if changedSrc {
            translatorSourceText = polishedSrc
        }
        if !rawOut.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translatorOutputText = engine.polishPunctuationAndSpacing(rawOut)
        }
        if changedSrc {
            triggerPopoverTranslation(finalizeHistory: true, force: true)
        }
        showToast(tr(en: "Punctuation & spacing polished ✓", ru: "Пунктуация и пробелы вычищены ✓", th: "จัดวรรคตอนและช่องว่างเรียบร้อยแล้ว ✓"))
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
