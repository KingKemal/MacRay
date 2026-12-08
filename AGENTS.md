# MacRay Repository Instructions

MacRay is a 100% free, zero-telemetry, open-source macOS utility (`arm64`, Swift 6, targeting macOS 27.3) combining automatic keyboard layout switching (`CGEventTap` + Carbon `UCKeyTranslate`), a native Menu Bar two-column translator (`Apple Offline`, Groq, OpenRouter, Local Ollama, Gemini) with offline `NSSpellChecker` suggestions, Liquid Glass Light & Dark UI, and a 1-click GitHub Releases self-updater.

## Core Invariants
1. **Languages**: Communicate with the user in **Russian**; write all code, identifiers, technical comments, rules, and skills in **English**.
2. **Build & Test Standard**: Target Apple Silicon (`arm64`) on macOS 27.3 with **zero Swift 6 compiler warnings** and **100% passing `MacRayTests`** before every release. Use `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` when invoking `xcodebuild`.
3. **Code Signing**: Sign `MacRay.app` via `Scripts/package_installer.sh` using the persistent Apple Development Keychain certificate when available, and always run `codesign --verify --deep --strict`.
4. **Privacy & Security**: Before every commit, verify zero real API keys, tokens, passwords, personal emails, cards, wallets, or private PII in git-tracked files and `docs/`.
5. **Shared Core**: Whenever `/Users/kemalpasaoglu/Documents/MacRayCore` is modified, run `swift test`, commit/push `MacRayCore` when a remote is configured, and rebuild/test `MacRay` before pushing.
5. **UI & Theme Preservation**: Keep both Light Mode (crisp, airy, high-contrast frosted Liquid Glass) and Dark Mode (balanced translucent obsidian glass) intact when editing `Sources/MacRayApp/UI/` or `docs/index.html`.

## Key Repository Paths
- `Sources/MacRayCore/` — Pure Swift 6 core library (`EventTapService`, `TextTransformEngine`, `TranslationRouterService`, `UpdateService`, `SelfUpdateInstaller`, configs).
- `Sources/MacRayApp/UI/` — Liquid Glass SwiftUI + AppKit UI (`LiquidGlassDesignSystem.swift`, `MenuBarPopoverView.swift`, `SpellCheckingTextView.swift`, `SettingsSectionsViews.swift`).
- `Tests/MacRayTests/MacRayCoreTests.swift` — Swift Testing unit test suite.
- `Scripts/` — `generate_xcodeproj.py`, `generate_localization.py`, `package_installer.sh`.
- `docs/index.html` & `docs/.nojekyll` — Self-contained GitHub Pages landing page (`https://kingkemal.github.io/MacRay/`).

## Available Project Skills & Slash Workflows
- **Skill `macray-release`** / **`/release`** (`.agents/workflows/release.md`): End-to-end version bump, 2-pass build & test verification, persistent signing, DMG packaging, commit/push, and GitHub Release publication.
- **Skill `macray-website`** / **`/site`** (`.agents/workflows/site.md`): Self-contained Apple-style Liquid Glass updates for `docs/index.html`, HTML/privacy audit, and push to `origin/main` for GitHub Pages.
