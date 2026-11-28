import SwiftUI

// MARK: - Tactile 3D Palette & Surface Helpers (Light + Dark Mode)

enum TactilePalette {
    static func primaryGradient(isPressed: Bool, isHovered: Bool, isEnabled: Bool) -> LinearGradient {
        let top = Color(red: 0.180, green: 0.608, blue: 1.000)   // #2E9BFF
        let bottom = Color(red: 0.000, green: 0.388, blue: 0.898) // #0063E5
        if !isEnabled {
            return LinearGradient(
                colors: [top.opacity(0.42), bottom.opacity(0.42)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        if isPressed {
            return LinearGradient(
                colors: [
                    Color(red: 0.090, green: 0.480, blue: 0.940),
                    Color(red: 0.000, green: 0.340, blue: 0.820),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [top, bottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func primarySpecularBevel(isPressed: Bool) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isPressed ? 0.14 : 0.44),
                Color.white.opacity(0.06),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func secondarySurfaceGradient(
        colorScheme: ColorScheme,
        tintColor: Color?,
        isPressed: Bool,
        isHovered: Bool,
        isEnabled: Bool
    ) -> LinearGradient {
        if colorScheme == .dark {
            // Elevated dark graphite hardware-key surface (#34363C -> #24262B), clearly raised above popover canvas
            let top = isPressed
                ? Color(red: 0.165, green: 0.176, blue: 0.200)
                : Color(red: 0.204, green: 0.212, blue: 0.235) // #34363C
            let bottom = isPressed
                ? Color(red: 0.129, green: 0.137, blue: 0.157)
                : Color(red: 0.141, green: 0.149, blue: 0.169) // #24262B
            return LinearGradient(
                colors: [top.opacity(isEnabled ? 1.0 : 0.60), bottom.opacity(isEnabled ? 1.0 : 0.60)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            // Refined Soft-3D light key surface (#FFFFFF -> #EFF2F7)
            let top = isPressed
                ? Color(red: 0.935, green: 0.949, blue: 0.973)
                : Color.white
            let bottom = isPressed
                ? Color(red: 0.885, green: 0.906, blue: 0.941)
                : Color(red: 0.937, green: 0.949, blue: 0.969) // #EFF2F7
            return LinearGradient(
                colors: [top.opacity(isEnabled ? 1.0 : 0.72), bottom.opacity(isEnabled ? 1.0 : 0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    static func secondarySpecularBevel(
        colorScheme: ColorScheme,
        tintColor: Color?,
        isPressed: Bool,
        isHovered: Bool
    ) -> LinearGradient {
        if let tintColor {
            return LinearGradient(
                colors: [
                    tintColor.opacity(isPressed ? 0.30 : (colorScheme == .dark ? 0.58 : 0.48)),
                    tintColor.opacity(colorScheme == .dark ? 0.20 : 0.22),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        if colorScheme == .dark {
            return LinearGradient(
                colors: [
                    Color.white.opacity(isPressed ? 0.08 : (isHovered ? 0.30 : 0.24)),
                    Color.white.opacity(0.03),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    Color.white.opacity(isPressed ? 0.45 : 0.96),
                    Color.black.opacity(isHovered ? 0.14 : 0.09),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    static func pressedInnerTopShade(colorScheme: ColorScheme) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.black.opacity(colorScheme == .dark ? 0.32 : 0.14),
                Color.clear,
            ],
            startPoint: .top,
            endPoint: .center
        )
    }

    static func primaryAmbientShadowColor(colorScheme: ColorScheme) -> Color {
        Color(red: 0.0, green: 0.45, blue: 1.0).opacity(colorScheme == .dark ? 0.42 : 0.32)
    }

    static func primaryContactShadowColor(colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.50 : 0.14)
    }

    static func secondaryAmbientShadowColor(colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.55 : 0.11)
    }

    static func secondaryContactShadowColor(colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.65 : 0.07)
    }
}

// MARK: - 1. Tactile Primary 3D Capsule Button

public struct TactilePrimaryButtonStyle: ButtonStyle {
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(fullWidth: Bool = false, minWidth: CGFloat? = nil) {
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        TactilePrimaryButtonBody(
            configuration: configuration,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct TactilePrimaryButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed

        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .foregroundStyle(Color.white.opacity(isEnabled ? 1.0 : 0.72))
            .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: MacRayLayoutMetrics.buttonHeight,
                maxHeight: MacRayLayoutMetrics.buttonHeight,
                alignment: .center
            )
            .background {
                ZStack {
                    Capsule()
                        .fill(TactilePalette.primaryGradient(isPressed: pressed, isHovered: hovered, isEnabled: isEnabled))
                    if pressed {
                        Capsule()
                            .fill(TactilePalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    Capsule()
                        .strokeBorder(TactilePalette.primarySpecularBevel(isPressed: pressed), lineWidth: 1)
                }
            }
            .brightness(hovered ? 0.04 : 0.0)
            .shadow(
                color: isEnabled ? TactilePalette.primaryAmbientShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 1.5 : (hovered ? 9.5 : 8),
                x: 0,
                y: pressed ? 0.5 : (hovered ? 4.5 : 4)
            )
            .shadow(
                color: isEnabled ? TactilePalette.primaryContactShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 0.8 : 1.5,
                x: 0,
                y: pressed ? 0.5 : 1
            )
            .scaleEffect(pressed ? 0.97 : 1.0)
            .offset(y: pressed ? 1.5 : 0)
            .contentShape(Capsule())
            .animation(.spring(response: 0.20, dampingFraction: 0.65), value: pressed)
            .animation(.easeOut(duration: 0.14), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 2. Tactile Secondary Raised 3D Button

public struct TactileSecondaryButtonStyle: ButtonStyle {
    public var tintColor: Color?
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(tint: Color? = nil, fullWidth: Bool = false, minWidth: CGFloat? = nil) {
        self.tintColor = tint
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        TactileSecondaryButtonBody(
            configuration: configuration,
            tintColor: tintColor,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct TactileSecondaryButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let tintColor: Color?
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed

        configuration.label
            .font(.system(size: 13.5, weight: .medium))
            .lineLimit(1)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .foregroundStyle((tintColor ?? Color.primary).opacity(isEnabled ? 1.0 : 0.42))
            .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: MacRayLayoutMetrics.buttonHeight,
                maxHeight: MacRayLayoutMetrics.buttonHeight,
                alignment: .center
            )
            .background {
                ZStack {
                    Capsule()
                        .fill(
                            TactilePalette.secondarySurfaceGradient(
                                colorScheme: colorScheme,
                                tintColor: tintColor,
                                isPressed: pressed,
                                isHovered: hovered,
                                isEnabled: isEnabled
                            )
                        )
                    if let tintColor, isEnabled {
                        Capsule()
                            .fill(tintColor.opacity(colorScheme == .dark ? 0.12 : 0.08))
                    }
                    if pressed {
                        Capsule()
                            .fill(TactilePalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    Capsule()
                        .strokeBorder(
                            TactilePalette.secondarySpecularBevel(
                                colorScheme: colorScheme,
                                tintColor: isEnabled ? tintColor : nil,
                                isPressed: pressed,
                                isHovered: hovered
                            ),
                            lineWidth: 1
                        )
                }
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.045 : 0.025) : 0.0)
            .shadow(
                color: isEnabled ? TactilePalette.secondaryAmbientShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 1.5 : (hovered ? 7.5 : 6),
                x: 0,
                y: pressed ? 0.5 : (hovered ? 4.5 : (colorScheme == .dark ? 3.5 : 3))
            )
            .shadow(
                color: isEnabled ? TactilePalette.secondaryContactShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 0.8 : 1.5,
                x: 0,
                y: pressed ? 0.5 : 1
            )
            .scaleEffect(pressed ? 0.97 : 1.0)
            .offset(y: pressed ? 1.5 : 0)
            .contentShape(Capsule())
            .animation(.spring(response: 0.20, dampingFraction: 0.65), value: pressed)
            .animation(.easeOut(duration: 0.14), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 3. Tactile Raised 3D Icon Button (36x34 Toolbar & Settings Actions)

public struct TactileIconButtonStyle: ButtonStyle {
    public var tintColor: Color?

    public init(tint: Color? = nil) {
        self.tintColor = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        TactileIconButtonBody(configuration: configuration, tintColor: tintColor)
    }
}

private struct TactileIconButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let tintColor: Color?

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)

        configuration.label
            .font(.system(size: 14.5, weight: .medium))
            .foregroundStyle(
                (tintColor ?? (hovered ? Color.primary : Color.secondary))
                    .opacity(isEnabled ? 1.0 : 0.35)
            )
            .frame(
                width: MacRayLayoutMetrics.iconButtonWidth,
                height: MacRayLayoutMetrics.buttonHeight,
                alignment: .center
            )
            .background {
                ZStack {
                    shape
                        .fill(
                            TactilePalette.secondarySurfaceGradient(
                                colorScheme: colorScheme,
                                tintColor: tintColor,
                                isPressed: pressed,
                                isHovered: hovered,
                                isEnabled: isEnabled
                            )
                        )
                    if let tintColor, isEnabled {
                        shape
                            .fill(tintColor.opacity(colorScheme == .dark ? 0.14 : 0.09))
                    }
                    if pressed {
                        shape
                            .fill(TactilePalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    shape
                        .strokeBorder(
                            TactilePalette.secondarySpecularBevel(
                                colorScheme: colorScheme,
                                tintColor: isEnabled ? tintColor : nil,
                                isPressed: pressed,
                                isHovered: hovered
                            ),
                            lineWidth: 1
                        )
                }
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.045 : 0.025) : 0.0)
            .shadow(
                color: isEnabled ? TactilePalette.secondaryAmbientShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 1.5 : (hovered ? 7 : 5.5),
                x: 0,
                y: pressed ? 0.5 : (hovered ? 4.2 : (colorScheme == .dark ? 3.5 : 2.8))
            )
            .shadow(
                color: isEnabled ? TactilePalette.secondaryContactShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 0.8 : 1.5,
                x: 0,
                y: pressed ? 0.5 : 1
            )
            .scaleEffect(pressed ? 0.96 : 1.0)
            .offset(y: pressed ? 1.5 : 0)
            .contentShape(shape)
            .animation(.spring(response: 0.20, dampingFraction: 0.65), value: pressed)
            .animation(.easeOut(duration: 0.14), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 4. Tactile Top-Bar Icon Button (Settings Close `×`, Compact Controls)

public struct TactileTopBarIconButtonStyle: ButtonStyle {
    public var width: CGFloat
    public var isActive: Bool

    public init(width: CGFloat = 30, isActive: Bool = false) {
        self.width = width
        self.isActive = isActive
    }

    public func makeBody(configuration: Configuration) -> some View {
        TactileTopBarIconButtonBody(configuration: configuration, width: width, isActive: isActive)
    }
}

private struct TactileTopBarIconButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let width: CGFloat
    let isActive: Bool

    var body: some View {
        let pressed = configuration.isPressed
        let hovered = isHovered && !pressed

        configuration.label
            .foregroundStyle(isActive ? Color.white : (hovered ? Color.primary : Color.secondary))
            .frame(width: width, height: 30, alignment: .center)
            .background {
                ZStack {
                    if isActive {
                        Circle()
                            .fill(TactilePalette.primaryGradient(isPressed: pressed, isHovered: hovered, isEnabled: true))
                        if pressed {
                            Circle().fill(TactilePalette.pressedInnerTopShade(colorScheme: colorScheme))
                        }
                        Circle()
                            .strokeBorder(TactilePalette.primarySpecularBevel(isPressed: pressed), lineWidth: 1)
                    } else {
                        Circle()
                            .fill(
                                TactilePalette.secondarySurfaceGradient(
                                    colorScheme: colorScheme,
                                    tintColor: nil,
                                    isPressed: pressed,
                                    isHovered: hovered,
                                    isEnabled: true
                                )
                            )
                        if pressed {
                            Circle().fill(TactilePalette.pressedInnerTopShade(colorScheme: colorScheme))
                        }
                        Circle()
                            .strokeBorder(
                                TactilePalette.secondarySpecularBevel(
                                    colorScheme: colorScheme,
                                    tintColor: nil,
                                    isPressed: pressed,
                                    isHovered: hovered
                                ),
                                lineWidth: 1
                            )
                    }
                }
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.045 : 0.025) : 0.0)
            .shadow(
                color: isActive
                    ? TactilePalette.primaryAmbientShadowColor(colorScheme: colorScheme)
                    : TactilePalette.secondaryAmbientShadowColor(colorScheme: colorScheme),
                radius: pressed ? 1.5 : (hovered ? 6.5 : 5),
                x: 0,
                y: pressed ? 0.5 : (hovered ? 3.5 : 2.5)
            )
            .shadow(
                color: TactilePalette.secondaryContactShadowColor(colorScheme: colorScheme),
                radius: pressed ? 0.8 : 1.2,
                x: 0,
                y: pressed ? 0.5 : 1
            )
            .scaleEffect(pressed ? 0.95 : 1.0)
            .offset(y: pressed ? 1.5 : 0)
            .contentShape(Circle())
            .animation(.spring(response: 0.20, dampingFraction: 0.65), value: pressed)
            .animation(.easeOut(duration: 0.14), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 5. Tactile 3D Raised Circular Disc Button (Centered Swap `⇄` & Clear `×`)

public struct TactileCircularDiscButtonStyle: ButtonStyle {
    public var diameter: CGFloat

    public init(diameter: CGFloat = 34) {
        self.diameter = diameter
    }

    public func makeBody(configuration: Configuration) -> some View {
        TactileCircularDiscButtonBody(configuration: configuration, diameter: diameter)
    }
}

private struct TactileCircularDiscButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let diameter: CGFloat

    var body: some View {
        let pressed = configuration.isPressed
        let hovered = isHovered && !pressed

        configuration.label
            .foregroundStyle(hovered ? Color.accentColor : Color.primary.opacity(colorScheme == .dark ? 0.88 : 0.72))
            .frame(width: diameter, height: diameter, alignment: .center)
            .background {
                ZStack {
                    Circle()
                        .fill(
                            TactilePalette.secondarySurfaceGradient(
                                colorScheme: colorScheme,
                                tintColor: nil,
                                isPressed: pressed,
                                isHovered: hovered,
                                isEnabled: true
                            )
                        )
                    if pressed {
                        Circle()
                            .fill(TactilePalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    Circle()
                        .strokeBorder(
                            TactilePalette.secondarySpecularBevel(
                                colorScheme: colorScheme,
                                tintColor: hovered ? Color.accentColor : nil,
                                isPressed: pressed,
                                isHovered: hovered
                            ),
                            lineWidth: 1
                        )
                }
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.045 : 0.025) : 0.0)
            .shadow(
                color: TactilePalette.secondaryAmbientShadowColor(colorScheme: colorScheme),
                radius: pressed ? 1.5 : (hovered ? 8 : 6.5),
                x: 0,
                y: pressed ? 0.5 : (hovered ? 4.5 : (colorScheme == .dark ? 3.5 : 3))
            )
            .shadow(
                color: TactilePalette.secondaryContactShadowColor(colorScheme: colorScheme),
                radius: pressed ? 0.8 : 1.5,
                x: 0,
                y: pressed ? 0.5 : 1
            )
            .scaleEffect(pressed ? 0.94 : (hovered ? 1.04 : 1.0))
            .offset(y: pressed ? 1.5 : 0)
            .contentShape(Circle())
            .animation(.spring(response: 0.20, dampingFraction: 0.65), value: pressed)
            .animation(.easeOut(duration: 0.14), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 6. Raised 3D Active Blue Capsule & Hover Pill Surfaces (Language & Settings Tabs)

/// Raised 3D blue capsule background for selected Language tabs and Settings category tabs.
public struct TactileActivePillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ZStack {
            Capsule()
                .fill(TactilePalette.primaryGradient(isPressed: false, isHovered: false, isEnabled: true))
            Capsule()
                .strokeBorder(TactilePalette.primarySpecularBevel(isPressed: false), lineWidth: 1)
        }
        .shadow(
            color: TactilePalette.primaryAmbientShadowColor(colorScheme: colorScheme).opacity(0.85),
            radius: 5.5,
            x: 0,
            y: 2.5
        )
        .shadow(
            color: TactilePalette.primaryContactShadowColor(colorScheme: colorScheme),
            radius: 1.2,
            x: 0,
            y: 1
        )
    }
}

/// Subtle tactile pill background shown when hovering an inactive tab pill.
public struct TactileHoverPillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        Capsule()
            .fill(
                colorScheme == .dark
                    ? Color.white.opacity(0.08)
                    : Color.black.opacity(0.055)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(0.12)
                            : Color.black.opacity(0.06),
                        lineWidth: 1
                    )
            )
    }
}

/// Clean, subtly recessed/beveled pill for the translation source engine badge (`✦ Groq`, `Apple Offline`)
/// so it harmonizes with raised 3D buttons without competing visually.
public struct TactileEngineBadgeBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    let accentColor: Color?

    public init(accentColor: Color?) {
        self.accentColor = accentColor
    }

    public var body: some View {
        ZStack {
            Capsule()
                .fill(
                    accentColor.map { $0.opacity(colorScheme == .dark ? 0.15 : 0.10) }
                        ?? (colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.045))
                )
            // Subtle recessed top edge shadow + soft bottom highlight hairline
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            accentColor?.opacity(colorScheme == .dark ? 0.36 : 0.28)
                                ?? Color.black.opacity(colorScheme == .dark ? 0.45 : 0.12),
                            accentColor?.opacity(colorScheme == .dark ? 0.16 : 0.14)
                                ?? Color.white.opacity(colorScheme == .dark ? 0.12 : 0.70),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        }
    }
}
