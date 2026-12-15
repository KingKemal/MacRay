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
    private var savedFloatingPanelOrigin: NSPoint?
    private var isProgrammaticResize: Bool = false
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
    nonisolated(unsafe) private var themeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var resignActiveObserver: NSObjectProtocol?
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

    /// Synchronizes AppKit `NSAppearance` across `NSApp`, popover, floating panel, and secondary windows
    /// in a single transaction without geometry relayouts or expensive shadow invalidation.
    private func refreshPopoverAppearanceImmediately(animated: Bool = false) {
        let concrete = concreteNSAppearance(for: currentThemeMode, systemIsDark: currentSystemIsDark)
        let targetAppAppearance: NSAppearance? = (currentThemeMode == .system) ? nil : concrete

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

        if NSApp.appearance?.name != targetAppAppearance?.name {
            NSApp.appearance = targetAppAppearance
        }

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
        for window in NSApp.windows where window !== floatingPanel && window !== popover.contentViewController?.view.window {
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

    private func makeRootHostingController(state: MacRayAppState) -> NSHostingController<MenuBarPopoverView> {
        let rootView = MenuBarPopoverView(state: state)
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        return hostingController
    }

    private func ensureHostingController(state: MacRayAppState) {
        if popover.contentViewController == nil {
            popover.contentViewController = makeRootHostingController(state: state)
            popover.contentSize = currentContentSize
        }
    }

    public func refreshStatusItem(from state: MacRayAppState) {
        guard let button = statusItem?.button else { return }
        button.appearsDisabled = false
        button.alphaValue = 1.0
        button.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .bold)

        let image: NSImage
        if state.isInSecurePasswordField {
            let sym = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "MacRay Protected")
            let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .bold)
            image = sym?.withSymbolConfiguration(cfg) ?? Self.makeCrispStatusBarTemplateIcon(showAttentionDot: false)
            image.isTemplate = true
        } else {
            let needsAttention = !state.permissions.accessibilityGranted || !state.isEventTapRunning
            image = Self.makeCrispStatusBarTemplateIcon(showAttentionDot: needsAttention)
        }

        button.image = image
        button.imageScaling = .scaleProportionallyDown
        button.imagePosition = state.settings.showLayoutBadgeInMenuBar ? .imageLeading : .imageOnly
        button.title = state.settings.showLayoutBadgeInMenuBar ? " \(state.activeLayoutBadge)" : ""
    }

    /// Loads `StatusBarTranslateTemplate` (`18×18 pt` `@1x`/`@2x`, `isTemplate = true`) from Assets.xcassets
    /// (with an identical vector two-bubbles + `⇄` fallback for headless test targets) so macOS renders
    /// crisp dark ink on light menu bars and crisp white ink on dark menu bars without washout or blur.
    private static func makeCrispStatusBarTemplateIcon(showAttentionDot: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let baseAsset = NSImage(named: "StatusBarTranslateTemplate")
        if let baseAsset, !showAttentionDot {
            let copy = (baseAsset.copy() as? NSImage) ?? baseAsset
            copy.size = size
            copy.isTemplate = true
            return copy
        }

        let img = NSImage(size: size, flipped: true) { rect in
            if let baseAsset {
                baseAsset.draw(in: rect)
            } else {
                NSColor.black.setStroke()
                let stroke: CGFloat = 1.3
                let backRect = NSRect(x: 1.5, y: 1.8, width: 9.7, height: 7.9)
                let backBody = NSBezierPath(roundedRect: backRect, xRadius: 2.3, yRadius: 2.3)
                backBody.lineWidth = stroke
                backBody.stroke()

                let frontRect = NSRect(x: 5.8, y: 6.1, width: 10.8, height: 8.6)
                let frontBody = NSBezierPath(roundedRect: frontRect, xRadius: 2.4, yRadius: 2.4)
                NSGraphicsContext.current?.cgContext.saveGState()
                NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
                frontBody.fill()
                frontBody.lineWidth = stroke * 1.5
                frontBody.stroke()
                NSGraphicsContext.current?.cgContext.restoreGState()

                NSColor.black.setStroke()
                frontBody.lineWidth = stroke
                frontBody.stroke()

                let cx = frontRect.midX
                let cy = frontRect.midY
                let half: CGFloat = 2.8
                let dy: CGFloat = 1.55
                let arrows = NSBezierPath()
                arrows.lineWidth = 1.15
                arrows.lineCapStyle = .round
                arrows.lineJoinStyle = .round
                arrows.move(to: NSPoint(x: cx - half, y: cy - dy))
                arrows.line(to: NSPoint(x: cx + half, y: cy - dy))
                arrows.move(to: NSPoint(x: cx + half - 1.3, y: cy - dy - 1.1))
                arrows.line(to: NSPoint(x: cx + half, y: cy - dy))
                arrows.line(to: NSPoint(x: cx + half - 1.3, y: cy - dy + 1.1))

                arrows.move(to: NSPoint(x: cx + half, y: cy + dy))
                arrows.line(to: NSPoint(x: cx - half, y: cy + dy))
                arrows.move(to: NSPoint(x: cx - half + 1.3, y: cy + dy - 1.1))
                arrows.line(to: NSPoint(x: cx - half, y: cy + dy))
                arrows.line(to: NSPoint(x: cx - half + 1.3, y: cy + dy + 1.1))
                arrows.stroke()
            }

            if showAttentionDot {
                let dotRect = NSRect(x: 13.4, y: 1.2, width: 3.6, height: 3.6)
                NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
                NSBezierPath(ovalIn: dotRect.insetBy(dx: -0.9, dy: -0.9)).fill()
                NSGraphicsContext.current?.cgContext.setBlendMode(.normal)
                NSColor.black.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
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
        let isRU = state.localizer.languageCode == "ru"
        let menu = NSMenu()
        let trKey = state.settings.translateHotkey.displayString
        let barKey = state.settings.inlineBarHotkey.displayString
        let readKey = state.settings.inlineReadHotkey.displayString
        let fixKey = state.settings.inlineFixHotkey.displayString
        let shorterKey = state.settings.inlineShorterHotkey.displayString

        let openItem = NSMenuItem(
            title: isRU ? "Открыть переводчик (\(trKey))" : "Open Translator (\(trKey))",
            action: #selector(handleMenuOpenTranslator),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let inlineBarItem = NSMenuItem(
            title: isRU ? "Инлайн-панель у выделения (\(barKey))" : "Inline Bar at Selection (\(barKey))",
            action: #selector(handleMenuShowInlineBar),
            keyEquivalent: ""
        )
        inlineBarItem.target = self
        menu.addItem(inlineBarItem)

        let inlineReadItem = NSMenuItem(
            title: isRU ? "Чтение и обратный перевод (\(readKey))" : "Reading & Back-Translation (\(readKey))",
            action: #selector(handleMenuShowInlineRead),
            keyEquivalent: ""
        )
        inlineReadItem.target = self
        menu.addItem(inlineReadItem)

        let inlineFixItem = NSMenuItem(
            title: isRU ? "Грамотнее / исправить (\(fixKey))" : "Fix & Polish Selection (\(fixKey))",
            action: #selector(handleMenuInlineFix),
            keyEquivalent: ""
        )
        inlineFixItem.target = self
        menu.addItem(inlineFixItem)

        let inlineShorterItem = NSMenuItem(
            title: isRU ? "Сделать короче (\(shorterKey))" : "Shorten Selection (\(shorterKey))",
            action: #selector(handleMenuInlineShorter),
            keyEquivalent: ""
        )
        inlineShorterItem.target = self
        menu.addItem(inlineShorterItem)

        let inlineItem = NSMenuItem(
            title: isRU ? "Перевести и заменить выделение" : "Translate & Replace Selection",
            action: #selector(handleMenuInlineReplace),
            keyEquivalent: ""
        )
        inlineItem.target = self
        menu.addItem(inlineItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: isRU ? "Настройки…" : "Settings…",
            action: #selector(handleMenuOpenSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: isRU ? "Выйти из MacRay" : "Quit MacRay",
            action: #selector(handleMenuQuitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        if let button = statusItem?.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
        }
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

    @objc private func handleMenuInlineFix() {
        guard let state = appState else { return }
        state.showInlineSelectionBar(mode: .translateAndAct, initialRefinement: .fix)
    }

    @objc private func handleMenuInlineShorter() {
        guard let state = appState else { return }
        state.showInlineSelectionBar(mode: .translateAndAct, initialRefinement: .shorter)
    }

    @objc private func handleMenuInlineReplace() {
        guard let state = appState else { return }
        state.translateAndReplaceSelectionInline()
    }

    @objc private func handleMenuOpenSettings() {
        guard let state = appState else { return }
        state.isShowingSettingsInWindow = true
        showPopover(state: state)
    }

    @objc private func handleMenuQuitApp() {
        NSApp.terminate(nil)
    }

    public func togglePopover(state: MacRayAppState) {
        if isShown {
            closePopover()
        } else {
            showPopover(state: state)
        }
    }

    /// Closes an unpinned anchored popover (and exits Settings) when MacRay loses focus to another app,
    /// while allowing an unpinned detached/expanded window (`floatingPanel`) to drop naturally behind active apps.
    public func handleAppDidResignActive() {
        guard !isTransitioningPresentationMode, NSApp.modalWindow == nil, let state = appState else { return }
        if !state.isTranslatorPinned {
            if state.isShowingSettingsInWindow {
                state.isShowingSettingsInWindow = false
            }
            syncPopoverBehavior(for: state)
            if popover.isShown {
                removeOutsideClickMonitor()
                popover.close()
                state.isPopoverContentExpanded = false
            }
            if let panel = floatingPanel, panel.isVisible {
                applyFloatingPanelLevel(panel, pinned: false)
            }
        }
    }

    /// Holds the anchored popover open ONLY when explicitly pinned (`📌`), when an in-app modal file panel
    /// (`NSOpenPanel` / `NSSavePanel`) is active, or while streaming while MacRay is focused.
    /// Unpinned popovers close cleanly on focus loss (their text remains preserved in `MacRayAppState`).
    public func shouldHoldPopoverOpen(for state: MacRayAppState) -> Bool {
        if state.isTranslatorPinned {
            return true
        }
        if NSApp.modalWindow != nil {
            return true
        }
        if (state.isTranslatingInPopover || state.isStreamingAI) && NSApp.isActive {
            return true
        }
        return false
    }

    public func syncPopoverBehavior(for state: MacRayAppState) {
        popover.behavior = shouldHoldPopoverOpen(for: state) ? .applicationDefined : .transient
        if let panel = floatingPanel {
            applyFloatingPanelLevel(panel, pinned: state.isTranslatorPinned)
        }
    }

    private func applyFloatingPanelLevel(_ panel: FloatingTranslatorPanel, pinned: Bool) {
        panel.isFloatingPanel = pinned
        panel.level = pinned ? .floating : .normal
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self,
                      self.popover.isShown,
                      !self.isTransitioningPresentationMode,
                      NSApp.modalWindow == nil,
                      let state = self.appState,
                      !state.isTranslatorPinned else { return }
                let mouse = NSEvent.mouseLocation
                if let popWin = self.popover.contentViewController?.view.window, popWin.frame.contains(mouse) {
                    return
                }
                if let btnWin = self.statusItem?.button?.window, btnWin.frame.contains(mouse) {
                    return
                }
                if state.isShowingSettingsInWindow {
                    state.isShowingSettingsInWindow = false
                }
                self.removeOutsideClickMonitor()
                self.popover.close()
                state.isPopoverContentExpanded = false
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
    }

    public func showPopover(state: MacRayAppState) {
        if statusItem == nil {
            install(state: state)
        }

        if state.isFloatingPanelDetached || state.isExpandedReadingMode {
            showFloatingPanel(state: state, targetSize: currentContentSize)
            return
        }

        ensureHostingController(state: state)
        guard let button = statusItem?.button else { return }
        isClosingWithAnimation = false
        isExplicitClose = false
        let clamped = clampSize(currentContentSize, for: button.window?.screen)
        currentContentSize = clamped
        popover.contentSize = clamped
        syncPopoverBehavior(for: state)

        if !popover.isShown {
            state.isShowingSettingsInWindow = false
            state.isPopoverContentExpanded = false
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
            installOutsideClickMonitor()
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 12_000_000)
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    state.isPopoverContentExpanded = true
                }
            }
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
            installOutsideClickMonitor()
        }
    }

    public func closePopover() {
        removeOutsideClickMonitor()
        if let panel = floatingPanel, panel.isVisible {
            savedFloatingPanelOrigin = panel.frame.origin
            panel.orderOut(nil)
            appState?.isPopoverContentExpanded = false
            return
        }
        guard popover.isShown, !isClosingWithAnimation else { return }
        isClosingWithAnimation = true
        isExplicitClose = true
        if let state = appState {
            withAnimation(.easeIn(duration: 0.16)) {
                state.isPopoverContentExpanded = false
            }
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 155_000_000)
            guard let self else { return }
            self.popover.close()
            self.isClosingWithAnimation = false
            self.isExplicitClose = false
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
        }
        logWindowEvent("pin=\(pinned) mode=\(isFloatingPanelVisible ? "floatingPanel" : "popover") size=\(formatSize(currentSize))")
    }

    public func setFloatingDetached(_ detached: Bool, state: MacRayAppState) {
        state.isFloatingPanelDetached = detached
        if detached {
            isTransitioningPresentationMode = true
            if popover.isShown {
                popover.close()
            }
            showFloatingPanel(state: state, targetSize: currentContentSize)
            isTransitioningPresentationMode = false
        } else {
            if let panel = floatingPanel {
                savedFloatingPanelOrigin = panel.frame.origin
                panel.orderOut(nil)
            }
            state.isExpandedReadingMode = false
            currentContentSize = clampSize(currentContentSize)
            showPopover(state: state)
        }
        logWindowEvent("detached=\(detached) size=\(formatSize(currentContentSize))")
    }

    public func toggleExpandedWindow(state: MacRayAppState) {
        let previousSize = currentSize
        let targetExpanded = !state.isExpandedReadingMode
        state.isExpandedReadingMode = targetExpanded
        if targetExpanded {
            wasDetachedBeforeExpand = state.isFloatingPanelDetached
            preExpandSize = currentContentSize
            let visible = activeScreenVisibleFrame(for: floatingPanel?.screen)
            let expandedSize = NSSize(
                width: min(Self.maxSize.width, max(820, round(visible.width * 0.82))),
                height: min(Self.maxSize.height, max(540, round(visible.height * 0.84)))
            )
            state.isFloatingPanelDetached = true
            isTransitioningPresentationMode = true
            if popover.isShown {
                removeOutsideClickMonitor()
                popover.close()
            }
            showFloatingPanel(state: state, targetSize: expandedSize, forceCenter: true)
            isTransitioningPresentationMode = false
            logWindowEvent("expandToggle expanded=true from=\(formatSize(previousSize)) to=\(formatSize(expandedSize))")
        } else {
            let compactSize = preExpandSize.width >= Self.minSize.width ? preExpandSize : Self.defaultTranslatorSize
            if !wasDetachedBeforeExpand {
                currentContentSize = clampSize(compactSize)
                setFloatingDetached(false, state: state)
            } else {
                updatePopoverSize(compactSize, animated: true)
                if let panel = floatingPanel, panel.isVisible {
                    positionPanel(panel, size: compactSize, forceCenter: true, animated: true)
                }
            }
            logWindowEvent("expandToggle expanded=false from=\(formatSize(previousSize)) to=\(formatSize(compactSize))")
        }
    }

    private func showFloatingPanel(state: MacRayAppState, targetSize: NSSize, forceCenter: Bool = false) {
        let clamped = clampSize(targetSize, for: floatingPanel?.screen)
        currentContentSize = clamped
        state.isPopoverContentExpanded = true

        let panel: FloatingTranslatorPanel
        if let existing = floatingPanel {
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
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.minSize = Self.minSize
            p.maxSize = Self.maxSize
            p.delegate = self
            let hosting = makeRootHostingController(state: state)
            hosting.view.wantsLayer = true
            hosting.view.layer?.cornerRadius = 16
            hosting.view.layer?.masksToBounds = true
            hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
            p.contentViewController = hosting
            floatingPanel = p
            panel = p
        }

        panel.appearance = concreteNSAppearance(for: currentThemeMode, systemIsDark: currentSystemIsDark)
        applyFloatingPanelLevel(panel, pinned: state.isTranslatorPinned)
        positionPanel(panel, size: clamped, forceCenter: forceCenter, animated: panel.isVisible)
        panel.invalidateShadow()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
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
        isProgrammaticResize = true
        panel.setFrame(targetFrame, display: true, animate: animated)
        panel.invalidateShadow()
        isProgrammaticResize = false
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
            isProgrammaticResize = true
            panel.setFrame(safeFrame, display: true, animate: false)
            isProgrammaticResize = false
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
        let previousSize = currentSize
        let target = NSSize(
            width: allowShrink ? recommended.width : max(previousSize.width, recommended.width),
            height: allowShrink ? recommended.height : max(previousSize.height, recommended.height)
        )
        if abs(previousSize.width - target.width) > 14 || abs(previousSize.height - target.height) > 16 {
            let shouldAnimate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            updatePopoverSize(target, animated: shouldAnimate)
            logWindowEvent("autoSize srcChars=\(sourceText.count) outChars=\(outputText.count) from=\(formatSize(previousSize)) to=\(formatSize(target))")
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
            isProgrammaticResize = true
            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.24
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    panel.animator().setFrame(safeFrame, display: true)
                } completionHandler: { [weak panel] in
                    Task { @MainActor in
                        panel?.invalidateShadow()
                    }
                }
            } else {
                panel.setFrame(safeFrame, display: true, animate: false)
                panel.invalidateShadow()
            }
            isProgrammaticResize = false
            savedFloatingPanelOrigin = safeFrame.origin
            return
        }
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
            if appState?.isTranslatorPinned == false {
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
        if let panel = floatingPanel {
            savedFloatingPanelOrigin = panel.frame.origin
        }
        appState?.isPopoverContentExpanded = false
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
                isProgrammaticResize = true
                panel.setFrame(safeFrame, display: true, animate: false)
                isProgrammaticResize = false
            }
            currentContentSize = panel.contentLayoutRect.size
            if !isProgrammaticResize {
                let isEmpty = (appState?.translatorSourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                    && (appState?.translatorOutputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                if isEmpty || appState?.isExpandedReadingMode == false {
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
