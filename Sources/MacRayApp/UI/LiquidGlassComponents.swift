import AppKit
import MacRayDesktopKit
import SwiftUI

/// Shared symmetry & geometry metrics ensuring uniform button heights, corner radii, and spacing across all views.
public enum MacRayLayoutMetrics {
    public static let buttonHeight: CGFloat = 36
    public static let settingsButtonHeight: CGFloat = 32
    public static let buttonCornerRadius: CGFloat = 18
    public static let cardCornerRadius: CGFloat = 18
    public static let buttonHorizontalPadding: CGFloat = 14
    public static let iconButtonWidth: CGFloat = 36
    public static let utilityButtonSize: CGFloat = 30
    public static let utilityButtonSpacing: CGFloat = 6
    public static let columnGutter: CGFloat = 12
    public static let horizontalMargin: CGFloat = 12
    public static let buttonSpacing: CGFloat = 10
    public static let languageTabHeight: CGFloat = 28
    public static let languageTabCornerRadius: CGFloat = 14
    public static let toneSegmentHeight: CGFloat = ToneStripLayoutPolicy.segmentHeight
    public static let toneTrackHorizontalPadding: CGFloat = ToneStripLayoutPolicy.trackHorizontalPadding
    public static let toneTrackVerticalPadding: CGFloat = ToneStripLayoutPolicy.trackVerticalPadding
    public static let toneStripHeight: CGFloat = ToneStripLayoutPolicy.trackHeight
    public static let toneSegmentSpacing: CGFloat = ToneStripLayoutPolicy.segmentSpacing
    public static let toneSegmentHorizontalPadding: CGFloat = ToneStripLayoutPolicy.segmentHorizontalPadding
    public static let inlineChipHeight: CGFloat = 26
    public static let windowHeaderHeight: CGFloat = 46
    public static let languageBarHeight: CGFloat = 46
    public static let bottomToolbarHeight: CGFloat = 58
    public static let topBarHeight: CGFloat = 54
}

/// Apple Liquid Glass continuous `16pt` rounded settings card (`white 0.82` + `black 0.08` hairline in Light Mode /
/// `white 0.06` + refractive rim in Dark Mode) — clean elevation against the popover glass canvas.
public struct GlassSectionCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String?
    let symbolName: String?
    let accent: Color
    let content: Content

    public init(
        title: String? = nil,
        symbolName: String? = nil,
        accent: Color = .accentColor,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.symbolName = symbolName
        self.accent = accent
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: MacRayLayoutMetrics.cardCornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 9) {
                    if let symbolName {
                        Image(systemName: symbolName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    Text(title)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                shape
                    .fill(
                        colorScheme == .dark
                            ? AppleLiquidGlassTokens.darkCardSurface.opacity(0.76)
                            : AppleLiquidGlassTokens.softLightCardSurface.opacity(0.90)
                    )
                if colorScheme == .light {
                    shape.strokeBorder(Color.black.opacity(0.08), lineWidth: 0.75)
                    shape
                        .inset(by: 0.75)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: AppleLiquidGlassTokens.softLightCardSurface.opacity(0.92), location: 0.0),
                                    .init(color: AppleLiquidGlassTokens.softLightCardSurface.opacity(0.24), location: 0.35),
                                    .init(color: Color.clear, location: 1.0),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                } else {
                    shape
                        .strokeBorder(
                            AppleLiquidGlassTokens.refractiveRim(colorScheme: colorScheme),
                            lineWidth: 0.7
                        )
                }
            }
        }
        .shadow(
            color: colorScheme == .dark
                ? AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme).opacity(0.65)
                : Color.black.opacity(0.06),
            radius: colorScheme == .dark ? 6 : 5,
            x: 0,
            y: 2
        )
    }
}

// MARK: - Apple Liquid Glass Button Styles (Light & Dark Mode HIG)

