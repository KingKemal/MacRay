import AppKit
import MacRayCore
import MacRayDesktopKit
import SwiftUI

private final class FloatingTranslatorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        StatusBarPopoverController.shared.closePopover()
    }
}

/// Manages the native macOS Menu Bar `NSStatusItem`, anchored `NSPopover` (compact `~560×370`),
/// detachable corner-resizable Liquid Glass floating `NSPanel`, and `⌘⇧F` ~84% screen expand mode.
@MainActor
public final class StatusBarPopoverController: NSObject, NSPopoverDelegate, NSWindowDelegate {
    public static let shared = StatusBarPopoverController()

    public static let minSize = NSSize(width: 520, height: 340)
    public static let defaultTranslatorSize = NSSize(width: 560, height: 370)
    public static let maxSize = NSSize(width: 1440, height: 1000)

    private var statusItem: NSStatusItem?
    private let popover: NSPopover
    private var floatingPanel: FloatingTranslatorPanel?
    private weak var appState: MacRayAppState?
    private var currentContentSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    private var preExpandSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    private var isClosingWithAnimation: Bool = false
    private var themeObserver: NSObjectProtocol?

    private override init() {
        self.popover = NSPopover()
        super.init()
        popover.appearance = nil
        popover.animates = true
        popover.behavior = .transient
        popover.contentSize = Self.defaultTranslatorSize
        popover.delegate = self

        themeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshPopoverAppearanceImmediately()
            }
        }
    }

    private func refreshPopoverAppearanceImmediately() {
        popover.appearance = nil
        if let view = popover.contentViewController?.view {
            view.appearance = nil
            view.needsLayout = true
            view.needsDisplay = true
            view.layoutSubtreeIfNeeded()
            view.window?.invalidateShadow()
        }
        if let panel = floatingPanel {
            panel.appearance = nil
            panel.contentView?.appearance = nil
            panel.contentView?.needsLayout = true
            panel.contentView?.needsDisplay = true
            panel.invalidateShadow()
        }
    }

    public var isShown: Bool {
        popover.isShown || (floatingPanel?.isVisible ?? false)
    }

    public func install(state: MacRayAppState) {
        self.appState = state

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
        let symbolName: String
        if state.isInSecurePasswordField {
            symbolName = "lock.shield.fill"
        } else if !state.permissions.accessibilityGranted || !state.isEventTapRunning {
            symbolName = "exclamationmark.triangle.fill"
        } else {
            symbolName = "keyboard"
        }

        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MacRay") {
            let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            let configured = image.withSymbolConfiguration(config) ?? image
            configured.isTemplate = true
            button.image = configured
        }
        button.imagePosition = state.settings.showLayoutBadgeInMenuBar ? .imageLeading : .imageOnly
        button.title = state.settings.showLayoutBadgeInMenuBar ? " \(state.activeLayoutBadge)" : ""
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard let state = appState else { return }
        togglePopover(state: state)
    }

    public func togglePopover(state: MacRayAppState) {
        if isShown {
            closePopover()
        } else {
            showPopover(state: state)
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
        popover.behavior = state.isTranslatorPinned ? .applicationDefined : .transient

        if !popover.isShown {
            state.isShowingSettingsInWindow = false
            state.isPopoverContentExpanded = false
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 12_000_000)
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    state.isPopoverContentExpanded = true
                }
            }
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    public func closePopover() {
        if let panel = floatingPanel, panel.isVisible {
            panel.orderOut(nil)
            appState?.isPopoverContentExpanded = false
            return
        }
        guard popover.isShown, !isClosingWithAnimation else { return }
        isClosingWithAnimation = true
        if let state = appState {
            withAnimation(.easeIn(duration: 0.16)) {
                state.isPopoverContentExpanded = false
            }
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 155_000_000)
            guard let self else { return }
            self.popover.performClose(nil)
            self.isClosingWithAnimation = false
        }
    }

    public func setPinned(_ pinned: Bool) {
        popover.behavior = pinned ? .applicationDefined : .transient
    }

    public func setFloatingDetached(_ detached: Bool, state: MacRayAppState) {
        state.isFloatingPanelDetached = detached
        if detached {
            popover.performClose(nil)
            showFloatingPanel(state: state, targetSize: currentContentSize)
        } else {
            floatingPanel?.orderOut(nil)
            state.isExpandedReadingMode = false
            currentContentSize = Self.defaultTranslatorSize
            showPopover(state: state)
        }
    }

    public func toggleExpandedWindow(state: MacRayAppState) {
        let targetExpanded = !state.isExpandedReadingMode
        state.isExpandedReadingMode = targetExpanded
        if targetExpanded {
            preExpandSize = currentContentSize
            let visible = (floatingPanel?.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
                ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
            let expandedSize = NSSize(
                width: min(Self.maxSize.width, max(820, round(visible.width * 0.82))),
                height: min(Self.maxSize.height, max(540, round(visible.height * 0.84)))
            )
            state.isFloatingPanelDetached = true
            popover.performClose(nil)
            showFloatingPanel(state: state, targetSize: expandedSize)
        } else {
            let compactSize = preExpandSize.width >= Self.minSize.width ? preExpandSize : Self.defaultTranslatorSize
            updatePopoverSize(compactSize, animated: true)
            if let panel = floatingPanel, panel.isVisible {
                centerPanel(panel, size: compactSize, animated: true)
            }
        }
    }

    private func showFloatingPanel(state: MacRayAppState, targetSize: NSSize) {
        let clamped = clampSize(targetSize)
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
            p.appearance = nil
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.standardWindowButton(.closeButton)?.isHidden = true
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true
            p.isMovableByWindowBackground = true
            p.isFloatingPanel = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.minSize = Self.minSize
            p.maxSize = Self.maxSize
            p.delegate = self
            p.contentViewController = makeRootHostingController(state: state)
            floatingPanel = p
            panel = p
        }

        centerPanel(panel, size: clamped, animated: panel.isVisible)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func centerPanel(_ panel: NSPanel, size: NSSize, animated: Bool) {
        let screenFrame = (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(
            x: round(screenFrame.midX - size.width * 0.5),
            y: round(screenFrame.midY - size.height * 0.5)
        )
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: animated)
    }

    private func clampSize(_ proposed: NSSize) -> NSSize {
        NSSize(
            width: min(max(proposed.width, Self.minSize.width), Self.maxSize.width),
            height: min(max(proposed.height, Self.minSize.height), Self.maxSize.height)
        )
    }

    public func updatePopoverSize(_ proposed: NSSize, animated: Bool = false) {
        let clamped = clampSize(proposed)
        currentContentSize = clamped
        if let panel = floatingPanel, panel.isVisible {
            var frame = panel.frame
            let deltaH = clamped.height - frame.size.height
            frame.size = clamped
            frame.origin.y -= deltaH
            panel.setFrame(frame, display: true, animate: animated)
            return
        }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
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

    public func popoverDidClose(_ notification: Notification) {
        isClosingWithAnimation = false
        if !(floatingPanel?.isVisible ?? false) {
            appState?.isPopoverContentExpanded = false
            appState?.isTranslatorPinned = false
        }
        popover.behavior = .transient
    }

    public func windowWillClose(_ notification: Notification) {
        appState?.isPopoverContentExpanded = false
    }

    public func windowDidResize(_ notification: Notification) {
        if let panel = floatingPanel, panel.isVisible {
            currentContentSize = panel.contentLayoutRect.size
        }
    }
}
