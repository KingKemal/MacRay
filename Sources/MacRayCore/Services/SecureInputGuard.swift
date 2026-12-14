import ApplicationServices
import Carbon
import Foundation

public struct SecureInputSnapshot: Equatable, Sendable {
    public let isCarbonSecureInputEnabled: Bool
    public let focusedElementRole: String?
    public let focusedElementSubrole: String?
    public let focusedElementDescription: String?

    public init(
        isCarbonSecureInputEnabled: Bool,
        focusedElementRole: String? = nil,
        focusedElementSubrole: String? = nil,
        focusedElementDescription: String? = nil
    ) {
        self.isCarbonSecureInputEnabled = isCarbonSecureInputEnabled
        self.focusedElementRole = focusedElementRole
        self.focusedElementSubrole = focusedElementSubrole
        self.focusedElementDescription = focusedElementDescription
    }

    /// True if ANY password/secure input indicator is active.
    public var isProtectedPasswordContext: Bool {
        if isCarbonSecureInputEnabled { return true }

        let role = focusedElementRole?.lowercased() ?? ""
        let subrole = focusedElementSubrole?.lowercased() ?? ""
        let desc = focusedElementDescription?.lowercased() ?? ""

        if subrole == "axsecuretextfield" || role == "axsecuretextfield" {
            return true
        }
        if subrole.contains("password") || role.contains("password") {
            return true
        }
        if desc.contains("password") || desc.contains("пароль") || desc.contains("passcode") || desc.contains("pin code") {
            return true
        }
        return false
    }
}

public protocol SecureInputChecking: Sendable {
    func currentSnapshot() -> SecureInputSnapshot
}

/// Continuously verifies both Carbon `IsSecureEventInputEnabled()` AND the macOS Accessibility
/// focused UI element (`AXSecureTextField` / password role) so password fields are NEVER intercepted.
public final class SystemSecureInputGuard: SecureInputChecking {
    public init() {}

    public func currentSnapshot() -> SecureInputSnapshot {
        let carbonSecure = IsSecureEventInputEnabled()
        if carbonSecure {
            return SecureInputSnapshot(isCarbonSecureInputEnabled: true)
        }

        guard AXIsProcessTrusted() else {
            return SecureInputSnapshot(isCarbonSecureInputEnabled: false)
        }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef)
        guard status == .success, let focusedRef, CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return SecureInputSnapshot(isCarbonSecureInputEnabled: false)
        }

        let focusedElement = unsafeDowncast(focusedRef, to: AXUIElement.self)
        let role = copyStringAttribute(focusedElement, attribute: kAXRoleAttribute as CFString)
        let subrole = copyStringAttribute(focusedElement, attribute: kAXSubroleAttribute as CFString)
        let description = copyStringAttribute(focusedElement, attribute: kAXDescriptionAttribute as CFString)

        return SecureInputSnapshot(
            isCarbonSecureInputEnabled: false,
            focusedElementRole: role,
            focusedElementSubrole: subrole,
            focusedElementDescription: description
        )
    }

    private func copyStringAttribute(_ element: AXUIElement, attribute: CFString) -> String? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success, let stringValue = value as? String else {
            return nil
        }
        return stringValue
    }

    /// Returns `true` when the currently focused UI element has an active IME marked-text composition
    /// (e.g., Japanese, Chinese, Korean, or dead-key accent composition via `AXMarkedTextRange`),
    /// so layout auto-switching and word hooks never corrupt active IME candidate selection.
    public static func isIMECompositionActive() -> Bool {
        guard AXIsProcessTrusted() else { return false }
        var focusedRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            AXUIElementCreateSystemWide(),
            kAXFocusedUIElementAttribute as CFString,
            &focusedRef
        )
        guard status == .success, let focusedRef, CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return false
        }
        let element = unsafeDowncast(focusedRef, to: AXUIElement.self)
        var markedRef: CFTypeRef?
        let markedStatus = AXUIElementCopyAttributeValue(element, "AXMarkedTextRange" as CFString, &markedRef)
        guard markedStatus == .success, let markedRef, CFGetTypeID(markedRef) == AXValueGetTypeID() else {
            return false
        }
        let axVal = unsafeDowncast(markedRef, to: AXValue.self)
        var range = CFRange(location: 0, length: 0)
        if AXValueGetValue(axVal, .cfRange, &range), range.length > 0 {
            return true
        }
        return false
    }
}
