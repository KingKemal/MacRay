import AppKit
import SwiftUI

// MARK: - 0. Unified 120Hz ProMotion Spring Motion System (Aligned with MacRay Mobile & Reduce Motion)

public enum MacRayMotion {
    private static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    public static var tapSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.08) : .spring(response: 0.22, dampingFraction: 0.72)
    }
    public static var pressSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.06) : .spring(response: 0.18, dampingFraction: 0.78)
    }
    public static var selectionSpring: Animation {
        reduceMotion ? .easeInOut(duration: 0.10) : .spring(response: 0.24, dampingFraction: 0.80)
    }
    public static var layoutSpring: Animation {
        reduceMotion ? .easeInOut(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.84)
    }
    public static var panelSpring: Animation {
        reduceMotion ? .easeInOut(duration: 0.12) : .spring(response: 0.25, dampingFraction: 0.84)
    }
    public static var swapSpring: Animation {
        reduceMotion ? .easeInOut(duration: 0.12) : .spring(response: 0.30, dampingFraction: 0.74)
    }
    public static var hoverEase: Animation {
        reduceMotion ? .linear(duration: 0.01) : .easeOut(duration: 0.13)
    }
    public static var textFade: Animation {
        reduceMotion ? .linear(duration: 0.01) : .easeInOut(duration: 0.16)
    }
    /// Smooth 120Hz crossfade for Light / Dark / Auto appearance transitions without bounce or geometry relayout.
    public static var themeFade: Animation {
        reduceMotion ? .linear(duration: 0.05) : .easeInOut(duration: 0.20)
    }
}

// MARK: - 1. True Translucent macOS Liquid Glass Window Backing (NSVisualEffectView)

/// Custom `NSVisualEffectView` subclass that refreshes vibrancy cleanly on appearance changes
/// without triggering unnecessary geometry relayouts.
final class DynamicLiquidGlassEffectView: NSVisualEffectView {
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Genuine AppKit translucent vibrancy backing (`NSVisualEffectView`) so wallpaper and windows
/// beneath MacRay subtly refract through the popover in both Light and Dark modes.
public struct LiquidGlassVisualEffectBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public var blendingMode: NSVisualEffectView.BlendingMode
    public var colorScheme: ColorScheme

    public init(
        material: NSVisualEffectView.Material = .popover,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        colorScheme: ColorScheme = .dark
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.colorScheme = colorScheme
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = DynamicLiquidGlassEffectView()
        view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        let desired = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        var changed = false
        if nsView.appearance?.name != desired?.name {
            nsView.appearance = desired
            changed = true
        }
        if nsView.material != material {
            nsView.material = material
            changed = true
        }
        if nsView.blendingMode != blendingMode {
            nsView.blendingMode = blendingMode
            changed = true
        }
        if nsView.state != .active {
            nsView.state = .active
            changed = true
        }
        if changed {
            nsView.needsDisplay = true
        }
    }
}

/// Adaptive popover canvas combining native `NSVisualEffectView` translucency with two unmistakably distinct
/// Liquid Glass themes aligned with MacRay Mobile:
/// - **Dark Mode**: Deep midnight-navy translucent glass with soft cyan/blue atmospheric glow & refractive edge.
/// - **Light Mode**: Luminous icy-frosted white glass with crisp outer hairline & bright specular top sheen.
/// Both layers remain permanently mounted and crossfade smoothly at 120Hz without view teardown or geometry relayout.
public struct LiquidGlassPopoverCanvas: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        let isDark = colorScheme == .dark
        ZStack {
            // Keep a single stable `.popover` vibrancy material across themes so WindowServer
            // never tears down and rebuilds the backdrop shader during a Light <-> Dark switch.
            LiquidGlassVisualEffectBackground(
                material: .popover,
                blendingMode: .behindWindow,
                colorScheme: colorScheme
            )

            // Dark Liquid Glass atmosphere layer (#161822 -> #1E1C26)
            ZStack {
                LinearGradient(
                    colors: [
                        AppleLiquidGlassTokens.darkCanvasBase.opacity(0.86),
                        AppleLiquidGlassTokens.darkCardSurface.opacity(0.80),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [
                        Color(red: 116 / 255, green: 143 / 255, blue: 252 / 255).opacity(0.10),
                        Color.clear,
                    ],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(red: 177 / 255, green: 151 / 255, blue: 252 / 255).opacity(0.08),
                        Color.clear,
                    ],
                    center: .bottomTrailing,
                    startRadius: 10,
                    endRadius: 320
                )
            }
            .opacity(isDark ? 1.0 : 0.0)
            .allowsHitTesting(false)

            // Soft Light Liquid Glass frosted veil layer (#FBFAFE -> #F2F4F9, zero pure white flashes)
            ZStack {
                LinearGradient(
                    colors: [
                        AppleLiquidGlassTokens.softLightCardSurface.opacity(0.94),
                        AppleLiquidGlassTokens.softLightCanvasBase.opacity(0.92),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [
                        Color(red: 59 / 255, green: 91 / 255, blue: 219 / 255).opacity(0.045),
                        Color.clear,
                    ],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 320
                )
            }
            .opacity(isDark ? 0.0 : 1.0)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(isDark ? Color.white.opacity(0.14) : AppleLiquidGlassTokens.softLightCardSurface.opacity(0.82))
                .frame(height: 1.0)
        }
        .animation(MacRayMotion.themeFade, value: isDark)
        .ignoresSafeArea()
    }
}