/// Vibrant Apple System Blue Liquid Glass `Capsule` action button (`34pt` Translator / `30pt` Settings).
public struct PrimaryPillButtonStyle: ButtonStyle {
    public var fullWidth: Bool
    public var minWidth: CGFloat?
    public var height: CGFloat

    public init(fullWidth: Bool = false, minWidth: CGFloat? = nil, height: CGFloat = MacRayLayoutMetrics.buttonHeight) {
        self.fullWidth = fullWidth
        self.minWidth = minWidth
        self.height = height
    }

    public func makeBody(configuration: Configuration) -> some View {
        let size: MacRayButtonControlSize = height <= 30 ? .inline : (height <= 33 ? .compact : .regular)
        MacRayPrimaryButtonStyle(size: size, fullWidth: fullWidth, minWidth: minWidth)
            .makeBody(configuration: configuration)
    }
}

/// Pure frosted Apple Liquid Glass `Capsule` secondary button matching Apple's `Cancel` / `Don't Allow` pills.
public struct CleanBorderedButtonStyle: ButtonStyle {
    public var tintColor: Color?
    public var fullWidth: Bool
    public var minWidth: CGFloat?
    public var height: CGFloat

    public init(
        tint: Color? = nil,
        fullWidth: Bool = false,
        minWidth: CGFloat? = nil,
        height: CGFloat = MacRayLayoutMetrics.buttonHeight
    ) {
        self.tintColor = tint
        self.fullWidth = fullWidth
        self.minWidth = minWidth
        self.height = height
    }

    public func makeBody(configuration: Configuration) -> some View {
        let size: MacRayButtonControlSize = height <= 30 ? .inline : (height <= 33 ? .compact : .regular)
        if tintColor == .red {
            MacRayDestructiveButtonStyle(size: size, fullWidth: fullWidth, minWidth: minWidth)
                .makeBody(configuration: configuration)
        } else {
            MacRaySecondaryButtonStyle(size: size, tint: tintColor, fullWidth: fullWidth, minWidth: minWidth)
                .makeBody(configuration: configuration)
        }
    }
}

/// Frosted Apple Liquid Glass circular icon button (`34×34` Translator / `30×30` Settings).
public struct CleanIconButtonStyle: ButtonStyle {
    public var tintColor: Color?
    public var diameter: CGFloat

    public init(tint: Color? = nil, diameter: CGFloat = MacRayLayoutMetrics.buttonHeight) {
        self.tintColor = tint
        self.diameter = diameter
    }

    public func makeBody(configuration: Configuration) -> some View {
        MacRayIconButtonStyle(diameter: diameter, isDestructive: tintColor == .red)
            .makeBody(configuration: configuration)
    }
}

/// Compact frosted Apple Liquid Glass circular top-bar button (`30×30`) for Settings close `×`.
public struct TopBarIconButtonStyle: ButtonStyle {
    public var width: CGFloat
    public var isActive: Bool
    public var showsBorder: Bool

    public init(
        width: CGFloat = 30,
        isActive: Bool = false,
        showsBorder: Bool = false
    ) {
        self.width = width
        self.isActive = isActive
        self.showsBorder = showsBorder
    }

    public func makeBody(configuration: Configuration) -> some View {
        MacRayIconButtonStyle(diameter: width, isActive: isActive)
            .makeBody(configuration: configuration)
    }
}

// MARK: - Self-Documenting Settings Controls

/// Self-documenting toggle with comfortable `14.5pt` label and `13pt` helper description beneath.
public struct DescribedToggle: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let description: String
    @Binding var isOn: Bool

    public init(title: String, description: String, isOn: Binding<Bool>) {
        self.title = title
        self.description = description
        self._isOn = isOn
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $isOn) {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
            }
            .toggleStyle(.switch)

            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}

