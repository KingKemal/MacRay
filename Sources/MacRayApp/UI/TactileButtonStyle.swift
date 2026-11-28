import SwiftUI

// MARK: - Liquid Glass + Floating 3D Surface Helpers (macOS 26/27.3 + Light/Dark Mode)

/// Applies native macOS 26/27.3 Liquid Glass `.glassEffect` when available, gracefully preserving
/// translucent refractive depth on older SDK paths with zero Swift 6 warnings.
private struct LiquidGlassBaseModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                content.glassEffect(.regular.tint(tint), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content.background(shape.fill(.regularMaterial))
        }
    }
}

enum LiquidGlassPalette {
    static func primaryGradient(isPressed: Bool, isEnabled: Bool) -> LinearGradient {
        let top = isPressed
            ? Color(red: 0.085, green: 0.475, blue: 0.945)
            : Color(red: 0.215, green: 0.640, blue: 1.000) // Luminous sapphire top
        let bottom = isPressed
            ? Color(red: 0.000, green: 0.325, blue: 0.810)
            : Color(red: 0.000, green: 0.380, blue: 0.910) // Deep vivid royal blue
        let alpha: Double = isEnabled ? 0.94 : 0.42
        return LinearGradient(
            colors: [top.opacity(alpha), bottom.opacity(alpha)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func primaryCurvedGlassSheen(isPressed: Bool) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isPressed ? 0.06 : 0.30),
                Color.white.opacity(isPressed ? 0.01 : 0.06),
                Color.clear,
            ],
            startPoint: .top,
            endPoint: .center
        )
    }

    static func primaryRefractiveRim(isPressed: Bool, isHovered: Bool) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isPressed ? 0.16 : (isHovered ? 0.62 : 0.50)),
                Color.white.opacity(isPressed ? 0.05 : 0.18),
                Color.white.opacity(0.06),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func secondaryGlassFill(
        colorScheme: ColorScheme,
        isPressed: Bool,
        isHovered: Bool,
        isEnabled: Bool
    ) -> LinearGradient {
        if colorScheme == .dark {
            let top = isPressed
                ? Color(red: 0.175, green: 0.188, blue: 0.216)
                : (isHovered
                    ? Color(red: 0.245, green: 0.258, blue: 0.290)
                    : Color(red: 0.220, green: 0.232, blue: 0.262))
            let bottom = isPressed
                ? Color(red: 0.132, green: 0.142, blue: 0.165)
                : Color(red: 0.150, green: 0.160, blue: 0.185)
            return LinearGradient(
                colors: [top.opacity(isEnabled ? 0.92 : 0.56), bottom.opacity(isEnabled ? 0.92 : 0.56)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            let top = isPressed
                ? Color(red: 0.925, green: 0.942, blue: 0.968)
                : Color.white
            let bottom = isPressed
                ? Color(red: 0.878, green: 0.900, blue: 0.938)
                : Color(red: 0.935, green: 0.950, blue: 0.975)
            return LinearGradient(
                colors: [top.opacity(isEnabled ? 0.95 : 0.68), bottom.opacity(isEnabled ? 0.95 : 0.68)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func secondaryCurvedSheen(colorScheme: ColorScheme, isPressed: Bool) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isPressed ? 0.02 : (colorScheme == .dark ? 0.14 : 0.72)),
                Color.clear,
            ],
            startPoint: .top,
            endPoint: .center
        )
    }

    static func secondaryRefractiveRim(
        colorScheme: ColorScheme,
        tintColor: Color?,
        isPressed: Bool,
        isHovered: Bool
    ) -> LinearGradient {
        if let tintColor {
            return LinearGradient(
                colors: [
                    tintColor.opacity(isPressed ? 0.34 : (isHovered ? 0.72 : 0.54)),
                    tintColor.opacity(colorScheme == .dark ? 0.22 : 0.26),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if colorScheme == .dark {
            return LinearGradient(
                colors: [
                    Color.white.opacity(isPressed ? 0.12 : (isHovered ? 0.44 : 0.34)),
                    Color.white.opacity(isHovered ? 0.14 : 0.08),
                    Color.white.opacity(0.04),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [
                    Color.white.opacity(isPressed ? 0.45 : 0.96),
                    Color.black.opacity(isHovered ? 0.15 : 0.10),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func pressedInnerTopShade(colorScheme: ColorScheme) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.black.opacity(colorScheme == .dark ? 0.34 : 0.15),
                Color.clear,
            ],
            startPoint: .top,
            endPoint: .center
        )
    }

    static func primaryGlowColor(colorScheme: ColorScheme) -> Color {
        Color(red: 0.04, green: 0.46, blue: 1.0).opacity(colorScheme == .dark ? 0.46 : 0.34)
    }

    static func contactShadowColor(colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.62 : 0.14)
    }

    static func floatingAmbientShadowColor(colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.56 : 0.13)
    }
}

// MARK: - 1. Primary Blue Liquid Glass Floating 3D Capsule Button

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
            .foregroundStyle(Color.white.opacity(isEnabled ? 1.0 : 0.70))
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
                        .fill(LiquidGlassPalette.primaryGradient(isPressed: pressed, isEnabled: isEnabled))
                    Capsule()
                        .fill(LiquidGlassPalette.primaryCurvedGlassSheen(isPressed: pressed))
                    if pressed {
                        Capsule()
                            .fill(LiquidGlassPalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    Capsule()
                        .strokeBorder(
                            LiquidGlassPalette.primaryRefractiveRim(isPressed: pressed, isHovered: hovered),
                            lineWidth: 1
                        )
                }
                .modifier(LiquidGlassBaseModifier(shape: Capsule(), tint: isEnabled ? Color.accentColor.opacity(0.28) : nil))
            }
            .brightness(hovered ? 0.04 : 0.0)
            .shadow(
                color: isEnabled ? LiquidGlassPalette.primaryGlowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 2 : (hovered ? 14 : 11),
                x: 0,
                y: pressed ? 1 : (hovered ? 8 : 6)
            )
            .shadow(
                color: isEnabled ? LiquidGlassPalette.contactShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 1 : 2,
                x: 0,
                y: pressed ? 0.5 : 1.5
            )
            .scaleEffect(pressed ? 0.965 : 1.0)
            .offset(y: pressed ? 1.5 : (hovered ? -1.5 : 0))
            .contentShape(Capsule())
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: pressed)
            .animation(.easeOut(duration: 0.16), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 2. Secondary Frosted Liquid Glass Floating 3D Button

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
                            LiquidGlassPalette.secondaryGlassFill(
                                colorScheme: colorScheme,
                                isPressed: pressed,
                                isHovered: hovered,
                                isEnabled: isEnabled
                            )
                        )
                    Capsule()
                        .fill(LiquidGlassPalette.secondaryCurvedSheen(colorScheme: colorScheme, isPressed: pressed))
                    if let tintColor, isEnabled {
                        Capsule()
                            .fill(tintColor.opacity(colorScheme == .dark ? 0.13 : 0.08))
                    }
                    if pressed {
                        Capsule()
                            .fill(LiquidGlassPalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    Capsule()
                        .strokeBorder(
                            LiquidGlassPalette.secondaryRefractiveRim(
                                colorScheme: colorScheme,
                                tintColor: isEnabled ? tintColor : nil,
                                isPressed: pressed,
                                isHovered: hovered
                            ),
                            lineWidth: 1
                        )
                }
                .modifier(LiquidGlassBaseModifier(shape: Capsule(), tint: nil))
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.04 : 0.02) : 0.0)
            .shadow(
                color: isEnabled ? LiquidGlassPalette.floatingAmbientShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 2 : (hovered ? 13 : 10),
                x: 0,
                y: pressed ? 1 : (hovered ? 7.5 : 5.5)
            )
            .shadow(
                color: isEnabled ? LiquidGlassPalette.contactShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 1 : 2,
                x: 0,
                y: pressed ? 0.5 : 1.5
            )
            .scaleEffect(pressed ? 0.965 : 1.0)
            .offset(y: pressed ? 1.5 : (hovered ? -1.5 : 0))
            .contentShape(Capsule())
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: pressed)
            .animation(.easeOut(duration: 0.16), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 3. Frosted Liquid Glass Floating Icon Button (36x34)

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
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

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
                            LiquidGlassPalette.secondaryGlassFill(
                                colorScheme: colorScheme,
                                isPressed: pressed,
                                isHovered: hovered,
                                isEnabled: isEnabled
                            )
                        )
                    shape
                        .fill(LiquidGlassPalette.secondaryCurvedSheen(colorScheme: colorScheme, isPressed: pressed))
                    if let tintColor, isEnabled {
                        shape
                            .fill(tintColor.opacity(colorScheme == .dark ? 0.15 : 0.10))
                    }
                    if pressed {
                        shape
                            .fill(LiquidGlassPalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    shape
                        .strokeBorder(
                            LiquidGlassPalette.secondaryRefractiveRim(
                                colorScheme: colorScheme,
                                tintColor: isEnabled ? tintColor : nil,
                                isPressed: pressed,
                                isHovered: hovered
                            ),
                            lineWidth: 1
                        )
                }
                .modifier(LiquidGlassBaseModifier(shape: shape, tint: nil))
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.04 : 0.02) : 0.0)
            .shadow(
                color: isEnabled ? LiquidGlassPalette.floatingAmbientShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 2 : (hovered ? 12 : 9),
                x: 0,
                y: pressed ? 1 : (hovered ? 7 : 5)
            )
            .shadow(
                color: isEnabled ? LiquidGlassPalette.contactShadowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 1 : 2,
                x: 0,
                y: pressed ? 0.5 : 1.5
            )
            .scaleEffect(pressed ? 0.96 : 1.0)
            .offset(y: pressed ? 1.5 : (hovered ? -1.5 : 0))
            .contentShape(shape)
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: pressed)
            .animation(.easeOut(duration: 0.16), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 4. Compact Liquid Glass Top-Bar Utility Icon Button (History, Pin, Settings, Back/Close)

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
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isActive ? Color.white : (hovered ? Color.primary : Color.secondary))
            .frame(width: width, height: 30, alignment: .center)
            .background {
                ZStack {
                    if isActive {
                        Circle()
                            .fill(LiquidGlassPalette.primaryGradient(isPressed: pressed, isEnabled: true))
                        Circle()
                            .fill(LiquidGlassPalette.primaryCurvedGlassSheen(isPressed: pressed))
                        if pressed {
                            Circle().fill(LiquidGlassPalette.pressedInnerTopShade(colorScheme: colorScheme))
                        }
                        Circle()
                            .strokeBorder(
                                LiquidGlassPalette.primaryRefractiveRim(isPressed: pressed, isHovered: hovered),
                                lineWidth: 1
                            )
                    } else {
                        Circle()
                            .fill(
                                LiquidGlassPalette.secondaryGlassFill(
                                    colorScheme: colorScheme,
                                    isPressed: pressed,
                                    isHovered: hovered,
                                    isEnabled: true
                                )
                            )
                        Circle()
                            .fill(LiquidGlassPalette.secondaryCurvedSheen(colorScheme: colorScheme, isPressed: pressed))
                        if pressed {
                            Circle().fill(LiquidGlassPalette.pressedInnerTopShade(colorScheme: colorScheme))
                        }
                        Circle()
                            .strokeBorder(
                                LiquidGlassPalette.secondaryRefractiveRim(
                                    colorScheme: colorScheme,
                                    tintColor: nil,
                                    isPressed: pressed,
                                    isHovered: hovered
                                ),
                                lineWidth: 1
                            )
                    }
                }
                .modifier(LiquidGlassBaseModifier(shape: Circle(), tint: isActive ? Color.accentColor.opacity(0.25) : nil))
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.04 : 0.02) : 0.0)
            .shadow(
                color: isActive
                    ? LiquidGlassPalette.primaryGlowColor(colorScheme: colorScheme)
                    : LiquidGlassPalette.floatingAmbientShadowColor(colorScheme: colorScheme),
                radius: pressed ? 1.5 : (hovered ? 10 : 7),
                x: 0,
                y: pressed ? 1 : (hovered ? 5.5 : 4)
            )
            .shadow(
                color: LiquidGlassPalette.contactShadowColor(colorScheme: colorScheme),
                radius: pressed ? 0.8 : 1.5,
                x: 0,
                y: pressed ? 0.5 : 1
            )
            .scaleEffect(pressed ? 0.95 : 1.0)
            .offset(y: pressed ? 1.5 : (hovered ? -1.2 : 0))
            .contentShape(Circle())
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: pressed)
            .animation(.easeOut(duration: 0.16), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 5. Floating Liquid Glass Circular Disc Button (Centered Swap `⇄` & Clear `×`)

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
            .foregroundStyle(hovered ? Color.accentColor : Color.primary.opacity(colorScheme == .dark ? 0.90 : 0.74))
            .frame(width: diameter, height: diameter, alignment: .center)
            .background {
                ZStack {
                    Circle()
                        .fill(
                            LiquidGlassPalette.secondaryGlassFill(
                                colorScheme: colorScheme,
                                isPressed: pressed,
                                isHovered: hovered,
                                isEnabled: true
                            )
                        )
                    Circle()
                        .fill(LiquidGlassPalette.secondaryCurvedSheen(colorScheme: colorScheme, isPressed: pressed))
                    if pressed {
                        Circle()
                            .fill(LiquidGlassPalette.pressedInnerTopShade(colorScheme: colorScheme))
                    }
                    Circle()
                        .strokeBorder(
                            LiquidGlassPalette.secondaryRefractiveRim(
                                colorScheme: colorScheme,
                                tintColor: hovered ? Color.accentColor : nil,
                                isPressed: pressed,
                                isHovered: hovered
                            ),
                            lineWidth: 1
                        )
                }
                .modifier(LiquidGlassBaseModifier(shape: Circle(), tint: nil))
            }
            .brightness(hovered ? (colorScheme == .dark ? 0.04 : 0.02) : 0.0)
            .shadow(
                color: LiquidGlassPalette.floatingAmbientShadowColor(colorScheme: colorScheme),
                radius: pressed ? 2 : (hovered ? 13 : 10),
                x: 0,
                y: pressed ? 1 : (hovered ? 7.5 : 5.5)
            )
            .shadow(
                color: LiquidGlassPalette.contactShadowColor(colorScheme: colorScheme),
                radius: pressed ? 1 : 2,
                x: 0,
                y: pressed ? 0.5 : 1.5
            )
            .scaleEffect(pressed ? 0.94 : (hovered ? 1.04 : 1.0))
            .offset(y: pressed ? 1.5 : (hovered ? -1.5 : 0))
            .contentShape(Circle())
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: pressed)
            .animation(.easeOut(duration: 0.16), value: hovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 6. Raised Liquid Glass Active Blue Pill, Hover Pill & Recessed Engine Badge

public struct TactileActivePillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ZStack {
            Capsule()
                .fill(LiquidGlassPalette.primaryGradient(isPressed: false, isEnabled: true))
            Capsule()
                .fill(LiquidGlassPalette.primaryCurvedGlassSheen(isPressed: false))
            Capsule()
                .strokeBorder(LiquidGlassPalette.primaryRefractiveRim(isPressed: false, isHovered: false), lineWidth: 1)
        }
        .modifier(LiquidGlassBaseModifier(shape: Capsule(), tint: Color.accentColor.opacity(0.25)))
        .shadow(
            color: LiquidGlassPalette.primaryGlowColor(colorScheme: colorScheme).opacity(0.90),
            radius: 8,
            x: 0,
            y: 4
        )
        .shadow(
            color: LiquidGlassPalette.contactShadowColor(colorScheme: colorScheme),
            radius: 1.5,
            x: 0,
            y: 1
        )
    }
}

public struct TactileHoverPillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        Capsule()
            .fill(
                colorScheme == .dark
                    ? Color.white.opacity(0.09)
                    : Color.black.opacity(0.055)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(0.16)
                            : Color.black.opacity(0.08),
                        lineWidth: 1
                    )
            )
    }
}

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
                    accentColor.map { $0.opacity(colorScheme == .dark ? 0.16 : 0.10) }
                        ?? (colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.045))
                )
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            accentColor?.opacity(colorScheme == .dark ? 0.40 : 0.30)
                                ?? Color.black.opacity(colorScheme == .dark ? 0.45 : 0.12),
                            accentColor?.opacity(colorScheme == .dark ? 0.18 : 0.14)
                                ?? Color.white.opacity(colorScheme == .dark ? 0.14 : 0.72),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        }
    }
}