/// Outer window hairline + inner specular highlight overlay for both Light and Dark Liquid Glass surfaces.
public struct LiquidGlassPopoverBorderOverlay: View {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 12) {
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        let isDark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            Group {
                shape
                    .strokeBorder(Color.black.opacity(0.11), lineWidth: 0.75)
                shape
                    .inset(by: 0.75)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: AppleLiquidGlassTokens.softLightCardSurface.opacity(0.86), location: 0.0),
                                .init(color: AppleLiquidGlassTokens.softLightCardSurface.opacity(0.32), location: 0.35),
                                .init(color: Color.clear, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )
            }
            .opacity(isDark ? 0.0 : 1.0)

            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.24), location: 0.0),
                            .init(color: Color.white.opacity(0.08), location: 0.48),
                            .init(color: Color.cyan.opacity(0.16), location: 1.0),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
                .opacity(isDark ? 1.0 : 0.0)
        }
        .animation(MacRayMotion.themeFade, value: isDark)
        .allowsHitTesting(false)
    }
}

// MARK: - 2. Apple Liquid Glass Optical Primitives (macOS 26/27.3 HIG)

/// Applies native SwiftUI `.glassEffect(...)` on macOS 26/27+ with a clean optical fallback.
private struct AppleGlassEffectModifier<S: InsettableShape>: ViewModifier {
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
            content.background(shape.fill(.ultraThinMaterial))
        }
    }
}

enum AppleLiquidGlassTokens {
    /// Unified Soft Light palette (#F2F4F9 canvas / #FBFAFE elevated card — zero harsh pure white)
    static let softLightCanvasBase = Color(red: 242 / 255, green: 244 / 255, blue: 249 / 255)   // #F2F4F9
    static let softLightCardSurface = Color(red: 251 / 255, green: 250 / 255, blue: 254 / 255)  // #FBFAFE

    /// Unified Dark palette (#161822 canvas / #1E1C26 elevated card)
    static let darkCanvasBase = Color(red: 22 / 255, green: 24 / 255, blue: 34 / 255)           // #161822
    static let darkCardSurface = Color(red: 30 / 255, green: 28 / 255, blue: 38 / 255)          // #1E1C26

