import MacRayCore
import SwiftUI

/// Shared symmetry & geometry metrics ensuring uniform button heights, corner radii, and spacing across all views.
public enum MacRayLayoutMetrics {
    public static let buttonHeight: CGFloat = 34
    public static let buttonCornerRadius: CGFloat = 10
    public static let buttonHorizontalPadding: CGFloat = 14
    public static let iconButtonWidth: CGFloat = 36
    public static let buttonSpacing: CGFloat = 10
    public static let languageTabHeight: CGFloat = 28
    public static let languageTabCornerRadius: CGFloat = 8
    public static let bottomToolbarHeight: CGFloat = 56
    public static let topBarHeight: CGFloat = 48
}

/// Clean, crisp, flat native macOS card container (`cornerRadius: 12`, subtle 1pt hairline border, zero glass blur clutter).
public struct GlassSectionCard<Content: View>: View {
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
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 9) {
                    if let symbolName {
                        Image(systemName: symbolName)
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 1)
                )
        )
    }
}

// MARK: - Interactive Hover/Press Button Styles (Strict Symmetry)

/// Crisp, non-truncating solid blue action button with fixed height (34pt), corner radius (10pt),
/// and smooth hover/press spring feedback.
public struct PrimaryPillButtonStyle: ButtonStyle {
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(fullWidth: Bool = false, minWidth: CGFloat? = nil) {
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        HoverablePrimaryButtonBody(
            configuration: configuration,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct HoverablePrimaryButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        let fillOpacity: Double = {
            guard isEnabled else { return 0.40 }
            if configuration.isPressed { return 0.80 }
            if isHovered { return 0.92 }
            return 1.0
        }()

        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .foregroundStyle(.white)
            .padding(.horizontal, MacRayLayoutMetrics.buttonHorizontalPadding)
            .frame(
                minWidth: minWidth,
                maxWidth: fullWidth ? .infinity : nil,
                minHeight: MacRayLayoutMetrics.buttonHeight,
                maxHeight: MacRayLayoutMetrics.buttonHeight,
                alignment: .center
            )
            .background(
                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                    .fill(Color.accentColor.opacity(fillOpacity))
            )
            .contentShape(RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous))
            .scaleEffect(isEnabled ? (configuration.isPressed ? 0.97 : (isHovered ? 1.01 : 1.0)) : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Crisp, non-truncating secondary action button matching `PrimaryPillButtonStyle` height (34pt) and radius (10pt).
public struct CleanBorderedButtonStyle: ButtonStyle {
    public var tintColor: Color?
    public var fullWidth: Bool
    public var minWidth: CGFloat?

    public init(tint: Color? = nil, fullWidth: Bool = false, minWidth: CGFloat? = nil) {
        self.tintColor = tint
        self.fullWidth = fullWidth
        self.minWidth = minWidth
    }

    public func makeBody(configuration: Configuration) -> some View {
        HoverableBorderedButtonBody(
            configuration: configuration,
            tintColor: tintColor,
            fullWidth: fullWidth,
            minWidth: minWidth
        )
    }
}

private struct HoverableBorderedButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let tintColor: Color?
    let fullWidth: Bool
    let minWidth: CGFloat?

    var body: some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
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
            .background(
                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                    .fill(
                        isEnabled && (isHovered || configuration.isPressed)
                            ? (tintColor ?? Color.primary).opacity(configuration.isPressed ? 0.12 : 0.06)
                            : Color(nsColor: .controlBackgroundColor)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                            .strokeBorder(
                                (tintColor ?? Color(nsColor: .separatorColor)).opacity(isEnabled && isHovered ? 1.0 : 0.80),
                                lineWidth: 1
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous))
            .scaleEffect(isEnabled ? (configuration.isPressed ? 0.97 : (isHovered ? 1.01 : 1.0)) : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Uniform icon-only toolbar button (`36×34`, `cornerRadius: 10`) with smooth hover/press feedback.
public struct CleanIconButtonStyle: ButtonStyle {
    public var tintColor: Color?

    public init(tint: Color? = nil) {
        self.tintColor = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        HoverableIconButtonBody(configuration: configuration, tintColor: tintColor)
    }
}

private struct HoverableIconButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let tintColor: Color?

    var body: some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(
                (tintColor ?? (isHovered && isEnabled ? Color.primary : Color.secondary))
                    .opacity(isEnabled ? 1.0 : 0.35)
            )
            .frame(
                width: MacRayLayoutMetrics.iconButtonWidth,
                height: MacRayLayoutMetrics.buttonHeight,
                alignment: .center
            )
            .background(
                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                    .fill(
                        isEnabled && (isHovered || configuration.isPressed)
                            ? (tintColor ?? Color.primary).opacity(configuration.isPressed ? 0.13 : 0.06)
                            : Color(nsColor: .controlBackgroundColor)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous)
                            .strokeBorder(
                                (tintColor ?? Color(nsColor: .separatorColor)).opacity(isEnabled && isHovered ? 0.95 : 0.72),
                                lineWidth: 1
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: MacRayLayoutMetrics.buttonCornerRadius, style: .continuous))
            .scaleEffect(isEnabled ? (configuration.isPressed ? 0.94 : (isHovered ? 1.03 : 1.0)) : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Compact symmetrical top-bar icon button (`28×28` or custom width, `cornerRadius: 8`) for Pin, Settings, Close, and Swap.
public struct TopBarIconButtonStyle: ButtonStyle {
    public var width: CGFloat
    public var isActive: Bool
    public var showsBorder: Bool

    public init(
        width: CGFloat = MacRayLayoutMetrics.languageTabHeight,
        isActive: Bool = false,
        showsBorder: Bool = false
    ) {
        self.width = width
        self.isActive = isActive
        self.showsBorder = showsBorder
    }

    public func makeBody(configuration: Configuration) -> some View {
        HoverableTopBarIconButtonBody(
            configuration: configuration,
            width: width,
            isActive: isActive,
            showsBorder: showsBorder
        )
    }
}

private struct HoverableTopBarIconButtonBody: View {
    @State private var isHovered: Bool = false

    let configuration: ButtonStyle.Configuration
    let width: CGFloat
    let isActive: Bool
    let showsBorder: Bool

    var body: some View {
        configuration.label
            .foregroundStyle(isActive ? Color.accentColor : (isHovered ? Color.primary : Color.secondary))
            .frame(width: width, height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
            .background(
                RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                    .fill(
                        isActive
                            ? Color.accentColor.opacity(configuration.isPressed ? 0.22 : 0.15)
                            : (configuration.isPressed
                                ? Color.primary.opacity(0.11)
                                : (isHovered
                                    ? Color.primary.opacity(0.06)
                                    : (showsBorder ? Color(nsColor: .windowBackgroundColor).opacity(0.85) : Color.clear)))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous)
                            .strokeBorder(
                                isActive
                                    ? Color.accentColor.opacity(0.38)
                                    : (showsBorder ? Color(nsColor: .separatorColor).opacity(isHovered ? 0.9 : 0.65) : Color.clear),
                                lineWidth: 1
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: MacRayLayoutMetrics.languageTabCornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.93 : (isHovered ? 1.03 : 1.0))
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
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
