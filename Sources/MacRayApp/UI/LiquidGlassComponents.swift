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
                            ? Color(red: 0.09, green: 0.13, blue: 0.22).opacity(0.62)
                            : Color.white.opacity(0.88)
                    )
                if colorScheme == .light {
                    shape.strokeBorder(Color.black.opacity(0.085), lineWidth: 0.75)
                    shape
                        .inset(by: 0.75)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(0.98), location: 0.0),
                                    .init(color: Color.white.opacity(0.22), location: 0.35),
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
        TactilePrimaryButtonStyle(fullWidth: fullWidth, minWidth: minWidth, height: height)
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
        TactileSecondaryButtonStyle(tint: tintColor, fullWidth: fullWidth, minWidth: minWidth, height: height)
            .makeBody(configuration: configuration)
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
        TactileIconButtonStyle(tint: tintColor, diameter: diameter)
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
        TactileTopBarIconButtonStyle(width: width, isActive: isActive)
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
                .frame(maxWidth: 280)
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

/// Self-documenting shortcut selector with crisp monospaced shortcut badge (`14pt`, `height: 34`) and `13pt` description.
public struct DescribedShortcutRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let description: String
    @Binding var binding: HotkeyBinding
    let presets: [HotkeyBinding]

    public init(
        title: String,
        description: String,
        binding: Binding<HotkeyBinding>,
        presets: [HotkeyBinding]
    ) {
        self.title = title
        self.description = description
        self._binding = binding
        self.presets = presets
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(AppleLiquidGlassTokens.primaryText(colorScheme: colorScheme))
                Spacer()
                Menu {
                    ForEach(presets, id: \.self) { preset in
                        Button(preset.displayString) {
                            binding = preset
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "command")
                            .font(.system(size: 12, weight: .semibold))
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
                            rimWidth: 0.75
                        )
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
            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(AppleLiquidGlassTokens.secondaryText(colorScheme: colorScheme))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}