    /// Pure vibrant Apple System Blue (`#007AFF` Light / `#0A84FF` Dark).
    static func systemBlue(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.039, green: 0.518, blue: 1.000) // #0A84FF
            : Color(red: 0.000, green: 0.478, blue: 1.000) // #007AFF
    }

    /// Vibrant Apple Blue vertical gradient (`#007AFF` -> `#0062E6` in Light Mode; untouched pure `#0A84FF` in Dark Mode).
    static func systemBlueFill(colorScheme: ColorScheme, opacity: Double = 1.0) -> LinearGradient {
        if colorScheme == .dark {
            let darkBlue = systemBlue(colorScheme: .dark).opacity(opacity)
            return LinearGradient(colors: [darkBlue, darkBlue], startPoint: .top, endPoint: .bottom)
        }
        return LinearGradient(
            colors: [
                Color(red: 0.000, green: 0.478, blue: 1.000).opacity(opacity), // #007AFF
                Color(red: 0.000, green: 0.384, blue: 0.902).opacity(opacity), // #0062E6
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Crisp high-contrast primary ink in Light Mode (`#171A21`), untouched system `.primary` in Dark Mode.
    static func primaryText(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.primary
            : Color(red: 0.09, green: 0.10, blue: 0.13)
    }

    /// Legible cool slate secondary text in Light Mode (`#474F5E`), untouched system `.secondary` in Dark Mode.
    static func secondaryText(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.secondary
            : Color(red: 0.28, green: 0.31, blue: 0.37)
    }

    /// Readable placeholder ink in Light Mode vs subtle `.tertiary` look in Dark Mode.
    static func placeholderText(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.secondary.opacity(0.62)
            : Color(red: 0.42, green: 0.46, blue: 0.53)
    }

    /// Clean separator hairline (`black 0.10` Light / `white 0.10` Dark).
    static func hairlineSeparator(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.10)
    }

    static func frostedGlassFill(colorScheme: ColorScheme, isHovered: Bool, isPressed: Bool) -> Color {
        if colorScheme == .dark {
            if isPressed { return Color.white.opacity(0.13) }
            if isHovered { return Color.white.opacity(0.12) }
            return Color.white.opacity(0.08)
        } else {
            if isPressed { return softLightCanvasBase.opacity(0.84) }
            if isHovered { return softLightCardSurface.opacity(0.95) }
            return softLightCardSurface.opacity(0.88)
        }
    }

    /// Signature Apple `0.75pt` diagonal refractive glass rim (Dark Mode untouched; Light Mode gets crisp specular top).
    static func refractiveRim(
        colorScheme: ColorScheme,
        tint: Color? = nil,
        isHovered: Bool = false,
        isPressed: Bool = false
    ) -> LinearGradient {
        if let tint {
            return LinearGradient(
                stops: [
                    .init(color: tint.opacity(isHovered ? 0.62 : 0.44), location: 0.0),
                    .init(color: tint.opacity(0.12), location: 0.5),
                    .init(color: tint.opacity(0.28), location: 1.0),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if colorScheme == .dark {
            let boost: Double = isHovered ? 0.12 : (isPressed ? -0.06 : 0.0)
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.34 + boost), location: 0.0),
                    .init(color: Color.white.opacity(0.06), location: 0.5),
                    .init(color: Color.white.opacity(0.16 + boost * 0.5), location: 1.0),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            // Crisp top white specular edge transitioning to defined bottom/side hairline
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(isPressed ? 0.80 : 1.0), location: 0.0),
                    .init(color: Color.black.opacity(isHovered ? 0.08 : 0.06), location: 0.48),
                    .init(color: Color.black.opacity(isPressed ? 0.14 : 0.11), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    static func primaryTopSpecularSheen(isPressed: Bool) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isPressed ? 0.12 : 0.35),
                Color.white.opacity(0.04),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Clean elevation shadow (`black 0.07` Light Mode — zero muddy gray halos; untouched `0.28` in Dark Mode).
    static func featherShadowColor(colorScheme: ColorScheme) -> Color {
        Color.black.opacity(colorScheme == .dark ? 0.28 : 0.07)
    }

    static func featherShadowRadius(colorScheme: ColorScheme, isHovered: Bool = false, isPressed: Bool = false) -> CGFloat {
        if isPressed { return 2 }
        if colorScheme == .dark {
            return isHovered ? 9 : 8
        }
        return isHovered ? 6 : 5
    }

    static func featherShadowY(colorScheme: ColorScheme, isHovered: Bool = false, isPressed: Bool = false) -> CGFloat {
        if isPressed { return 1 }
        if colorScheme == .dark {
            return isHovered ? 3.5 : 3
        }
        return isHovered ? 2.5 : 2
    }

    static func blueGlowColor(colorScheme: ColorScheme) -> Color {
        systemBlue(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.36 : 0.24)
    }
}

/// Reusable frosted Apple Liquid Glass surface for capsules, circles, and cards.
public struct AppleFrostedGlassSurface<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S
    var tint: Color?
    var isHovered: Bool
    var isPressed: Bool
    var rimWidth: CGFloat

    public init(
        shape: S,
        tint: Color? = nil,
        isHovered: Bool = false,
        isPressed: Bool = false,
        rimWidth: CGFloat = 0.75
    ) {
        self.shape = shape
        self.tint = tint
        self.isHovered = isHovered
        self.isPressed = isPressed
        self.rimWidth = rimWidth
    }

    public var body: some View {
        ZStack {
            shape
                .fill(AppleLiquidGlassTokens.frostedGlassFill(colorScheme: colorScheme, isHovered: isHovered, isPressed: isPressed))
            if let tint {
                shape.fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.11))
            }
            if colorScheme == .light {
                // Crisp bottom/side hairline + pure white top specular highlight
                shape
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(0.06), location: 0.0),
                                .init(color: Color.black.opacity(0.11), location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: rimWidth
                    )
                shape
                    .inset(by: rimWidth)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(isPressed ? 0.72 : 0.98), location: 0.0),
                                .init(color: Color.white.opacity(0.22), location: 0.45),
                                .init(color: Color.clear, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                if let tint {
                    shape.strokeBorder(tint.opacity(isHovered ? 0.55 : 0.38), lineWidth: rimWidth)
                }
            } else {
                shape
                    .strokeBorder(
                        AppleLiquidGlassTokens.refractiveRim(
                            colorScheme: colorScheme,
                            tint: tint,
                            isHovered: isHovered,
                            isPressed: isPressed
                        ),
                        lineWidth: rimWidth
                    )
            }
        }
        .modifier(AppleGlassEffectModifier(shape: shape, tint: nil))
    }
}

