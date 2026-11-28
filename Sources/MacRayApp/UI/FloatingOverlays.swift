import AppKit
import MacRayCore
import SwiftUI

/// Manages the native macOS Menu Bar `NSStatusItem` and anchored `NSPopover` (with centered top pointer arrow),
/// Genie-like open/close animations, dynamic popover resizing (`560...960 × 300...720`), and Pin mode.
@MainActor
public final class StatusBarPopoverController: NSObject, NSPopoverDelegate {
    public static let shared = StatusBarPopoverController()

    public static let minSize = NSSize(width: 700, height: 320)
    public static let defaultTranslatorSize = NSSize(width: 760, height: 370)
    public static let maxSize = NSSize(width: 1080, height: 760)

    private var statusItem: NSStatusItem?
    private let popover: NSPopover
    private weak var appState: MacRayAppState?
    private var currentContentSize: NSSize = StatusBarPopoverController.defaultTranslatorSize
    private var isClosingWithAnimation: Bool = false
    private var themeObserver: NSObjectProtocol?

    private override init() {
        self.popover = NSPopover()
        super.init()
        popover.appearance = nil // Dynamically follow macOS Light/Dark mode & wallpaper appearance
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
        guard let view = popover.contentViewController?.view else { return }
        view.appearance = nil
        view.needsLayout = true
        view.needsDisplay = true
        view.layoutSubtreeIfNeeded()
        view.window?.invalidateShadow()
    }

    public var isShown: Bool {
        popover.isShown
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

        let rootView = MenuBarPopoverView(state: state)
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        popover.contentViewController = hostingController
        popover.contentSize = currentContentSize

        refreshStatusItem(from: state)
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
        if popover.isShown {
            closePopover()
        } else {
            showPopover(state: state)
        }
    }

    public func showPopover(state: MacRayAppState) {
        if statusItem == nil || popover.contentViewController == nil {
            install(state: state)
        }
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

    public func updatePopoverSize(_ proposed: NSSize, animated: Bool = false) {
        let clamped = NSSize(
            width: min(max(proposed.width, Self.minSize.width), Self.maxSize.width),
            height: min(max(proposed.height, Self.minSize.height), Self.maxSize.height)
        )
        currentContentSize = clamped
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
        currentContentSize
    }

    public func popoverDidClose(_ notification: Notification) {
        isClosingWithAnimation = false
        appState?.isPopoverContentExpanded = false
        appState?.isTranslatorPinned = false
        popover.behavior = .transient
    }
}
