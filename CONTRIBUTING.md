# Contributing to MacRay

Thank you for your interest in improving **MacRay**! MacRay is 100% free, open-source (MIT), zero-telemetry, and built exclusively for Apple Silicon (`arm64`) on macOS 26/27+.

## Project Architecture

- `Sources/MacRayCore/` — Pure Swift 6 actor-isolated services:
  - `EventTapService` — Global `CGEventTap` FIFO event stream (`AsyncStream`), UTF-16 `kVK_Delete` pacing (`1.8 ms`), `0x4D435259` loop guard.
  - `KeyboardLayoutMapper` — Dynamic Carbon `UCKeyTranslate` bidirectional layout tables and `TISSelectInputSource` switching.
  - `TextTransformEngine` — Smart auto-switch heuristics, Sticky-Shift, post-factum symbol repair, case cycler, list continuation, code/URL protection.
  - `TranslationRouterService`, `GeminiTranslationService`, `OpenAICompatibleTranslationService` — Multi-provider translation routing (Apple Offline default, Gemini 2.5 Flash, Groq/OpenRouter/Local Ollama/Custom) with automatic offline fallback.
  - `ErrorLogService` — Privacy-safe local diagnostics logger (`~/Library/Logs/MacRay/macray.log`, 1 MB rotation, strict secret redaction).
  - `UpdateService`, `ClipboardService`, `PerAppLayoutService`, `SecureInputGuard`, `KeychainStore`, `SettingsStore`, `DictionaryStore`, `TranslationHistoryStore`.
- `Sources/MacRayApp/` — Native AppKit + SwiftUI interface (`StatusBarPopoverController`, `MenuBarPopoverView`, `SettingsSectionsViews`, `ThemeShellViews`, `LiquidGlassComponents`, `MacRayAppState`).
- `Tests/MacRayTests/` — Swift Testing unit tests.
- `Resources/` — `Localizable.xcstrings` (16 languages, 100% EN/RU/TH), `Assets.xcassets`, `Info.plist`, `MacRay.entitlements`.
- `Scripts/` — Deterministic generators for `Localizable.xcstrings`, `AppIcon`, `MacRay.xcodeproj`, and `MacRay.dmg`.

## Local Development Setup

1. Clone the repository and open `MacRay.xcodeproj` in Xcode on an Apple Silicon Mac (`arm64`).
2. Run the unit test suite from Xcode (`⌘U`) or Terminal:
   ```bash
   xcodebuild -project MacRay.xcodeproj -scheme MacRay -destination 'platform=macOS,arch=arm64' test
   ```
3. Build Release and package a local DMG:
   ```bash
   xcodebuild -project MacRay.xcodeproj -scheme MacRay -configuration Release -destination 'platform=macOS,arch=arm64' clean build
   bash Scripts/package_installer.sh
   ```

## Engineering Guidelines

- **Swift 6 Strict Concurrency**: Keep `SWIFT_STRICT_CONCURRENCY = complete` with **zero compiler warnings**.
- **Privacy & Zero Telemetry**: Never persist typed text, translated messages, clipboard contents, passwords, or API keys to disk or logs. Always preserve password field bypass (`IsSecureEventInputEnabled` + `AXSecureTextField`).
- **Localization**: When adding UI strings, update `Scripts/generate_localization.py` (with EN, RU, and TH translations) and run `python3 Scripts/generate_localization.py`.
- **Project File**: When adding or removing Swift source files, update `Scripts/generate_xcodeproj.py` and run `python3 Scripts/generate_xcodeproj.py`.

## Pull Requests & Feedback

1. Fork the repository and create a topic branch (`git checkout -b feat/my-improvement`).
2. Include unit tests for any new logic or bug fixes.
3. Open a Pull Request using the PR template.
4. For bug reports or ideas, open a [GitHub Issue](https://github.com/KingKemal/MacRay/issues).