// MARK: - 3. Unified Floating Glass Pill Track (Apple HIG Segmented Glass Bar)

/// Continuous frosted glass capsule container used for Language selectors, Top-Right Utility cluster,
/// and the centered 4-tab Settings glass bar (matching Apple's `Today | Games | Apps | Arcade` pattern).
public struct LiquidGlassPillTrack<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat
    let content: Content

    public init(
        horizontalPadding: CGFloat = 4,
        verticalPadding: CGFloat = 3,
        @ViewBuilder content: () -> Content
    ) {
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background {
                AppleFrostedGlassSurface(shape: Capsule(), rimWidth: 0.75)
            }
            .shadow(
                color: AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme),
                radius: AppleLiquidGlassTokens.featherShadowRadius(colorScheme: colorScheme),
                x: 0,
                y: AppleLiquidGlassTokens.featherShadowY(colorScheme: colorScheme)
            )
    }
}

/// Gliding active blue Liquid Glass capsule lens inside `LiquidGlassPillTrack` (`matchedGeometryEffect`).
public struct TactileActivePillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        let blue = AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
        ZStack {
            Capsule().fill(AppleLiquidGlassTokens.systemBlueFill(colorScheme: colorScheme))
            Capsule().fill(AppleLiquidGlassTokens.primaryTopSpecularSheen(isPressed: false))
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.45), location: 0.0),
                            .init(color: Color.white.opacity(0.08), location: 0.5),
                            .init(color: Color.white.opacity(0.20), location: 1.0),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
        }
        .modifier(AppleGlassEffectModifier(shape: Capsule(), tint: blue.opacity(0.22)))
        .shadow(
            color: AppleLiquidGlassTokens.blueGlowColor(colorScheme: colorScheme),
            radius: 6,
            x: 0,
            y: 2
        )
    }
}

public struct TactileHoverPillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        Capsule()
            .fill(colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.065))
    }
}

// MARK: - 4. Apple Liquid Glass Action Button Styles (Primary Blue, Frosted Secondary, Icon, Cluster, Swap Disc)

public struct TactilePrimaryButtonStyle: ButtonStyle {
    public var fullWidth: Bool
    public var minWidth: CGFloat?
    public var height: CGFloat

    public init(fullWidth: Bool = false, minWidth: CGFloat? = nil, height: CGFloat = MacRayLayoutMetrics.buttonHeight) {
        self.fullWidth = fullWidth
        self.minWidth = minWidth
        self.height = height
    }

    public func makeBody(configuration: Configuration) -> some View {
        ApplePrimaryGlassButtonBody(
            configuration: configuration,
            fullWidth: fullWidth,
            minWidth: minWidth,
            height: height
        )
    }
}

