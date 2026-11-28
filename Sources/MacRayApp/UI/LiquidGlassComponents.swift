import MacRayCore
import SwiftUI

/// Shared symmetry & geometry metrics ensuring uniform button heights, corner radii, and spacing across all views.
public enum MacRayLayoutMetrics {
    public static let buttonHeight: CGFloat = 34
    public static let settingsButtonHeight: CGFloat = 30
    public static let buttonCornerRadius: CGFloat = 17
    public static let buttonHorizontalPadding: CGFloat = 14
    public static let iconButtonWidth: CGFloat = 34
    public static let buttonSpacing: CGFloat = 10
    public static let languageTabHeight: CGFloat = 26
    public static let languageTabCornerRadius: CGFloat = 13
    public static let bottomToolbarHeight: CGFloat = 60
    public static let topBarHeight: CGFloat = 54
}

/// Apple Liquid Glass continuous `16pt` rounded settings card (`white 0.55` Light / `white 0.06` Dark)
/// with a `0.5pt` diagonal refractive glass rim — zero harsh gray boxy outlines.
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
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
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
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                shape
                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.55))
                if colorScheme == .light {
                    shape.strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5)
                }
                shape
                    .strokeBorder(
                        AppleLiquidGlassTokens.refractiveRim(colorScheme: colorScheme),
                        lineWidth: 0.5
                    )
            }
        }
        .shadow(
            color: AppleLiquidGlassTokens.featherShadowColor(colorScheme: colorScheme).opacity(0.65),
            radius: 6,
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
            }
            .toggleStyle(.switch)

            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}

/// Self-documenting picker with `14.5pt` label and `13pt` helper description beneath.
public struct DescribedPicker<SelectionValue: Hashable, Content: View>: View {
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
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}

/// Self-documenting shortcut selector with crisp monospaced shortcut badge (`14pt`, `height: 34`) and `13pt` description.
public struct DescribedShortcutRow: View {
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
                    .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
                    .frame(height: MacRayLayoutMetrics.buttonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                            )
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}
