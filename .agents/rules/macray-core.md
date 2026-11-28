---
trigger: always_on
description: Permanent engineering, release, signing, and privacy invariants for the MacRay macOS repository.
---

# MacRay Core Workspace Rules

Always follow these non-negotiable invariants when working inside the **MacRay** repository:

## 1. Communication & Code Language
- **User communication**: Always respond to the user in clear, natural **Russian**.
- **Codebase & documentation artifacts**: Write all Swift 6 code, identifiers, HTML/CSS/JS, rules, skills, workflows, and technical comments in **English**.

## 2. Platform, Compiler & Test Gates
- **Target platform**: Apple Silicon macOS **27.3** (`arm64` only, Swift 6 strict concurrency).
- **Xcode toolchain**: When `xcode-select` points to Command Line Tools, invoke `xcodebuild` with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- **Zero compiler warnings**: Both `clean build test` (Pass 1) and `Release` `clean build` (Pass 2) MUST compile with **0 Swift 6 warnings**.
- **Mandatory tests**: Run the full `MacRayTests` suite (`xcodebuild -project MacRay.xcodeproj -scheme MacRay -destination 'platform=macOS,arch=arm64' clean build test`) and confirm 100% pass before any release or merge.
- **Project generation**: Keep `Scripts/generate_xcodeproj.py` and `Scripts/generate_localization.py` in sync whenever adding source files, version bumps, or localized strings, then regenerate `MacRay.xcodeproj` and `Resources/Localizable.xcstrings`.

## 3. Code Signing & macOS TCC Preservation
- Always sign packaged `MacRay.app` builds with the persistent Keychain identity `"Apple Development: kulievelnur1986@gmail.com (2B4F7239Y4)"` whenever present in Keychain (handled automatically by `Scripts/package_installer.sh`), preserving macOS Accessibility (TCC) permissions across 1-click self-updates.
- Always verify every packaged bundle with `codesign --verify --deep --strict` and inspect Designated Requirement (`codesign -d -r -`) before publishing a DMG.

## 4. Strict Privacy & Security Gate (Every Commit)
- **Zero secrets or credentials**: Never commit API keys, tokens, passwords, or key material (`AIzaSy...`, `AQ....`, `gsk_...`, `sk-...`, `.env`, Keychain dumps) in git-tracked files, tests (use clearly synthetic demo placeholders only where parser tests require a pattern), logs, or `docs/`.
- **Zero private PII**: Never include personal phone numbers, IIN, or IBAN anywhere in the repository or `docs/`. Only the explicitly approved public contact (`kulievelnur1986@gmail.com`) and public donation coordinates from `AppDonationConfig.swift` are permitted.
- **No user-text telemetry**: Never log typed keystrokes, clipboard contents, translations, or passwords in `ErrorLogService` or anywhere else.