private struct ApplePrimaryGlassButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let fullWidth: Bool
    let minWidth: CGFloat?
    let height: CGFloat

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed
        let blue = AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)

        configuration.label
            .font(.system(size: height <= 30 ? 13 : 13.5, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(fullWidth ? 0.84 : 1.0)
            .allowsTightening(true)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .foregroundStyle(Color.white.opacity(isEnabled ? 1.0 : 0.76))
            .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: height,
                maxHeight: height,
                alignment: .center
            )
            .background {
                ZStack {
                    Capsule().fill(AppleLiquidGlassTokens.systemBlueFill(colorScheme: colorScheme, opacity: isEnabled ? 1.0 : 0.48))
                    Capsule().fill(AppleLiquidGlassTokens.primaryTopSpecularSheen(isPressed: pressed))
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(hovered ? 0.56 : 0.42), location: 0.0),
                                    .init(color: Color.white.opacity(0.06), location: 0.5),
                                    .init(color: Color.white.opacity(0.18), location: 1.0),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                }
                .modifier(AppleGlassEffectModifier(shape: Capsule(), tint: isEnabled ? blue.opacity(0.22) : nil))
            }
            .brightness(hovered ? 0.04 : (pressed ? -0.04 : 0.0))
            .shadow(
                color: isEnabled ? AppleLiquidGlassTokens.blueGlowColor(colorScheme: colorScheme) : .clear,
                radius: pressed ? 2 : (hovered ? 10 : 8),
                x: 0,
                y: pressed ? 1 : (hovered ? 4 : 3)
            )
            .scaleEffect(pressed ? 0.97 : 1.0)
            .contentShape(Capsule())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

public struct TactileSecondaryButtonStyle: ButtonStyle {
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
        AppleSecondaryGlassButtonBody(
            configuration: configuration,
            tintColor: tintColor,
            fullWidth: fullWidth,
            minWidth: minWidth,
            height: height
        )
    }
}

