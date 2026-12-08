import AppKit
import MacRayDesktopKit
import SwiftUI

@MainActor
final class MacRayAppDelegate: NSObject, NSApplicationDelegate {
    let appState = MacRayAppState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        StatusBarPopoverController.shared.install(state: appState)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        StatusBarPopoverController.shared.showPopover(state: appState)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        let state = appState
        Task { @MainActor in
            await state.shutdown()
        }
    }
}

@main
struct MacRayApp: App {
    @NSApplicationDelegateAdaptor(MacRayAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
