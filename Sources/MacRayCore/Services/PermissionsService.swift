import AppKit
import ApplicationServices
import Foundation

public struct SystemPermissionsStatus: Equatable, Sendable {
    public let accessibilityGranted: Bool

    public init(accessibilityGranted: Bool) {
        self.accessibilityGranted = accessibilityGranted
    }
}

/// MacRay v1.3.1 requires ONLY Accessibility permission (zero microphone or speech permissions).
public enum PermissionsService {
    public static func currentStatus() -> SystemPermissionsStatus {
        SystemPermissionsStatus(accessibilityGranted: AXIsProcessTrusted())
    }

    @MainActor
    public static func promptAccessibilityPermission() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: kCFBooleanTrue as Any] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @MainActor
    public static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor
    public static func openTranslationLanguageSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
