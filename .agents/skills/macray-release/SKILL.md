---
name: macray-release
description: >-
  End-to-end release procedure for MacRay on macOS Apple Silicon (arm64).
  Use this skill whenever the user asks to bump the MacRay version, build a Release MacRay.app,
  sign with the persistent Apple Development certificate, package ~/Documents/MacRay/MacRay-Installer/MacRay.dmg,
  update CHANGELOG.md and release notes, commit and push to origin/main, or publish a GitHub Release via gh release create.
---

# MacRay Release Runbook

Follow this exact sequence to ship a clean, verified MacRay release on `arm64` (macOS 27.3, Swift 6).

## 0. Shared `MacRayCore` Package Sync
Before building or releasing `MacRay`, check `/Users/kemalpasaoglu/Documents/MacRayCore`:
```bash
cd /Users/kemalpasaoglu/Documents/MacRayCore && git status -sb && git remote -v && swift test
```
If any files in `MacRayCore` were modified:
- Commit cleanly and push to its configured remote (`git push`), or report clearly if no remote is configured (never invent a remote URL).
- Then rebuild and test `MacRay` against the updated local `MacRayCore` package.

## 1. Version Bump & Regeneration
Determine the target semantic version `X.Y.Z` and increment build number `N = currentBuild + 1`, then update every version reference:
1. `Sources/MacRayCore/Config/AppUpdateConfig.swift` — `currentVersion = "X.Y.Z"`, `currentBuild = "N"`.
2. `Scripts/generate_xcodeproj.py` — `MARKETING_VERSION = X.Y.Z;`, `CURRENT_PROJECT_VERSION = N;`.
3. `Scripts/package_installer.sh` — DMG `-volname "MacRay X.Y.Z Installer"` and `Установка_MacRay.txt` version strings.
4. `Tests/MacRayTests/MacRayCoreTests.swift` — update `semanticVersionComparison()` assertions for `"X.Y.Z"` and `"N"`, plus add tests for any new behavior.
5. Update `README.md`, prepend the `[X.Y.Z]` entry in `CHANGELOG.md`, and write `RELEASE_NOTES_vX.Y.Z.md` in Russian.

Regenerate localization and the Xcode project:
```bash
python3 Scripts/generate_localization.py && python3 Scripts/generate_xcodeproj.py
```

## 2. Privacy & Secrets Audit
Before building or committing, confirm zero leaked credentials or private PII exist in tracked sources, resources, scripts, or `docs/`:
```bash
! grep -rnE 'AIzaSy[0-9A-Za-z_-]{20,}|gsk_[0-9A-Za-z]{20,}|sk-[0-9A-Za-z]{20,}|AQ\.[0-9A-Za-z_-]{20,}' Sources Resources Scripts docs
```

## 3. Two-Pass Build & Test Verification (Zero Swift 6 Warnings)
Run both passes targeting `arm64` with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`:

1. **Pass 1 (Clean Build + Full Unit Test Suite)**:
   ```bash
   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
     xcodebuild -project MacRay.xcodeproj -scheme MacRay \
     -destination 'platform=macOS,arch=arm64' \
     -derivedDataPath .build clean build test
   ```
   Confirm `TEST SUCCEEDED`, all tests passing, and **0 Swift compiler warnings** (ignore Apple's standard `appintentsmetadataprocessor` notice).

2. **Pass 2 (Release `arm64` Clean Build)**:
   ```bash
   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
     xcodebuild -project MacRay.xcodeproj -scheme MacRay \
     -configuration Release -destination 'platform=macOS,arch=arm64' \
     -derivedDataPath .build clean build
   ```
   Confirm `BUILD SUCCEEDED` and **0 Swift compiler warnings**.

## 4. Persistent Code Signing & DMG Packaging
Run the packager script:
```bash
bash Scripts/package_installer.sh
```
Verify from script output:
- Signed with the persistent Apple Development certificate when present in Keychain (fallback: `"MacRay Local Sign"` with stable Designated Requirement).
- `codesign --verify --deep --strict ~/Documents/MacRay/MacRay-Installer/MacRay.app` succeeds.
- `lipo -info` reports `arm64`, and `Info.plist` matches `X.Y.Z` / build `N`.
- Artifacts updated in `~/Documents/MacRay/MacRay-Installer/`: `MacRay.dmg`, `MacRay.app`, `Установка_MacRay.txt`.

## 5. Commit, Push & Publish GitHub Release
```bash
git status --short
git add -A
git commit -m "Release MacRay vX.Y.Z"
git push origin main
/opt/homebrew/bin/gh release create vX.Y.Z ~/Documents/MacRay/MacRay-Installer/MacRay.dmg \
  --repo KingKemal/MacRay \
  --title "MacRay vX.Y.Z" \
  --notes-file RELEASE_NOTES_vX.Y.Z.md
/opt/homebrew/bin/gh release view vX.Y.Z --repo KingKemal/MacRay --json tagName,name,url,assets
```

## 6. Final Report
Reply to the user in **Russian** with:
- Summary of changes included in `vX.Y.Z`.
- Test count, 0 Swift 6 warnings confirmation, and signing identity details.
- Clickable links to the GitHub Release, direct `MacRay.dmg` download URL, and local installer artifacts.