/// Self-documenting picker with `14.5pt` label and `13pt` helper description beneath.
public struct DescribedPicker<SelectionValue: Hashable, Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let description: String
    @Binding var selection: SelectionValue
    let content: Content

    public init(
        title: String,
        description: String,
        selection: Binding<SelectionValue>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.description = description
        self._selection = selection
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Spacer()
                Picker("", selection: $selection) {
                    content
                }
                .labelsHidden()
                .font(.system(size: 14))
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: 320, alignment: .trailing)
            }
            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}

/// Self-documenting shortcut selector with crisp monospaced shortcut badge (`14pt`, `height: 34`),
/// custom key-combo recording, and inline duplicate-shortcut warning.
public struct DescribedShortcutRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let description: String
    @Binding var binding: HotkeyBinding
    let presets: [HotkeyBinding]
    let recordLabel: String
    let pressKeysLabel: String
    let conflictMessage: String?

    @State private var isRecording = false
    @State private var keyMonitor: Any?

    public init(
        title: String,
        description: String,
        binding: Binding<HotkeyBinding>,
        presets: [HotkeyBinding],
        recordLabel: String = "Записать клавиши…",
        pressKeysLabel: String = "Нажмите клавиши… (Esc)",
        conflictMessage: String? = nil
    ) {
        self.title = title
        self.description = description
        self._binding = binding
        self.presets = presets
        self.recordLabel = recordLabel
        self.pressKeysLabel = pressKeysLabel
        self.conflictMessage = conflictMessage
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Spacer()

                if isRecording {
                    Button {
                        stopRecording()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "record.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                            Text(pressKeysLabel)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
                        .frame(height: MacRayLayoutMetrics.buttonHeight)
                        .background(
                            Capsule()
                                .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.accentColor.opacity(0.75), lineWidth: 1.2)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                } else {
                    Menu {
                        ForEach(presets, id: \.self) { preset in
                            Button {
                                binding = preset
                            } label: {
                                if preset == binding {
                                    Label(preset.displayString, systemImage: "checkmark")
                                } else {
                                    Text(preset.displayString)
                                }
                            }
                        }
                        Divider()
                        Button {
                            startRecording()
                        } label: {
                            Label(recordLabel, systemImage: "keyboard")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: conflictMessage != nil ? "exclamationmark.triangle.fill" : "command")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(
                                    conflictMessage != nil
                                        ? Color.orange
                                        : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                                )
                            Text(binding.displayString)
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                        .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
                        .frame(height: MacRayLayoutMetrics.buttonHeight)
                        .background(
                            AppleFrostedGlassSurface(
                                shape: Capsule(),
                                rimWidth: conflictMessage != nil ? 1.1 : 0.75
                            )
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.orange.opacity(conflictMessage != nil ? 0.72 : 0), lineWidth: 1.1)
                        )
                        .shadow(
                            color: AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme),
                            radius: AppleLiquidGlassTokens.featherShadowRadius(colorScheme: colorScheme),
                            x: 0,
                            y: AppleLiquidGlassTokens.featherShadowY(colorScheme: colorScheme)
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }
            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            if let conflictMessage, !conflictMessage.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(conflictMessage)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(Color.orange)
                .padding(.top, 1)
            }
        }
        .padding(.vertical, 3)
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape cancels recording
                stopRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var mods: KeyModifiers = []
            if flags.contains(.command) { mods.insert(.command) }
            if flags.contains(.option) { mods.insert(.option) }
            if flags.contains(.control) { mods.insert(.control) }
            if flags.contains(.shift) { mods.insert(.shift) }

            // Require at least one primary modifier (⌘, ⌥, or ⌃) so regular typing keys stay safe.
            let hasPrimaryModifier = mods.contains(.command) || mods.contains(.option) || mods.contains(.control)
            guard hasPrimaryModifier, let label = HotkeyBinding.keyLabel(for: event.keyCode) else {
                NSSound.beep()
                return nil
            }

            binding = HotkeyBinding(keyCode: event.keyCode, modifiers: mods, keyLabel: label)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        isRecording = false
    }
}
