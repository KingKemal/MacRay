import AppKit
import MacRayDesktopKit
import SwiftUI

// MARK: - Unified MacRay Button & Control Design System (Liquid Glass 120Hz)

public enum MacRayButtonControlSize: Sendable, Equatable {
    case regular   // 36pt — main translator & onboarding action toolbars
    case compact   // 32pt — settings cards & popovers
    case inline    // 30pt — floating inline selection bar

    public var height: CGFloat {
        switch self {
        case .regular: return MacRayLayoutMetrics.buttonHeight
        case .compact: return MacRayLayoutMetrics.settingsButtonHeight
        case .inline: return 30
        }
    }

    public var horizontalPadding: CGFloat {
        switch self {
        case .regular: return 14
        case .compact: return 13
        case .inline: return 11
        }
    }

    public var fontSize: CGFloat {
        switch self {
        case .regular: return 13.5
        case .compact: return 13.0
        case .inline: return 12.0
        }
    }
}

/// 1. `Primary` — main call-to-action (`Перевести`, `Вставить в…`, `Войти с Apple`, `Проверить`, `Сохранить`).
public struct MacRayPrimaryButtonStyle: ButtonStyle {
    public var size: MacRayButtonControlSize
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(
        size: MacRayButtonControlSize = .regular,
        fullWidth: Bool = false,
        minWidth: CGFloat? = nil
    ) {
        self.size = size
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        MacRayPrimaryButtonBody(
            configuration: configuration,
            size: size,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct MacRayPrimaryButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let size: MacRayButtonControlSize
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed

        configuration.label
            .font(.system(size: size.fontSize, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(fullWidth ? 0.86 : 1.0)
            .allowsTightening(true)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .foregroundStyle(Color.white.opacity(isEnabled ? 1.0 : 0.74))
            .padding(.horizontal, size.horizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: size.height,
                maxHeight: size.height,
                alignment: .center
            )
            .background {
                ZStack {
                    Capsule()
                        .fill(AppleLiquidGlassTokens.systemBlueFill(colorScheme: colorScheme, opacity: isEnabled ? 1.0 : 0.45))
                    Capsule()
                        .fill(AppleLiquidGlassTokens.primaryTopSpecularSheen(isPressed: pressed))
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(hovered ? 0.56 : 0.42), location: 0.0),
                                    .init(color: Color.white.opacity(0.08), location: 0.5),
                                    .init(color: Color.white.opacity(0.20), location: 1.0),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                }
            }
            .brightness(hovered ? 0.04 : (pressed ? -0.04 : 0.0))
            .shadow(
                color: isEnabled ? AppleLiquidGlassTokens.blueGlowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 2 : (hovered ? 9 : 7),
                x: 0,
                y: pressed ? 1 : (hovered ? 3.5 : 2.5)
            )
            .scaleEffect(pressed ? 0.975 : 1.0)
            .contentShape(Capsule())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// 2. `Secondary` — standard frosted Liquid Glass action (`Из буфера`, `Копировать`, `Папка логов`, `Сбросить размер`).
public struct MacRaySecondaryButtonStyle: ButtonStyle {
    public var size: MacRayButtonControlSize
    public var tint: Color?
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(
        size: MacRayButtonControlSize = .regular,
        tint: Color? = nil,
        fullWidth: Bool = false,
        minWidth: CGFloat? = nil
    ) {
        self.size = size
        self.tint = tint
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        MacRaySecondaryButtonBody(
            configuration: configuration,
            size: size,
            tint: tint,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct MacRaySecondaryButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let size: MacRayButtonControlSize
    let tint: Color?
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed

        configuration.label
            .font(.system(size: size.fontSize, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(fullWidth ? 0.86 : 1.0)
            .allowsTightening(true)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .foregroundStyle(
                (tint ?? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    .opacity(isEnabled ? 1.0 : 0.48)
            )
            .padding(.horizontal, size.horizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: size.height,
                maxHeight: size.height,
                alignment: .center
            )
            .background {
                AppleFrostedGlassSurface(
                    shape: Capsule(),
                    tint: isEnabled ? tint : nil,
                    isHovered: hovered,
                    isPressed: pressed,
                    rimWidth: 0.75
                )
            }
            .shadow(
                color: isEnabled ? AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme) : .clear,
                radius: AppleLiquidGlassTokens.featherShadowRadius(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed),
                x: 0,
                y: AppleLiquidGlassTokens.featherShadowY(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed)
            )
            .scaleEffect(pressed ? 0.975 : 1.0)
            .contentShape(Capsule())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// 3. `Destructive` — terminating / destructive actions (`Завершить MacRay`, `Сбросить шорткаты`, `Очистить`).
public struct MacRayDestructiveButtonStyle: ButtonStyle {
    public var size: MacRayButtonControlSize
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(
        size: MacRayButtonControlSize = .compact,
        fullWidth: Bool = false,
        minWidth: CGFloat? = nil
    ) {
        self.size = size
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        MacRayDestructiveButtonBody(
            configuration: configuration,
            size: size,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct MacRayDestructiveButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let size: MacRayButtonControlSize
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed
        let redText = colorScheme == .dark
            ? Color(red: 1.0, green: 0.42, blue: 0.42)
            : Color(red: 0.80, green: 0.14, blue: 0.18)

        configuration.label
            .font(.system(size: size.fontSize, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(fullWidth ? 0.86 : 1.0)
            .allowsTightening(true)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .foregroundStyle(redText.opacity(isEnabled ? 1.0 : 0.45))
            .padding(.horizontal, size.horizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: size.height,
                maxHeight: size.height,
                alignment: .center
            )
            .background {
                ZStack {
                    AppleFrostedGlassSurface(
                        shape: Capsule(),
                        tint: isEnabled ? .red : nil,
                        isHovered: hovered,
                        isPressed: pressed,
                        rimWidth: 0.75
                    )
                    Capsule()
                        .fill(Color.red.opacity(hovered ? 0.08 : (pressed ? 0.14 : 0.03)))
                    Capsule()
                        .strokeBorder(
                            Color.red.opacity(isEnabled ? (hovered ? 0.56 : 0.36) : 0.16),
                            lineWidth: 0.75
                        )
                }
            }
            .shadow(
                color: isEnabled ? AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme) : .clear,
                radius: AppleLiquidGlassTokens.featherShadowRadius(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed),
                x: 0,
                y: AppleLiquidGlassTokens.featherShadowY(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed)
            )
            .scaleEffect(pressed ? 0.975 : 1.0)
            .contentShape(Capsule())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// 4. `Chip / Segmented` — unified compact Liquid Glass pill switchers (tones, refinements, theme `Авто / Светлая / Тёмная`, tabs, filters).
public struct MacRaySegmentedOption<Value: Hashable>: Identifiable {
    public let value: Value
    public let title: String
    public let symbolName: String?

    public var id: Value { value }

    public init(value: Value, title: String, symbolName: String? = nil) {
        self.value = value
        self.title = title
        self.symbolName = symbolName
    }
}

public struct MacRaySegmentedControl<Value: Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme
    let options: [MacRaySegmentedOption<Value>]
    @Binding var selection: Value
    var expandEqually: Bool
    var height: CGFloat

    @Namespace private var segmentNamespace

    public init(
        options: [MacRaySegmentedOption<Value>],
        selection: Binding<Value>,
        expandEqually: Bool = false,
        height: CGFloat = 28
    ) {
        self.options = options
        self._selection = selection
        self.expandEqually = expandEqually
        self.height = height
    }

    public var body: some View {
        LiquidGlassPillTrack(horizontalPadding: 3, verticalPadding: 3) {
            HStack(alignment: .center, spacing: 3) {
                ForEach(options) { option in
                    MacRaySegmentChipItem(
                        title: option.title,
                        symbolName: option.symbolName,
                        isSelected: selection == option.value,
                        expandEqually: expandEqually,
                        height: height,
                        namespace: segmentNamespace
                    ) {
                        HapticFeedback.light()
                        withAnimation(MacRayMotion.selectionSpring) {
                            selection = option.value
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: !expandEqually, vertical: true)
    }
}

private struct MacRaySegmentChipItem: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    let symbolName: String?
    let isSelected: Bool
    let expandEqually: Bool
    let height: CGFloat
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let hovered = isEnabled && isHovered && !isSelected
        Button(action: action) {
            HStack(alignment: .center, spacing: 4) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: !expandEqually, vertical: false)
                    .minimumScaleFactor(expandEqually ? 0.88 : 1.0)
                    .allowsTightening(true)
            }
            .foregroundStyle(
                isSelected
                    ? Color.white
                    : (hovered
                        ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(isEnabled ? 0.82 : 0.48))
            )
            .padding(.horizontal, 10)
            .frame(maxWidth: expandEqually ? .infinity : nil)
            .frame(height: height, alignment: .center)
            .background {
                if isSelected {
                    TactileActivePillBackground()
                        .opacity(isEnabled ? 1.0 : 0.65)
                        .matchedGeometryEffect(id: "macRayActiveSegment", in: namespace)
                } else if hovered {
                    TactileHoverPillBackground()
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(MacRayMotion.hoverEase, value: hovered)
    }
}

/// Standalone `Chip` button (for model presets, inline tones/refinements, filter tags).
public struct MacRayChipButtonStyle: ButtonStyle {
    public var isSelected: Bool
    public var activeTint: Color?
    public var height: CGFloat
    public var monospaced: Bool

    public init(
        isSelected: Bool,
        activeTint: Color? = nil,
        height: CGFloat = 26,
        monospaced: Bool = false
    ) {
        self.isSelected = isSelected
        self.activeTint = activeTint
        self.height = height
        self.monospaced = monospaced
    }

    public func makeBody(configuration: Configuration) -> some View {
        MacRayChipButtonBody(
            configuration: configuration,
            isSelected: isSelected,
            activeTint: activeTint,
            height: height,
            monospaced: monospaced
        )
    }
}

private struct MacRayChipButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let isSelected: Bool
    let activeTint: Color?
    let height: CGFloat
    let monospaced: Bool

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !isSelected && !pressed

        configuration.label
            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: monospaced ? .monospaced : .default))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(
                isSelected
                    ? Color.white
                    : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        .opacity(isEnabled ? (hovered ? 1.0 : 0.86) : 0.45)
            )
            .padding(.horizontal, 10)
            .frame(height: height, alignment: .center)
            .background {
                if isSelected {
                    if let activeTint {
                        Capsule()
                            .fill(activeTint)
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75))
                    } else {
                        TactileActivePillBackground()
                    }
                } else {
                    Capsule()
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(hovered ? 0.12 : 0.08)
                                : Color.black.opacity(hovered ? 0.085 : 0.055)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme).opacity(0.65), lineWidth: 0.75)
                        )
                }
            }
            .scaleEffect(pressed ? 0.97 : 1.0)
            .contentShape(Capsule())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// 5. `IconButton` — uniform circular hit area, border, and hover/pressed/disabled states across all toolbars.
public struct MacRayIconButtonStyle: ButtonStyle {
    public var diameter: CGFloat
    public var isActive: Bool
    public var isDestructive: Bool

    public init(
        diameter: CGFloat = MacRayLayoutMetrics.utilityButtonSize,
        isActive: Bool = false,
        isDestructive: Bool = false
    ) {
        self.diameter = diameter
        self.isActive = isActive
        self.isDestructive = isDestructive
    }

    public func makeBody(configuration: Configuration) -> some View {
        if isDestructive {
            TactileIconButtonStyle(tint: .red, diameter: diameter)
                .makeBody(configuration: configuration)
        } else if isActive {
            TactileTopBarIconButtonStyle(width: diameter, isActive: true)
                .makeBody(configuration: configuration)
        } else {
            TactileIconButtonStyle(tint: nil, diameter: diameter)
                .makeBody(configuration: configuration)
        }
    }
}

// MARK: - Unified Settings Card & Row Divider (Block 5)

/// Canonical Liquid Glass Settings Card: uniform `18pt` continuous radius, softened light `#FBFAFE` / dark `#1E1C26` surface,
/// crisp `0.75pt` hairline rim, title with accent icon, concise optional subtitle, and clean row spacing.
public struct SettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String?
    let subtitle: String?
    let symbolName: String?
    let accent: Color
    let content: Content

    public init(
        title: String? = nil,
        subtitle: String? = nil,
        symbolName: String? = nil,
        accent: Color = .accentColor,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.accent = accent
        self.content = content()
    }

    public var body: some View {
        GlassSectionCard(title: nil, symbolName: nil, accent: accent) {
            VStack(alignment: .leading, spacing: 12) {
                if title != nil || subtitle != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        if let title {
                            HStack(spacing: 8) {
                                if let symbolName {
                                    Image(systemName: symbolName)
                                        .font(.system(size: 14.5, weight: .semibold))
                                        .foregroundStyle(accent)
                                }
                                Text(title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                            }
                        }
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 12.5))
                                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                content
            }
        }
    }
}

public struct SettingsCardDivider: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(AppleLiquidGlassTokens.hairlineSeparator(colorScheme: colorScheme))
            .frame(height: 0.75)
    }
}