private struct AppleSecondaryGlassButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let tintColor: Color?
    let fullWidth: Bool
    let minWidth: CGFloat?
    let height: CGFloat

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed

        configuration.label
            .font(.system(size: height <= 30 ? 13 : 13.5, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(fullWidth ? 0.84 : 1.0)
            .allowsTightening(true)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .foregroundStyle(
                (tintColor ?? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                    .opacity(isEnabled ? 1.0 : 0.56)
            )
            .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: height,
                maxHeight: height,
                alignment: .center
            )
            .background {
                AppleFrostedGlassSurface(
                    shape: Capsule(),
                    tint: isEnabled ? tintColor : nil,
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
            .scaleEffect(pressed ? 0.97 : 1.0)
            .contentShape(Capsule())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

public struct TactileIconButtonStyle: ButtonStyle {
    public var tintColor: Color?
    public var diameter: CGFloat

    public init(tint: Color? = nil, diameter: CGFloat = MacRayLayoutMetrics.buttonHeight) {
        self.tintColor = tint
        self.diameter = diameter
    }

    public func makeBody(configuration: Configuration) -> some View {
        AppleIconGlassButtonBody(configuration: configuration, tintColor: tintColor, diameter: diameter)
    }
}

private struct AppleIconGlassButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let tintColor: Color?
    let diameter: CGFloat

    var body: some View {
        let pressed = isEnabled && configuration.isPressed
        let hovered = isEnabled && isHovered && !pressed

        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(
                (tintColor ?? (hovered
                    ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                    : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme)))
                    .opacity(isEnabled ? 1.0 : 0.35)
            )
            .frame(width: diameter, height: diameter, alignment: .center)
            .background {
                AppleFrostedGlassSurface(
                    shape: Circle(),
                    tint: isEnabled ? tintColor : nil,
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
            .scaleEffect(pressed ? 0.95 : 1.0)
            .contentShape(Circle())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

public struct TactileTopBarIconButtonStyle: ButtonStyle {
    public var width: CGFloat
    public var isActive: Bool

    public init(width: CGFloat = 30, isActive: Bool = false) {
        self.width = width
        self.isActive = isActive
    }

    public func makeBody(configuration: Configuration) -> some View {
        AppleTopBarGlassButtonBody(configuration: configuration, width: width, isActive: isActive)
    }
}

private struct AppleTopBarGlassButtonBody: View {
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
            .foregroundStyle(
                isActive
                    ? Color.white
                    : (hovered
                        ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            )
            .frame(width: width, height: 30, alignment: .center)
            .background {
                if isActive {
                    let blue = AppleLiquidGlassTokens.systemBlue(colorScheme: colorScheme)
                    ZStack {
                        Circle().fill(AppleLiquidGlassTokens.systemBlueFill(colorScheme: colorScheme))
                        Circle().fill(AppleLiquidGlassTokens.primaryTopSpecularSheen(isPressed: pressed))
                        Circle().strokeBorder(Color.white.opacity(0.38), lineWidth: 0.75)
                    }
                    .modifier(AppleGlassEffectModifier(shape: Circle(), tint: blue.opacity(0.22)))
                } else {
                    AppleFrostedGlassSurface(
                        shape: Circle(),
                        isHovered: hovered,
                        isPressed: pressed,
                        rimWidth: 0.75
                    )
                }
            }
            .shadow(
                color: isActive
                    ? AppleLiquidGlassTokens.blueGlowColor(colorScheme: colorScheme)
                    : AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme),
                radius: AppleLiquidGlassTokens.featherShadowRadius(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed),
                x: 0,
                y: AppleLiquidGlassTokens.featherShadowY(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed)
            )
            .scaleEffect(pressed ? 0.95 : 1.0)
            .contentShape(Circle())
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// Compact button rendered INSIDE a unified `LiquidGlassPillTrack` (for Top-Right Utility Cluster: History | Pin | ⚙).
public struct GlassClusterIconButtonStyle: ButtonStyle {
    public var isActive: Bool

    public init(isActive: Bool = false) {
        self.isActive = isActive
    }

    public func makeBody(configuration: Configuration) -> some View {
        GlassClusterIconButtonBody(configuration: configuration, isActive: isActive)
    }
}

private struct GlassClusterIconButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let isActive: Bool

    var body: some View {
        let pressed = configuration.isPressed
        let hovered = isHovered && !pressed

        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(
                isActive
                    ? Color.white
                    : (hovered
                        ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme)
                        : AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
            )
            .frame(width: 28, height: 26, alignment: .center)
            .background {
                if isActive {
                    Circle()
                        .fill(AppleLiquidGlassTokens.systemBlueFill(colorScheme: colorScheme))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.6))
                } else if hovered || pressed {
                    Circle()
                        .fill(colorScheme == .dark ? Color.white.opacity(pressed ? 0.14 : 0.10) : Color.black.opacity(pressed ? 0.10 : 0.065))
                }
            }
            .scaleEffect(pressed ? 0.92 : 1.0)
            .contentShape(Circle())
            .animation(MacRayMotion.pressSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// Floating `36x36` Liquid Glass circular lens for the centered `⇄` swap control & `26x26` clear disc.
public struct TactileCircularDiscButtonStyle: ButtonStyle {
    public var diameter: CGFloat

    public init(diameter: CGFloat = 36) {
        self.diameter = diameter
    }

    public func makeBody(configuration: Configuration) -> some View {
        AppleSwapLensButtonBody(configuration: configuration, diameter: diameter)
    }
}

private struct AppleSwapLensButtonBody: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let diameter: CGFloat

    var body: some View {
        let pressed = configuration.isPressed
        let hovered = isHovered && !pressed

        configuration.label
            .foregroundStyle(
                hovered
                    ? AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.98 : 1.0)
                    : AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.84 : 0.82)
            )
            .frame(width: diameter, height: diameter, alignment: .center)
            .background {
                ZStack {
                    AppleFrostedGlassSurface(
                        shape: Circle(),
                        tint: nil,
                        isHovered: hovered,
                        isPressed: pressed,
                        rimWidth: 0.75
                    )
                    // Soft diffused optical highlight on hover (never a harsh solid blue ring)
                    if hovered {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.white.opacity(colorScheme == .dark ? 0.14 : 0.45),
                                        Color.clear,
                                    ],
                                    center: .topLeading,
                                    startRadius: 2,
                                    endRadius: diameter * 0.72
                                )
                            )
                    } else if pressed {
                        Circle()
                            .fill(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.06)
                                    : Color.black.opacity(0.05)
                            )
                    }
                }
            }
            .shadow(
                color: AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme),
                radius: AppleLiquidGlassTokens.featherShadowRadius(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed),
                x: 0,
                y: AppleLiquidGlassTokens.featherShadowY(colorScheme: colorScheme, isHovered: hovered, isPressed: pressed)
            )
            .scaleEffect(pressed ? 0.95 : (hovered ? 1.02 : 1.0))
            .contentShape(Circle())
            .focusEffectDisabled()
            .animation(MacRayMotion.tapSpring, value: pressed)
            .animation(MacRayMotion.hoverEase, value: hovered)
            .onHover { isHovered = $0 }
    }
}

/// Minimal translucent Liquid Glass micro-pill for the engine source badge (`✦ Groq` / `Apple Offline`).
public struct TactileEngineBadgeBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    let accentColor: Color?

    public init(accentColor: Color?) {
        self.accentColor = accentColor
    }

    public var body: some View {
        AppleFrostedGlassSurface(
            shape: Capsule(),
            tint: accentColor,
            isHovered: false,
            isPressed: false,
            rimWidth: 0.6
        )
    }
}
