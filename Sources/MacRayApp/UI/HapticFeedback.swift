import AppKit

/// Native macOS Force Touch trackpad haptic feedback helper (`NSHapticFeedbackManager`).
/// Respects the user's `hapticFeedbackEnabled` preference (enabled by default).
@MainActor
public enum HapticFeedback {
    public static var isEnabled: Bool = true

    /// Light crisp tick for navigation pills, language tabs, swap `⇄`, toggles, and utility icons.
    public static func light() {
        guard isEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// Confident medium pulse for primary actions (`Перевести`, `Копировать`, `Вставить`, successful key test).
    public static func medium() {
        guard isEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }

    /// Subtle micro-feedback for spellcheck suggestion replacement and copy confirmation.
    public static func subtle() {
        guard isEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
}
