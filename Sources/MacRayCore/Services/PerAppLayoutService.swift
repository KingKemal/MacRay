import AppKit
import Foundation

public struct ActiveAppContext: Equatable, Sendable {
    public let bundleIdentifier: String
    public let appName: String

    public init(bundleIdentifier: String, appName: String) {
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
    }
}

public struct AppPolicyEvaluation: Equatable, Sendable {
    public let allowAutoSwitch: Bool

    public init(allowAutoSwitch: Bool) {
        self.allowAutoSwitch = allowAutoSwitch
    }

    public static let allowAll = AppPolicyEvaluation(allowAutoSwitch: true)
}

/// Manages per-application keyboard layout memory and per-app feature exception rules.
public actor PerAppLayoutService {
    private var rememberedLayouts: [String: String] = [:]
    private var rulesByBundleID: [String: AppExceptionRule] = [:]
    private var perAppMemoryEnabled: Bool = true
    private var activeApp: ActiveAppContext?

    public init(rules: [AppExceptionRule] = AppExceptionRule.defaultRules, perAppMemoryEnabled: Bool = true) {
        self.perAppMemoryEnabled = perAppMemoryEnabled
        for rule in rules {
            self.rulesByBundleID[rule.bundleIdentifier] = rule
            if let layoutID = rule.rememberedLayoutID {
                self.rememberedLayouts[rule.bundleIdentifier] = layoutID
            }
        }
    }

    public func updateConfiguration(rules: [AppExceptionRule], perAppMemoryEnabled: Bool) {
        self.perAppMemoryEnabled = perAppMemoryEnabled
        self.rulesByBundleID = Dictionary(uniqueKeysWithValues: rules.map { ($0.bundleIdentifier, $0) })
        for rule in rules {
            if let layoutID = rule.rememberedLayoutID {
                self.rememberedLayouts[rule.bundleIdentifier] = layoutID
            }
        }
    }

    public func recordLayout(_ layoutID: String, for bundleIdentifier: String) {
        guard perAppMemoryEnabled, !bundleIdentifier.isEmpty else { return }
        rememberedLayouts[bundleIdentifier] = layoutID
    }

    public func rememberedLayout(for bundleIdentifier: String) -> String? {
        guard perAppMemoryEnabled else { return nil }
        return rememberedLayouts[bundleIdentifier]
    }

    public func policy(for bundleIdentifier: String?) -> AppPolicyEvaluation {
        guard let bundleIdentifier, let rule = rulesByBundleID[bundleIdentifier] else {
            return .allowAll
        }
        return AppPolicyEvaluation(
            allowAutoSwitch: !rule.disableAutoSwitch
        )
    }

    /// Updates frontmost application and returns the layout ID to restore if memory is enabled.
    public func handleFrontmostAppChanged(
        to newApp: ActiveAppContext,
        previousLayoutID: String?
    ) -> String? {
        if let previous = activeApp, let previousLayoutID, perAppMemoryEnabled {
            rememberedLayouts[previous.bundleIdentifier] = previousLayoutID
        }
        activeApp = newApp
        guard perAppMemoryEnabled else { return nil }
        return rememberedLayouts[newApp.bundleIdentifier]
    }

    public func currentApp() -> ActiveAppContext? {
        activeApp
    }

    @MainActor
    public static func queryFrontmostApplication() -> ActiveAppContext? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundleID = app.bundleIdentifier else {
            return nil
        }
        return ActiveAppContext(
            bundleIdentifier: bundleID,
            appName: app.localizedName ?? bundleID
        )
    }
}
