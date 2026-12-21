import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI

private final class FloatingTranslatorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        StatusBarPopoverController.shared.handleEscapeKey()
    }
}

/// Manages the native macOS Menu Bar `NSStatusItem`, anchored `NSPopover` (`760×410` default, `720×370` min),
/// detachable corner-resizable Liquid Glass floating `NSPanel`, smooth auto-growing height/width for long texts,
/// explicit Light/Dark/System appearance control, and `⌘⇧F` ~84% screen expand mode.
@MainActor
public final class StatusBarPopoverController: NSObject, NSPopoverDelegate, NSWindowDelegate {
    public static let shared = StatusBarPopoverController()

    public static let minSize = NSSize(width: TranslatorWindowSizer.minSize.width, height: TranslatorWindowSizer.minSize.height)
    public static let defaultTranslatorSize = NSSize(width: TranslatorWindowSizer.compactSize.width, height: TranslatorWindowSizer.compactSize.height)
    public static let maxSize = NSSize(width: 1440, height: 1000)

    private var statusItem: NSStatusItem?
    private let popover: NSPopover
    private var floatingPanel: FloatingTranslatorPanel?
    private weak var appState: MacRayAppState?
    private var currentContentSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    private var userPreferredBaselineSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    private var preExpandSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    private var preSettingsSize: NSSize?
    private var savedFloatingPanelOrigin: NSPoint?
    private var programmaticResizeDepth: Int = 0
    private var isProgrammaticResize: Bool { programmaticResizeDepth > 0 }
    private var isUserActivelyResizing: Bool = false
    private var currentThemeMode: MacRayThemeMode = .system
    private var currentSystemIsDark: Bool = MacRayAppState.readSystemIsDarkMode()
    private var lastAppliedAppearanceName: NSAppearance.Name?
    private var lastAppliedThemeMode: MacRayThemeMode?
    private var interactiveResizeStartSize: NSSize?
    private var interactiveResizeStartTime: Date?
    private var isClosingWithAnimation: Bool = false
    private var isTransitioningPresentationMode: Bool = false
    private var isExplicitClose: Bool = false
    private var wasDetachedBeforeExpand: Bool = false
    private var presentationGeneration: UInt64 = 0
    private var lastLoggedAutoSize: NSSize?
    private var autoSizeLogDebounceTask: Task<Void, Never>?
    nonisolated(unsafe) private var themeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var resignActiveObserver: NSObjectProtocol?
    nonisolated(unsafe) private var workspaceActivateObserver: NSObjectProtocol?
    nonisolated(unsafe) private var workspaceSpaceObserver: NSObjectProtocol?
    nonisolated(unsafe) private var outsideClickMonitor: Any?

