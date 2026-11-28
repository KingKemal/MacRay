import AppKit
import MacRayCore
import SwiftUI

/// In-window Settings view rendered seamlessly inside the exact same popover or floating panel
/// as the translator, with animated category pills and a top-right `×` close button returning to Translator.
public struct InWindowSettingsView: View {
    @Bindable var state: MacRayAppState
    let onClose: () -> Void

    @Namespace private var sectionTabNamespace

    public init(state: MacRayAppState, onClose: @escaping () -> Void) {
        self.state = state
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            settingsHeaderBar
            Divider()
            SettingsSectionRouter(state: state, section: state.selectedSection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
            Divider()
            settingsFooterBar
        }
        .environment(\.layoutDirection, state.localizer.isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private var settingsHeaderBar: some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                HapticFeedback.light()
                onClose()
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(TopBarIconButtonStyle(width: 30, showsBorder: true))
            .keyboardShortcut(.escape, modifiers: [])
            .help(state.localizer.languageCode == "ru" ? "Вернуться к переводчику" : "Back to Translator")

            HStack(alignment: .center, spacing: 8) {
                ForEach(SettingsSection.allCases) { section in
                    SettingsCategoryPill(
                        title: shortSectionTitle(for: section),
                        symbolName: section.symbolName,
                        isSelected: state.selectedSection == section,
                        namespace: sectionTabNamespace
                    ) {
                        HapticFeedback.light()
                        withAnimation(.snappy(duration: 0.22)) {
                            state.selectedSection = section
                        }
                    }
                }
            }
            .padding(.vertical, 8)

            Spacer(minLength: 8)

            Button {
                HapticFeedback.light()
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .buttonStyle(TopBarIconButtonStyle(width: 30, showsBorder: true))
            .help(state.localizer.languageCode == "ru" ? "Закрыть настройки" : "Close Settings")
        }
        .padding(.horizontal, 14)
        .frame(height: MacRayLayoutMetrics.topBarHeight)
        .background(.ultraThinMaterial)
    }

    private var settingsFooterBar: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.permissions.accessibilityGranted && state.isEventTapRunning ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text("MacRay v\(AppUpdateConfig.currentVersion) (\(AppUpdateConfig.currentBuild))")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 10)

            Button {
                HapticFeedback.medium()
                NSApplication.shared.terminate(nil)
            } label: {
                Text(state.t("menubar.action.quit"))
                    .lineLimit(1)
            }
            .buttonStyle(CleanBorderedButtonStyle(tint: .red))
        }
        .padding(.horizontal, 14)
        .frame(height: 60)
        .background(.ultraThinMaterial)
    }

    private func shortSectionTitle(for section: SettingsSection) -> String {
        let lang = state.localizer.languageCode
        if lang == "ru" {
            switch section {
            case .translator: return "Переводчик"
            case .switcher: return "Раскладка"
            case .general: return "Основные"
            case .support: return "Поддержка"
            }
        }
        if lang == "th" {
            switch section {
            case .translator: return "แปลภาษา"
            case .switcher: return "แป้นพิมพ์"
            case .general: return "ทั่วไป"
            case .support: return "สนับสนุน"
            }
        }
        switch section {
        case .translator: return "Translator"
        case .switcher: return "Layout"
        case .general: return "General"
        case .support: return "Support"
        }
    }
}

private struct SettingsCategoryPill: View {
    let title: String
    let symbolName: String
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .foregroundStyle(isSelected ? Color.white : (isHovered ? Color.primary : Color.secondary))
            .padding(.horizontal, 11)
            .frame(height: MacRayLayoutMetrics.languageTabHeight, alignment: .center)
            .background {
                if isSelected {
                    TactileActivePillBackground()
                        .matchedGeometryEffect(id: "activeSettingsTab", in: namespace)
                } else if isHovered {
                    TactileHoverPillBackground()
                }
            }
            .contentShape(Capsule())
            .offset(y: (!isSelected && isHovered) ? -0.5 : 0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovered)
    }
}

// MARK: - Clean In-Window 2-Step First-Launch Onboarding (Accessibility Only)

public struct OnboardingWizardView: View {
    @Bindable var state: MacRayAppState
    @State private var step: Int = 1

    public init(state: MacRayAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                ForEach(1...2, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(height: 5)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 18)

            ScrollView {
                Group {
                    if step == 1 {
                        onboardingStep1
                    } else {
                        onboardingStep2
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack(alignment: .center, spacing: MacRayLayoutMetrics.buttonSpacing) {
                if step > 1 {
                    Button(state.t("onboarding.button.back")) {
                        withAnimation(.snappy(duration: 0.22)) {
                            step -= 1
                        }
                    }
                    .buttonStyle(CleanBorderedButtonStyle(minWidth: 120))
                }

                Spacer()

                if step < 2 {
                    Button(state.t("onboarding.button.next")) {
                        withAnimation(.snappy(duration: 0.22)) {
                            step += 1
                        }
                    }
                    .buttonStyle(PrimaryPillButtonStyle(minWidth: 120))
                } else {
                    Button(state.t("onboarding.button.finish")) {
                        withAnimation(.snappy(duration: 0.24)) {
                            state.completeOnboarding()
                        }
                    }
                    .buttonStyle(PrimaryPillButtonStyle(minWidth: 160))
                }
            }
            .padding(.horizontal, 20)
            .frame(height: MacRayLayoutMetrics.bottomToolbarHeight)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { state.refreshPermissions() }
    }

    private var onboardingStep1: some View {
        GlassSectionCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "keyboard.badge.ellipsis")
                        .font(.system(size: 34))
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.t("onboarding.step1.title"))
                            .font(.system(size: 20, weight: .bold))
                        Text(state.t("onboarding.step1.subtitle"))
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                DescribedPicker(
                    title: state.t("setting.language.title"),
                    description: state.t("setting.language.desc"),
                    selection: $state.settings.uiLanguageCode
                ) {
                    ForEach(SupportedLanguage.all) { lang in
                        Text(lang.code == "system" ? lang.nativeName : "\(lang.nativeName) (\(lang.englishName))")
                            .tag(lang.code)
                    }
                }
            }
        }
    }

    private var onboardingStep2: some View {
        GlassSectionCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(state.t("onboarding.step2.title"))
                    .font(.system(size: 20, weight: .bold))
                Text(state.t("onboarding.step2.subtitle"))
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: state.permissions.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(state.permissions.accessibilityGranted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.t("onboarding.perm.accessibility"))
                            .font(.system(size: 14.5, weight: .medium))
                        Text(state.permissions.accessibilityGranted ? state.t("onboarding.perm.granted") : state.t("onboarding.perm.needed"))
                            .font(.system(size: 13))
                            .foregroundStyle(state.permissions.accessibilityGranted ? .green : .orange)
                    }
                    Spacer()
                    Button(state.t("onboarding.perm.openSettings")) {
                        PermissionsService.promptAccessibilityPermission()
                        PermissionsService.openAccessibilitySettings()
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                }

                HStack {
                    Spacer()
                    Button {
                        state.refreshPermissions()
                    } label: {
                        Label(
                            state.localizer.languageCode == "ru" ? "Проверить снова" : "Refresh Status",
                            systemImage: "arrow.clockwise"
                        )
                        .lineLimit(1)
                    }
                    .buttonStyle(CleanBorderedButtonStyle())
                }
            }
        }
    }
}