    private override init() {
        self.popover = NSPopover()
        super.init()
        popover.appearance = nil
        popover.animates = true
        popover.behavior = .transient
        popover.contentSize = Self.defaultTranslatorSize
        popover.delegate = self

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleAppDidResignActive()
            }
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        workspaceActivateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let activatedPID = app?.processIdentifier, activatedPID != ownPID else { return }
            MainActor.assumeIsolated {
                self?.handleAppDidResignActive()
            }
        }

        workspaceSpaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleAppDidResignActive()
            }
        }

        themeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentSystemIsDark = MacRayAppState.readSystemIsDarkMode()
                self.refreshPopoverAppearanceImmediately(animated: true)
            }
        }
    }

    deinit {
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
        }
        if let workspaceActivateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceActivateObserver)
        }
        if let workspaceSpaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceSpaceObserver)
        }
        if let themeObserver {
            DistributedNotificationCenter.default().removeObserver(themeObserver)
        }
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
        }
    }

    private func logWindowEvent(_ message: String) {
        guard let logger = appState?.errorLogService else { return }
        Task {
            await logger.log(.info, category: "Window/Resize", message: message)
        }
    }

    private func formatSize(_ size: NSSize) -> String {
        "\(Int(round(size.width)))x\(Int(round(size.height)))"
    }

    private func concreteNSAppearance(for mode: MacRayThemeMode, systemIsDark: Bool) -> NSAppearance? {
        let useDark = mode.resolvesToDark(systemIsDark: systemIsDark)
        return NSAppearance(named: useDark ? .darkAqua : .aqua)
    }

    public func applyThemeMode(_ mode: MacRayThemeMode, systemIsDark: Bool? = nil, animated: Bool = false) {
        currentThemeMode = mode
        if let systemIsDark {
            currentSystemIsDark = systemIsDark
        } else {
            currentSystemIsDark = MacRayAppState.readSystemIsDarkMode()
        }
        refreshPopoverAppearanceImmediately(animated: animated)
    }

    private func applyFadeTransitionIfVisible(to view: NSView?) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        guard let view, view.window?.isVisible == true else { return }
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.18
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(fade, forKey: "macray.themeCrossfade")
    }

    private enum StatusBarIconBadgeState: Equatable {
        case active
        case paused
        case needsAttention
    }

    /// Synchronizes AppKit `NSAppearance` across MacRay's own popover, floating panel, and inline overlay
    /// WITHOUT overriding `NSApp.appearance` or `statusItem.button.appearance` — so macOS's system Menu Bar
    /// always tints the template status-bar icon with full native contrast on both light and dark wallpapers.
    private func refreshPopoverAppearanceImmediately(animated: Bool = false) {
        let concrete = concreteNSAppearance(for: currentThemeMode, systemIsDark: currentSystemIsDark)

        let appearanceChanged = (lastAppliedAppearanceName != concrete?.name)
        let modeChanged = (lastAppliedThemeMode != currentThemeMode)
        guard appearanceChanged || modeChanged else { return }
        lastAppliedAppearanceName = concrete?.name
        lastAppliedThemeMode = currentThemeMode

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if animated && appearanceChanged {
            applyFadeTransitionIfVisible(to: popover.contentViewController?.view)
            applyFadeTransitionIfVisible(to: floatingPanel?.contentView)
        }

        // Crucial: keep NSApp.appearance and statusItem.button.appearance `nil` so NSStatusBar
        // never paints pale `.darkAqua` white template ink on top of a light macOS menu bar!
        if NSApp.appearance != nil {
            NSApp.appearance = nil
        }
        statusItem?.button?.appearance = nil

        if popover.appearance?.name != concrete?.name {
            popover.appearance = concrete
        }
        if let view = popover.contentViewController?.view {
            if view.appearance?.name != concrete?.name {
                view.appearance = concrete
            }
            if view.window?.appearance?.name != concrete?.name {
                view.window?.appearance = concrete
            }
            if appearanceChanged {
                view.needsDisplay = true
            }
        }
        if let panel = floatingPanel {
            if panel.appearance?.name != concrete?.name {
                panel.appearance = concrete
            }
            if panel.contentView?.appearance?.name != concrete?.name {
                panel.contentView?.appearance = concrete
            }
            if appearanceChanged {
                panel.contentView?.needsDisplay = true
            }
        }
        let statusBarWindow = statusItem?.button?.window
        for window in NSApp.windows where window !== floatingPanel
            && window !== popover.contentViewController?.view.window
            && window !== statusBarWindow
            && !String(describing: type(of: window)).contains("StatusBar") {
            if window.appearance?.name != concrete?.name {
                window.appearance = concrete
            }
            if window.contentView?.appearance?.name != concrete?.name {
                window.contentView?.appearance = concrete
            }
            if appearanceChanged && window.isVisible {
                window.contentView?.needsDisplay = true
            }
        }

        InlineSelectionBarController.shared.applyAppearance(concrete, animated: animated && appearanceChanged)

        if let concrete, let dynamicIcon = NSImage(named: "MacRayBrandIcon") {
            let renderedDockIcon = NSImage(size: NSSize(width: 512, height: 512))
            renderedDockIcon.lockFocus()
            concrete.performAsCurrentDrawingAppearance {
                dynamicIcon.draw(in: NSRect(x: 0, y: 0, width: 512, height: 512))
            }
            renderedDockIcon.unlockFocus()
            NSApp.applicationIconImage = renderedDockIcon
        }

        CATransaction.commit()
    }

    public var isShown: Bool {
        popover.isShown || (floatingPanel?.isVisible ?? false)
    }

    public var isFloatingPanelVisible: Bool {
        floatingPanel?.isVisible == true
    }

    public func install(state: MacRayAppState) {
        self.appState = state
        self.currentThemeMode = state.settings.themeMode
        self.currentSystemIsDark = state.systemIsDarkMode

        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                button.target = self
                button.action = #selector(handleStatusItemClick(_:))
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            statusItem = item
        }

        ensureHostingController(state: state)
        refreshPopoverAppearanceImmediately()
        refreshStatusItem(from: state)
    }

    private func makeRootHostingController(state: MacRayAppState, cornerRadius: CGFloat = 0) -> NSHostingController<MenuBarPopoverView> {
        let rootView = MenuBarPopoverView(state: state)
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        if cornerRadius > 0 {
            hostingController.view.layer?.cornerRadius = cornerRadius
            hostingController.view.layer?.masksToBounds = true
        }
        return hostingController
    }

    private func ensureHostingController(state: MacRayAppState) {
        if !(floatingPanel?.isVisible ?? false), floatingPanel?.contentViewController != nil {
            floatingPanel?.contentViewController = nil
        }
        if popover.contentViewController == nil {
            popover.contentViewController = makeRootHostingController(state: state)
            popover.contentSize = currentContentSize
        }
    }

    public func refreshStatusItem(from state: MacRayAppState) {
        guard let button = statusItem?.button else { return }
        button.appearance = nil
        button.appearsDisabled = false
        button.alphaValue = 1.0
        button.contentTintColor = nil
        button.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .bold)

        let image: NSImage
        let tooltip: String
        if state.isInSecurePasswordField {
            let sym = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "MacRay Protected")
            let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .bold)
            image = sym?.withSymbolConfiguration(cfg) ?? Self.makeCrispStatusBarTemplateIcon(badgeState: .paused)
            image.isTemplate = true
            tooltip = state.t("menubar.status.secure")
        } else if !state.permissions.accessibilityGranted || (!state.isEventTapRunning && state.settings.isMasterEnabled) {
            image = Self.makeCrispStatusBarTemplateIcon(badgeState: .needsAttention)
            tooltip = state.t("menubar.status.noAccess")
        } else if !state.settings.isMasterEnabled {
            image = Self.makeCrispStatusBarTemplateIcon(badgeState: .paused)
            tooltip = state.t("menubar.status.paused")
        } else {
            image = Self.makeCrispStatusBarTemplateIcon(badgeState: .active)
            tooltip = state.t("menubar.status.active")
        }

        button.image = image
        button.toolTip = tooltip
        button.imageScaling = .scaleProportionallyDown
        button.imagePosition = state.settings.showLayoutBadgeInMenuBar ? .imageLeading : .imageOnly
        button.title = state.settings.showLayoutBadgeInMenuBar ? " \(state.activeLayoutBadge)" : ""
    }

    /// Renders a pure vector `18×18 pt` macOS template icon (`isTemplate = true`) using 100% opaque
    /// `NSColor.black` strokes (`1.55 pt`) and `.clear` alpha cutouts (zero white or translucent gray fills),
    /// guaranteeing razor-sharp dark ink on light/translucent menu bars and crisp white ink on dark menu bars.
    private static func makeCrispStatusBarTemplateIcon(badgeState: StatusBarIconBadgeState) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            let stroke: CGFloat = 1.55

            // 1. Back dialogue bubble (top-left)
            NSColor.black.setStroke()
            let backRect = NSRect(x: 1.4, y: 1.8, width: 9.8, height: 8.0)
            let backBody = NSBezierPath(roundedRect: backRect, xRadius: 2.4, yRadius: 2.4)
            backBody.lineWidth = stroke
            backBody.stroke()

            let backTail = NSBezierPath()
            backTail.move(to: NSPoint(x: 3.1, y: 9.6))
            backTail.line(to: NSPoint(x: 2.3, y: 11.7))
            backTail.line(to: NSPoint(x: 4.9, y: 9.8))
            backTail.close()
            NSColor.black.setFill()
            backTail.fill()

            // 2. Clean alpha gap cutout around front bubble (never white fill — pure transparency for template mask)
            let frontRect = NSRect(x: 5.5, y: 5.8, width: 11.1, height: 9.1)
            let frontBody = NSBezierPath(roundedRect: frontRect, xRadius: 2.5, yRadius: 2.5)
            cg.saveGState()
            cg.setBlendMode(.clear)
            let haloBody = NSBezierPath(roundedRect: frontRect.insetBy(dx: -1.15, dy: -1.15), xRadius: 3.2, yRadius: 3.2)
            haloBody.fill()
            cg.restoreGState()

            // 3. Front translation bubble + tail
            NSColor.black.setStroke()
            frontBody.lineWidth = stroke
            frontBody.stroke()

            let frontTail = NSBezierPath()
            frontTail.move(to: NSPoint(x: 13.0, y: 14.8))
            frontTail.line(to: NSPoint(x: 15.2, y: 16.8))
            frontTail.line(to: NSPoint(x: 15.0, y: 14.6))
            frontTail.close()
            NSColor.black.setFill()
            frontTail.fill()

            // 4. Crisp bidirectional exchange arrows (⇄) inside front bubble
            let cx = frontRect.midX
            let cy = frontRect.midY
            let half: CGFloat = 2.95
            let dy: CGFloat = 1.65
            let arrows = NSBezierPath()
            arrows.lineWidth = 1.35
            arrows.lineCapStyle = .round
            arrows.lineJoinStyle = .round

            arrows.move(to: NSPoint(x: cx - half, y: cy - dy))
            arrows.line(to: NSPoint(x: cx + half, y: cy - dy))
            arrows.move(to: NSPoint(x: cx + half - 1.35, y: cy - dy - 1.15))
            arrows.line(to: NSPoint(x: cx + half, y: cy - dy))
            arrows.line(to: NSPoint(x: cx + half - 1.35, y: cy - dy + 1.15))

            arrows.move(to: NSPoint(x: cx + half, y: cy + dy))
            arrows.line(to: NSPoint(x: cx - half, y: cy + dy))
            arrows.move(to: NSPoint(x: cx - half + 1.35, y: cy + dy - 1.15))
            arrows.line(to: NSPoint(x: cx - half, y: cy + dy))
            arrows.line(to: NSPoint(x: cx - half + 1.35, y: cy + dy + 1.15))
            arrows.stroke()

            // 5. Optional high-contrast status badge (attention dot or pause bars) with alpha halo
            switch badgeState {
            case .active:
                break
            case .needsAttention:
                let dotRect = NSRect(x: 13.1, y: 1.0, width: 3.9, height: 3.9)
                cg.saveGState()
                cg.setBlendMode(.clear)
                NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.1, dy: -1.1)).fill()
                cg.restoreGState()
                NSColor.black.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            case .paused:
                let badgeBox = NSRect(x: 12.2, y: 0.7, width: 5.0, height: 4.8)
                cg.saveGState()
                cg.setBlendMode(.clear)
                NSBezierPath(roundedRect: badgeBox.insetBy(dx: -0.9, dy: -0.9), xRadius: 1.5, yRadius: 1.5).fill()
                cg.restoreGState()
                NSColor.black.setFill()
                NSBezierPath(roundedRect: NSRect(x: 12.7, y: 1.0, width: 1.45, height: 4.2), xRadius: 0.6, yRadius: 0.6).fill()
                NSBezierPath(roundedRect: NSRect(x: 15.1, y: 1.0, width: 1.45, height: 4.2), xRadius: 0.6, yRadius: 0.6).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard let state = appState else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            presentStatusItemContextMenu(state: state)
            return
        }
        togglePopover(state: state)
    }

    public func handleEscapeKey() {
        if let state = appState, state.isAnyTranslationRequestActive {
            state.cancelActiveTranslationRequest(reason: "windowEscape")
            return
        }
        closePopover()
    }

    private func presentStatusItemContextMenu(state: MacRayAppState) {
        let menu = NSMenu()
        let trKey = state.settings.translateHotkey.displayString
        let barKey = state.settings.inlineBarHotkey.displayString

        let openItem = NSMenuItem(
            title: state.tr(
                en: "Open Translator (\(trKey))",
                ru: "Открыть переводчик (\(trKey))",
                th: "เปิดหน้าต่างแปลภาษา (\(trKey))"
            ),
            action: #selector(handleMenuOpenTranslator),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let inlineBarItem = NSMenuItem(
            title: state.tr(
                en: "Inline Bar & Replace (\(barKey))",
                ru: "Инлайн-панель у выделения (\(barKey))",
                th: "แถบแปลข้างข้อความที่เลือก (\(barKey))"
            ),
            action: #selector(handleMenuShowInlineBar),
            keyEquivalent: ""
        )
        inlineBarItem.target = self
        menu.addItem(inlineBarItem)

        let inlineReadItem = NSMenuItem(
            title: state.tr(
                en: "Reading & Back-Translation",
                ru: "Чтение и обратный перевод",
                th: "โหมดอ่านและแปลย้อนกลับ"
            ),
            action: #selector(handleMenuShowInlineRead),
            keyEquivalent: ""
        )
        inlineReadItem.target = self
        menu.addItem(inlineReadItem)

        menu.addItem(.separator())

        let toggleEngineItem = NSMenuItem(
            title: state.settings.isMasterEnabled
                ? state.tr(en: "Pause Auto-Switch", ru: "Приостановить автопереключение", th: "พักการสลับภาษาอัตโนมัติ")
                : state.tr(en: "Resume Auto-Switch", ru: "Возобновить автопереключение", th: "เปิดการสลับภาษาอัตโนมัติ"),
            action: #selector(handleMenuToggleEngine),
            keyEquivalent: ""
        )
        toggleEngineItem.target = self
        menu.addItem(toggleEngineItem)

        let settingsItem = NSMenuItem(
            title: "\(state.t("menubar.action.openSettingsShort"))…",
            action: #selector(handleMenuOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: state.t("menubar.action.quit"),
            action: #selector(handleMenuQuitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        if let button = statusItem?.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
        }
    }

    @objc private func handleMenuToggleEngine() {
        guard let state = appState else { return }
        state.settings.isMasterEnabled.toggle()
        state.persistSettings()
    }

    @objc private func handleMenuOpenTranslator() {
        guard let state = appState else { return }
        state.openQuickTranslator()
    }

    @objc private func handleMenuShowInlineBar() {
        guard let state = appState else { return }
        state.showInlineSelectionBar(mode: .translateAndAct)
    }

    @objc private func handleMenuShowInlineRead() {
        guard let state = appState else { return }
        state.showInlineSelectionBar(mode: .reading, autoBackTranslate: true)
    }

    @objc private func handleMenuOpenSettings() {
        guard let state = appState else { return }
        if state.settings.hasCompletedOnboarding {
            state.showOnboarding = false
        }
        state.isShowingSettingsInWindow = true
        showPopover(state: state, preserveSettingsView: true)
    }

    @objc private func handleMenuQuitApp() {
        NSApp.terminate(nil)
    }

    public func togglePopover(state: MacRayAppState) {
        if isShown {
            closePopover()
        } else {
            showPopover(state: state, preserveSettingsView: false)
        }
    }

    private func beginProgrammaticResize() {
        programmaticResizeDepth += 1
    }

    private func endProgrammaticResize() {
        programmaticResizeDepth = max(0, programmaticResizeDepth - 1)
    }

    /// Coordinates clean focus release and dismissal when MacRay loses active status (`didResignActive`,
    /// `NSWorkspace.didActivateApplicationNotification` for external apps, Space switch, or outside click):
    /// - Unpinned (`!isTranslatorPinned`): resets `isShowingSettingsInWindow = false`, restores `.transient`,
    ///   closes any shown `NSPopover`, and hides any unpinned `floatingPanel` without ghost animations.
    /// - Pinned (`isTranslatorPinned`): keeps the window visible on screen while resigning key-window status
    ///   so MacRay never steals keyboard focus from the newly active external app.
    public func handleAppDidResignActive() {
        guard let state = appState else { return }
        let decision = TranslatorWindowFocusPolicy.evaluateDeactivation(
            isPinned: state.isTranslatorPinned,
            hasModalWindow: NSApp.modalWindow != nil,
            isTransitioningPresentation: isTransitioningPresentationMode,
            isShowingSettingsInWindow: state.isShowingSettingsInWindow,
            isPopoverShown: popover.isShown,
            isFloatingPanelVisible: floatingPanel?.isVisible == true
        )

        if decision.shouldResignKeyWithoutClosing {
            syncPopoverBehavior(for: state)
            if let panel = floatingPanel, panel.isKeyWindow {
                panel.resignKey()
            }
            if let popWin = popover.contentViewController?.view.window, popWin.isKeyWindow {
                popWin.resignKey()
            }
            return
        }

        guard decision.shouldResetSettings || decision.shouldClosePopover || decision.shouldHideFloatingPanel || decision.useTransientPopoverBehavior else {
            return
        }

        if decision.shouldClosePopover || decision.shouldHideFloatingPanel {
            presentationGeneration &+= 1
            removeOutsideClickMonitor()
            isClosingWithAnimation = false
            isExplicitClose = true
        }

        if decision.shouldClosePopover {
            popover.behavior = .transient
            popover.close()
        }

        if decision.shouldHideFloatingPanel, let panel = floatingPanel {
            savedFloatingPanelOrigin = panel.frame.origin
            applyFloatingPanelLevel(panel, pinned: false)
            panel.orderOut(nil)
        }

        isExplicitClose = false

        if decision.shouldClosePopover || decision.shouldHideFloatingPanel {
            state.isPopoverContentExpanded = false
        }

        if decision.shouldResetSettings && state.isShowingSettingsInWindow {
            state.isShowingSettingsInWindow = false
        }
        if !state.isTranslatorPinned && state.settings.hasCompletedOnboarding && state.showOnboarding {
            state.showOnboarding = false
        }

        syncPopoverBehavior(for: state)
    }

    /// Holds the anchored popover open ONLY when explicitly pinned (`📌`) or when an in-app modal file panel
    /// (`NSOpenPanel` / `NSSavePanel`) is active. Unpinned popovers always remain `.transient` so clicking
    /// into another app closes them cleanly while preserving typed text in `MacRayAppState`.
    public func shouldHoldPopoverOpen(for state: MacRayAppState) -> Bool {
        TranslatorWindowFocusPolicy.shouldHoldPopoverOpen(
            isPinned: state.isTranslatorPinned,
            hasModalWindow: NSApp.modalWindow != nil
        )
    }

    public func syncPopoverBehavior(for state: MacRayAppState) {
        popover.behavior = shouldHoldPopoverOpen(for: state) ? .applicationDefined : .transient
        if let panel = floatingPanel {
            applyFloatingPanelLevel(panel, pinned: state.isTranslatorPinned)
        }
        if isShown && !state.isTranslatorPinned {
            if outsideClickMonitor == nil {
                installOutsideClickMonitor()
            }
        } else if state.isTranslatorPinned || !isShown {
            removeOutsideClickMonitor()
        }
    }

    private func applyFloatingPanelLevel(_ panel: FloatingTranslatorPanel, pinned: Bool) {
        panel.isFloatingPanel = pinned
        panel.level = pinned ? .floating : .normal
        panel.collectionBehavior = pinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.moveToActiveSpace, .fullScreenAuxiliary]
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self,
                      self.isShown,
                      !self.isTransitioningPresentationMode,
                      NSApp.modalWindow == nil,
                      let state = self.appState,
                      !state.isTranslatorPinned else { return }
                let mouse = NSEvent.mouseLocation
                if let btnWin = self.statusItem?.button?.window, btnWin.frame.contains(mouse) {
                    return
                }
                if NSApp.windows.contains(where: { $0.isVisible && $0.frame.contains(mouse) }) {
                    return
                }
                self.handleAppDidResignActive()
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
    }

    /// Synchronizes window/popover dimensions when entering or leaving Settings/Onboarding, without running
    /// ghost animations on closed windows or clobbering `⌘⇧F` expanded reading dimensions.
    public func syncSizeForContentMode(state: MacRayAppState, animated: Bool = true) {
        let isSettingsOrOnboarding = state.isShowingSettingsInWindow || state.showOnboarding
        let activeSize = currentSize
        let resolved = TranslatorWindowFocusPolicy.resolveContentModeSize(
            isSettingsOrOnboarding: isSettingsOrOnboarding,
            isExpandedReadingMode: state.isExpandedReadingMode,
            currentSize: CGSize(width: activeSize.width, height: activeSize.height),
            baselineSize: CGSize(width: userPreferredBaselineSize.width, height: userPreferredBaselineSize.height),
            preSettingsSize: preSettingsSize.map { CGSize(width: $0.width, height: $0.height) },
            languageCode: state.localizer.languageCode
        )
        preSettingsSize = resolved.updatedPreSettingsSize.map { NSSize(width: $0.width, height: $0.height) }
        let targetNSSize = NSSize(width: resolved.targetSize.width, height: resolved.targetSize.height)

        guard isShown && !isClosingWithAnimation else {
            currentContentSize = clampSize(targetNSSize)
            return
        }

        let shouldAnimate = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        updatePopoverSize(targetNSSize, animated: shouldAnimate)
        if !isSettingsOrOnboarding && !state.isExpandedReadingMode {
            adjustAutoSizeIfNeeded(
                sourceText: state.translatorSourceText,
                outputText: state.translatorOutputText,
                isSettingsOrOnboarding: false,
                isExpandedReadingMode: false
            )
        }
    }

    public func showPopover(
        state: MacRayAppState,
        preserveSettingsView: Bool = false,
        activateApp: Bool = true
    ) {
        if statusItem == nil {
            install(state: state)
        }

        if InlineSelectionBarController.shared.isVisible {
            InlineSelectionBarController.shared.dismiss()
        }

        let wasShown = isShown
        let resolvedSettings = TranslatorWindowFocusPolicy.resolvedSettingsVisibilityOnOpen(
            currentlyShown: wasShown,
            preserveSettingsView: preserveSettingsView,
            currentSettingsFlag: state.isShowingSettingsInWindow
        )
        if state.isShowingSettingsInWindow != resolvedSettings {
            state.isShowingSettingsInWindow = resolvedSettings
        }

        let isSettingsOrOnboarding = state.isShowingSettingsInWindow || state.showOnboarding
        let resolved = TranslatorWindowFocusPolicy.resolveContentModeSize(
            isSettingsOrOnboarding: isSettingsOrOnboarding,
            isExpandedReadingMode: state.isExpandedReadingMode,
            currentSize: CGSize(width: currentContentSize.width, height: currentContentSize.height),
            baselineSize: CGSize(width: userPreferredBaselineSize.width, height: userPreferredBaselineSize.height),
            preSettingsSize: preSettingsSize.map { CGSize(width: $0.width, height: $0.height) },
            languageCode: state.localizer.languageCode
        )
        preSettingsSize = resolved.updatedPreSettingsSize.map { NSSize(width: $0.width, height: $0.height) }
        currentContentSize = NSSize(width: resolved.targetSize.width, height: resolved.targetSize.height)

        if state.isFloatingPanelDetached || state.isExpandedReadingMode {
            showFloatingPanel(state: state, targetSize: currentContentSize, activateApp: activateApp)
            return
        }

        ensureHostingController(state: state)
        guard let button = statusItem?.button else { return }
        presentationGeneration &+= 1
        let gen = presentationGeneration
        isClosingWithAnimation = false
        isExplicitClose = false
        let clamped = clampSize(currentContentSize, for: button.window?.screen)
        currentContentSize = clamped
        popover.contentSize = clamped
        syncPopoverBehavior(for: state)

        if !popover.isShown {
            state.isPopoverContentExpanded = false
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if activateApp {
                NSApp.activate()
                popover.contentViewController?.view.window?.makeKey()
            }
            if !state.isTranslatorPinned {
                installOutsideClickMonitor()
            }
            if !isSettingsOrOnboarding {
                adjustAutoSizeIfNeeded(
                    sourceText: state.translatorSourceText,
                    outputText: state.translatorOutputText,
                    isSettingsOrOnboarding: false,
                    isExpandedReadingMode: false
                )
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 12_000_000)
                guard let self, self.presentationGeneration == gen, self.popover.isShown else { return }
                withAnimation(MacRayMotion.panelSpring) {
                    state.isPopoverContentExpanded = true
                }
            }
        } else {
            if activateApp {
                NSApp.activate()
                popover.contentViewController?.view.window?.makeKey()
            }
            if !state.isTranslatorPinned {
                installOutsideClickMonitor()
            }
        }
    }

    /// Immediately closes any visible popover or floating panel without the 155ms fade delay,
    /// used when handing off directly to the non-activating inline selection popup.
    public func closePopoverImmediate() {
        removeOutsideClickMonitor()
        presentationGeneration &+= 1
        isClosingWithAnimation = false
        isExplicitClose = true
        if let panel = floatingPanel, panel.isVisible {
            savedFloatingPanelOrigin = panel.frame.origin
            panel.orderOut(nil)
            panel.contentViewController = nil
        }
        if popover.isShown {
            popover.close()
        }
        popover.contentViewController = nil
        isExplicitClose = false
        if let state = appState {
            state.isPopoverContentExpanded = false
            if state.isShowingSettingsInWindow {
                state.isShowingSettingsInWindow = false
            }
        }
    }

    public func closePopover() {
        removeOutsideClickMonitor()
        presentationGeneration &+= 1
        let gen = presentationGeneration

        if let panel = floatingPanel, panel.isVisible {
            savedFloatingPanelOrigin = panel.frame.origin
            panel.orderOut(nil)
            if let state = appState {
                state.isPopoverContentExpanded = false
                if state.isShowingSettingsInWindow {
                    state.isShowingSettingsInWindow = false
                }
            }
            return
        }

        guard popover.isShown else {
            if let state = appState, state.isShowingSettingsInWindow {
                state.isShowingSettingsInWindow = false
            }
            return
        }
        guard !isClosingWithAnimation else { return }

        isClosingWithAnimation = true
        isExplicitClose = true
        if let state = appState {
            withAnimation(.easeIn(duration: 0.16)) {
                state.isPopoverContentExpanded = false
            }
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 155_000_000)
            guard let self, self.presentationGeneration == gen, self.isClosingWithAnimation else { return }
            self.popover.close()
            self.isClosingWithAnimation = false
            self.isExplicitClose = false
            if let state = self.appState, state.isShowingSettingsInWindow {
                state.isShowingSettingsInWindow = false
            }
        }
    }

    public func setPinned(_ pinned: Bool) {
        if let panel = floatingPanel {
            applyFloatingPanelLevel(panel, pinned: pinned)
        }
        if let state = appState {
            syncPopoverBehavior(for: state)
        } else {
            popover.behavior = pinned ? .applicationDefined : .transient
            if pinned {
                removeOutsideClickMonitor()
            }
        }
        logWindowEvent("pin=\(pinned) mode=\(isFloatingPanelVisible ? "floatingPanel" : "popover") size=\(formatSize(currentSize))")
    }

    public func setFloatingDetached(_ detached: Bool, state: MacRayAppState, preserveSettingsView: Bool = true) {
        state.isFloatingPanelDetached = detached
        if detached {
            isTransitioningPresentationMode = true
            removeOutsideClickMonitor()
            if popover.isShown {
                popover.close()
            }
            popover.contentViewController = nil
            showFloatingPanel(state: state, targetSize: currentContentSize, activateApp: true)
            isTransitioningPresentationMode = false
        } else {
            isTransitioningPresentationMode = true
            removeOutsideClickMonitor()
            if let panel = floatingPanel {
                if panel.isVisible {
                    savedFloatingPanelOrigin = panel.frame.origin
                }
                panel.orderOut(nil)
                panel.contentViewController = nil
            }
            state.isExpandedReadingMode = false
            currentContentSize = clampSize(currentContentSize)
            showPopover(state: state, preserveSettingsView: preserveSettingsView, activateApp: true)
            isTransitioningPresentationMode = false
        }
        logWindowEvent("detached=\(detached) size=\(formatSize(currentContentSize))")
    }

    public func toggleExpandedWindow(state: MacRayAppState) {
        let previousSize = currentSize
        let targetExpanded = !state.isExpandedReadingMode
        state.isExpandedReadingMode = targetExpanded
        if targetExpanded {
            wasDetachedBeforeExpand = state.isFloatingPanelDetached
            let trueTranslatorBase = preSettingsSize ?? (
                (state.isShowingSettingsInWindow || state.showOnboarding)
                    ? userPreferredBaselineSize
                    : currentContentSize
            )
            preExpandSize = trueTranslatorBase
            let visible = activeScreenVisibleFrame(for: floatingPanel?.screen ?? statusItem?.button?.window?.screen)
            let expandedSize = NSSize(
                width: min(Self.maxSize.width, max(820, round(visible.width * 0.82))),
                height: min(Self.maxSize.height, max(540, round(visible.height * 0.84)))
            )
            state.isFloatingPanelDetached = true
            isTransitioningPresentationMode = true
            removeOutsideClickMonitor()
            if popover.isShown {
                popover.close()
            }
            popover.contentViewController = nil
            showFloatingPanel(state: state, targetSize: expandedSize, forceCenter: true, activateApp: true)
            isTransitioningPresentationMode = false
            logWindowEvent("expandToggle expanded=true from=\(formatSize(previousSize)) to=\(formatSize(expandedSize))")
        } else {
            let baseCompact = preExpandSize.width >= Self.minSize.width ? preExpandSize : Self.defaultTranslatorSize
            let isSettingsOrOnboarding = state.isShowingSettingsInWindow || state.showOnboarding
            let targetSize: NSSize
            if isSettingsOrOnboarding {
                let minSettings = TranslatorWindowFocusPolicy.minimumSettingsSize(forLanguageCode: state.localizer.languageCode)
                preSettingsSize = baseCompact
                targetSize = NSSize(
                    width: max(baseCompact.width, minSettings.width),
                    height: max(baseCompact.height, minSettings.height)
                )
            } else {
                preSettingsSize = nil
                targetSize = baseCompact
            }
            if !wasDetachedBeforeExpand {
                currentContentSize = clampSize(targetSize)
                setFloatingDetached(false, state: state, preserveSettingsView: true)
            } else {
                let shouldAnimate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                updatePopoverSize(targetSize, animated: shouldAnimate)
                if let panel = floatingPanel, panel.isVisible {
                    positionPanel(panel, size: targetSize, forceCenter: true, animated: shouldAnimate)
                }
                if !isSettingsOrOnboarding {
                    adjustAutoSizeIfNeeded(
                        sourceText: state.translatorSourceText,
                        outputText: state.translatorOutputText,
                        isSettingsOrOnboarding: false,
                        isExpandedReadingMode: false
                    )
                }
            }
            logWindowEvent("expandToggle expanded=false from=\(formatSize(previousSize)) to=\(formatSize(targetSize))")
        }
    }

    private func showFloatingPanel(
        state: MacRayAppState,
        targetSize: NSSize,
        forceCenter: Bool = false,
        activateApp: Bool = true
    ) {
        if popover.isShown {
            isTransitioningPresentationMode = true
            popover.close()
            isTransitioningPresentationMode = false
        }
        popover.contentViewController = nil

        presentationGeneration &+= 1
        isClosingWithAnimation = false
        isExplicitClose = false

        let clamped = clampSize(targetSize, for: floatingPanel?.screen)
        currentContentSize = clamped
        state.isPopoverContentExpanded = true

        let panel: FloatingTranslatorPanel
        if let existing = floatingPanel {
            if existing.contentViewController == nil {
                existing.contentViewController = makeRootHostingController(state: state, cornerRadius: 16)
            }
            panel = existing
        } else {
            let p = FloatingTranslatorPanel(
                contentRect: NSRect(origin: .zero, size: clamped),
                styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            p.appearance = concreteNSAppearance(for: currentThemeMode, systemIsDark: currentSystemIsDark)
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.standardWindowButton(.closeButton)?.isHidden = true
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true
            p.isMovableByWindowBackground = true
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            applyFloatingPanelLevel(p, pinned: state.isTranslatorPinned)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.minSize = Self.minSize
            p.maxSize = Self.maxSize
            p.delegate = self
            p.contentViewController = makeRootHostingController(state: state, cornerRadius: 16)
            floatingPanel = p
            panel = p
        }

        panel.appearance = concreteNSAppearance(for: currentThemeMode, systemIsDark: currentSystemIsDark)
        applyFloatingPanelLevel(panel, pinned: state.isTranslatorPinned)
        positionPanel(
            panel,
            size: clamped,
            forceCenter: forceCenter,
            animated: panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        )
        panel.invalidateShadow()
        if activateApp {
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.orderFront(nil)
        }
        if !state.isTranslatorPinned {
            installOutsideClickMonitor()
        } else {
            removeOutsideClickMonitor()
        }
    }

    private func activeScreenVisibleFrame(for preferredScreen: NSScreen? = nil) -> NSRect {
        (preferredScreen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
    }

    private func clampedFrameOnScreen(_ proposed: NSRect, screen: NSScreen?) -> NSRect {
        let visible = activeScreenVisibleFrame(for: screen)
        let margin: CGFloat = 12
        let maxW = max(Self.minSize.width, visible.width - margin * 2)
        let maxH = max(Self.minSize.height, visible.height - margin * 2)
        let width = min(max(proposed.size.width, Self.minSize.width), min(Self.maxSize.width, maxW))
        let height = min(max(proposed.size.height, Self.minSize.height), min(Self.maxSize.height, maxH))

        let minX = visible.minX + margin
        let maxX = max(minX, visible.maxX - width - margin)
        let minY = visible.minY + margin
        let maxY = max(minY, visible.maxY - height - margin)

        let originX = min(max(round(proposed.origin.x), minX), maxX)
        let originY = min(max(round(proposed.origin.y), minY), maxY)
        return NSRect(x: originX, y: originY, width: round(width), height: round(height))
    }

    private func positionPanel(_ panel: NSPanel, size: NSSize, forceCenter: Bool, animated: Bool) {
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = activeScreenVisibleFrame(for: screen)
        let preferredOrigin: NSPoint
        if !forceCenter, let savedOrigin = savedFloatingPanelOrigin {
            preferredOrigin = savedOrigin
        } else {
            preferredOrigin = NSPoint(
                x: round(visible.midX - size.width * 0.5),
                y: round(visible.midY - size.height * 0.5)
            )
        }
        let targetFrame = clampedFrameOnScreen(NSRect(origin: preferredOrigin, size: size), screen: screen)
        if animated {
            beginProgrammaticResize()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self, weak panel] in
                Task { @MainActor in
                    panel?.invalidateShadow()
                    self?.endProgrammaticResize()
                }
            }
        } else {
            beginProgrammaticResize()
            panel.setFrame(targetFrame, display: true, animate: false)
            panel.invalidateShadow()
            endProgrammaticResize()
        }
    }

    public func beginInteractiveResize() {
        isUserActivelyResizing = true
        interactiveResizeStartSize = currentSize
        interactiveResizeStartTime = Date()
    }

    /// Smooth, zero-jitter interactive window resize driven directly by global AppKit mouse coordinates
    /// with CoreAnimation implicit actions disabled so the frame tracks the cursor 1:1 at 120Hz.
    public func resizeInteractively(to proposed: NSSize) {
        let activeScreen = (floatingPanel?.isVisible == true ? floatingPanel?.screen : statusItem?.button?.window?.screen)
        let clamped = clampSize(proposed, for: activeScreen)
        currentContentSize = clamped

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if let panel = floatingPanel, panel.isVisible {
            var frame = panel.frame
            let topEdgeY = frame.maxY
            frame.size = clamped
            frame.origin.y = topEdgeY - clamped.height
            let safeFrame = clampedFrameOnScreen(frame, screen: panel.screen)
            beginProgrammaticResize()
            panel.setFrame(safeFrame, display: true, animate: false)
            endProgrammaticResize()
            savedFloatingPanelOrigin = safeFrame.origin
            return
        }

        popover.contentSize = clamped
    }

    public func endInteractiveResize() {
        isUserActivelyResizing = false
        let finalSize = currentSize
        recordUserBaselineSize(finalSize)
        if let panel = floatingPanel, panel.isVisible {
            panel.invalidateShadow()
        } else {
            popover.contentViewController?.view.window?.invalidateShadow()
        }
        if let startSize = interactiveResizeStartSize {
            let durationMs = interactiveResizeStartTime.map { max(0, Int(round(Date().timeIntervalSince($0) * 1000))) } ?? 0
            if abs(startSize.width - finalSize.width) >= 2 || abs(startSize.height - finalSize.height) >= 2 {
                logWindowEvent("manualResize mode=\(isFloatingPanelVisible ? "floatingPanel" : "popover") from=\(formatSize(startSize)) to=\(formatSize(finalSize)) durationMs=\(durationMs)")
            }
        }
        interactiveResizeStartSize = nil
        interactiveResizeStartTime = nil
    }

    public func recordUserBaselineSize(_ size: NSSize) {
        let activeScreen = (floatingPanel?.isVisible == true ? floatingPanel?.screen : statusItem?.button?.window?.screen)
        userPreferredBaselineSize = clampSize(size, for: activeScreen)
    }

    public func resetToCompactSize(animated: Bool = true) {
        let previousSize = currentSize
        userPreferredBaselineSize = Self.defaultTranslatorSize
        preSettingsSize = nil
        updatePopoverSize(Self.defaultTranslatorSize, animated: animated)
        logWindowEvent("resetToCompact from=\(formatSize(previousSize)) to=\(formatSize(Self.defaultTranslatorSize)) animated=\(animated)")
    }

    /// Smoothly expands the translator window to fit long/multi-line texts and shrinks back
    /// to the user's compact baseline when text is empty or short, always clamped inside screen bounds.
    public func adjustAutoSizeIfNeeded(
        sourceText: String,
        outputText: String,
        isSettingsOrOnboarding: Bool,
        isExpandedReadingMode: Bool,
        allowShrink: Bool = true
    ) {
        guard !isUserActivelyResizing, !isSettingsOrOnboarding, !isExpandedReadingMode else { return }
        let activeScreen = (floatingPanel?.isVisible == true ? floatingPanel?.screen : statusItem?.button?.window?.screen)
        let visibleSize = activeScreenVisibleFrame(for: activeScreen).size
        let recommended = TranslatorWindowSizer.recommendedSize(
            sourceText: sourceText,
            outputText: outputText,
            baselineSize: CGSize(width: userPreferredBaselineSize.width, height: userPreferredBaselineSize.height),
            visibleScreenSize: visibleSize
        )
        let previousSize = currentContentSize
        let rawTarget = NSSize(
            width: allowShrink ? recommended.width : max(previousSize.width, recommended.width),
            height: allowShrink ? recommended.height : max(previousSize.height, recommended.height)
        )
        let target = clampSize(rawTarget, for: activeScreen)
        if abs(previousSize.width - target.width) > 14 || abs(previousSize.height - target.height) > 16 {
            let shouldAnimate = isShown && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            updatePopoverSize(target, animated: shouldAnimate)
            scheduleDebouncedAutoSizeLog(
                srcChars: sourceText.count,
                outChars: outputText.count,
                fromSize: previousSize,
                toSize: target
            )
        }
    }

    private func scheduleDebouncedAutoSizeLog(
        srcChars: Int,
        outChars: Int,
        fromSize: NSSize,
        toSize: NSSize
    ) {
        guard isShown else { return }
        let candidateCG = CGSize(width: toSize.width, height: toSize.height)
        guard TranslatorWindowSizer.shouldEmitSettledAutoSizeLog(
            lastLogged: lastLoggedAutoSize.map { CGSize(width: $0.width, height: $0.height) },
            candidate: candidateCG
        ) else {
            return
        }
        let originSize = lastLoggedAutoSize ?? fromSize
        autoSizeLogDebounceTask?.cancel()
        autoSizeLogDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled, let self else { return }
            guard TranslatorWindowSizer.shouldEmitSettledAutoSizeLog(
                lastLogged: self.lastLoggedAutoSize.map { CGSize(width: $0.width, height: $0.height) },
                candidate: candidateCG
            ) else {
                return
            }
            self.lastLoggedAutoSize = toSize
            self.logWindowEvent("autoSize srcChars=\(srcChars) outChars=\(outChars) from=\(self.formatSize(originSize)) to=\(self.formatSize(toSize))")
        }
    }

    private func clampSize(_ proposed: NSSize, for preferredScreen: NSScreen? = nil) -> NSSize {
        let visible = activeScreenVisibleFrame(for: preferredScreen)
        let screenCapWidth = max(Self.minSize.width, visible.width - 24)
        let screenCapHeight = max(Self.minSize.height, visible.height - 40)
        return NSSize(
            width: min(max(proposed.width, Self.minSize.width), min(Self.maxSize.width, screenCapWidth)),
            height: min(max(proposed.height, Self.minSize.height), min(Self.maxSize.height, screenCapHeight))
        )
    }

    public func updatePopoverSize(_ proposed: NSSize, animated: Bool = false) {
        let activeScreen = (floatingPanel?.isVisible == true ? floatingPanel?.screen : statusItem?.button?.window?.screen)
        let clamped = clampSize(proposed, for: activeScreen)
        currentContentSize = clamped
        if let panel = floatingPanel, panel.isVisible {
            var frame = panel.frame
            let deltaH = clamped.height - frame.size.height
            frame.size = clamped
            frame.origin.y -= deltaH
            let safeFrame = clampedFrameOnScreen(frame, screen: panel.screen)
            if animated {
                beginProgrammaticResize()
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.24
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    panel.animator().setFrame(safeFrame, display: true)
                } completionHandler: { [weak self, weak panel] in
                    Task { @MainActor in
                        panel?.invalidateShadow()
                        self?.endProgrammaticResize()
                    }
                }
            } else {
                beginProgrammaticResize()
                panel.setFrame(safeFrame, display: true, animate: false)
                panel.invalidateShadow()
                endProgrammaticResize()
            }
            savedFloatingPanelOrigin = safeFrame.origin
            return
        }
        guard popover.isShown else { return }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.24
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                popover.contentSize = clamped
            }
        } else {
            popover.contentSize = clamped
        }
    }

    public var currentSize: NSSize {
        if let panel = floatingPanel, panel.isVisible {
            return panel.contentLayoutRect.size
        }
        return currentContentSize
    }

    public func popoverShouldClose(_ popover: NSPopover) -> Bool {
        if isExplicitClose || isClosingWithAnimation || isTransitioningPresentationMode {
            return true
        }
        guard let state = appState else { return true }
        return !shouldHoldPopoverOpen(for: state)
    }

    public func popoverDidClose(_ notification: Notification) {
        removeOutsideClickMonitor()
        isClosingWithAnimation = false
        isExplicitClose = false
        guard !isTransitioningPresentationMode else { return }
        if !(floatingPanel?.isVisible ?? false) {
            appState?.isPopoverContentExpanded = false
            if appState?.isShowingSettingsInWindow == true {
                appState?.isShowingSettingsInWindow = false
            }
        }
        if let state = appState {
            syncPopoverBehavior(for: state)
        } else {
            popover.behavior = .transient
        }
    }

    public func windowWillClose(_ notification: Notification) {
        removeOutsideClickMonitor()
        if let panel = floatingPanel {
            savedFloatingPanelOrigin = panel.frame.origin
        }
        appState?.isPopoverContentExpanded = false
        if appState?.isShowingSettingsInWindow == true {
            appState?.isShowingSettingsInWindow = false
        }
    }

    public func windowDidMove(_ notification: Notification) {
        if let panel = floatingPanel, panel.isVisible {
            savedFloatingPanelOrigin = panel.frame.origin
        }
    }

    public func windowDidResize(_ notification: Notification) {
        if let panel = floatingPanel, panel.isVisible {
            let safeFrame = clampedFrameOnScreen(panel.frame, screen: panel.screen)
            if safeFrame != panel.frame {
                beginProgrammaticResize()
                panel.setFrame(safeFrame, display: true, animate: false)
                endProgrammaticResize()
            }
            currentContentSize = panel.contentLayoutRect.size
            if !isProgrammaticResize {
                let isEmpty = (appState?.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                    && (appState?.translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                let inSettingsOrOnboarding = (appState?.isShowingSettingsInWindow == true) || (appState?.showOnboarding == true)
                if !inSettingsOrOnboarding && (isEmpty || appState?.isExpandedReadingMode == false) {
                    userPreferredBaselineSize = currentContentSize
                }
            }
            savedFloatingPanelOrigin = panel.frame.origin
            panel.invalidateShadow()
        }
    }
}

// MARK: - Native AppKit 120Hz Zero-Jitter Resize Handles (Global Screen Coordinates)

public enum WindowResizeGripMode: Sendable {
    case bottomRightCorner
    case bottomEdge
}

/// Native AppKit resize grip that tracks `NSEvent.mouseLocation` in global screen coordinates inside
/// a dedicated mouse-tracking loop — completely eliminating SwiftUI `.local` coordinate feedback jitter.
public struct NativeWindowResizeGrip: NSViewRepresentable {
    public let mode: WindowResizeGripMode
    public let onDoubleClickReset: @MainActor () -> Void

    public init(mode: WindowResizeGripMode, onDoubleClickReset: @escaping @MainActor () -> Void) {
        self.mode = mode
        self.onDoubleClickReset = onDoubleClickReset
    }

    public func makeNSView(context: Context) -> NativeResizeTrackingNSView {
        let view = NativeResizeTrackingNSView(mode: mode)
        view.onDoubleClickReset = onDoubleClickReset
        return view
    }

    public func updateNSView(_ nsView: NativeResizeTrackingNSView, context: Context) {
        nsView.mode = mode
        nsView.onDoubleClickReset = onDoubleClickReset
    }
}

public final class NativeResizeTrackingNSView: NSView {
    var mode: WindowResizeGripMode
    var onDoubleClickReset: (@MainActor () -> Void)?

    init(mode: WindowResizeGripMode) {
        self.mode = mode
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func resetCursorRects() {
        super.resetCursorRects()
        let cursor: NSCursor = {
            switch mode {
            case .bottomRightCorner:
                if #available(macOS 15.0, *) {
                    return NSCursor.frameResize(position: .bottomRight, directions: .all)
                }
                return NSCursor.crosshair
            case .bottomEdge:
                return NSCursor.resizeUpDown
            }
        }()
        addCursorRect(bounds, cursor: cursor)
    }

    override public func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 {
            onDoubleClickReset?()
            return
        }

        let controller = StatusBarPopoverController.shared
        let startMouse = NSEvent.mouseLocation
        let startSize = controller.currentSize
        let widthMultiplier: CGFloat = controller.isFloatingPanelVisible ? 1.0 : 1.4

        controller.beginInteractiveResize()
        defer { controller.endInteractiveResize() }

        guard let window else { return }
        while let nextEvent = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if nextEvent.type == .leftMouseUp {
                break
            }
            let currentMouse = NSEvent.mouseLocation
            let dx = currentMouse.x - startMouse.x
            let dy = startMouse.y - currentMouse.y

            let proposed: NSSize
            switch mode {
            case .bottomRightCorner:
                proposed = NSSize(
                    width: startSize.width + dx * widthMultiplier,
                    height: startSize.height + dy
                )
            case .bottomEdge:
                proposed = NSSize(
                    width: startSize.width,
                    height: startSize.height + dy
                )
            }
            controller.resizeInteractively(to: proposed)
        }
    }
}
