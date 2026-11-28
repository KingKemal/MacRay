---
description: Bump version, run full MacRayTests and Release arm64 build with zero Swift 6 warnings, sign and package MacRay.dmg, commit/push, and publish GitHub Release.
---

# `/release` — Autonomous MacRay Release Workflow

Execute the full MacRay release pipeline autonomously inside `~/Documents/MacRay` following the **`macray-release`** skill (`.agents/skills/macray-release/SKILL.md`):

1. Read `.agents/skills/macray-release/SKILL.md` and `.agents/rules/macray-core.md`.
2. Determine the target version from the user's message (or bump patch version if unspecified) and increment `CURRENT_PROJECT_VERSION`.
3. Apply any requested fixes/features, update all version references, `CHANGELOG.md`, `README.md`, `RELEASE_NOTES_vX.Y.Z.md`, and regenerate localization + `MacRay.xcodeproj`.
4. Run the secrets/PII audit, Pass 1 (`clean build test` on `arm64`, 0 Swift 6 warnings), Pass 2 (`Release clean build` on `arm64`, 0 Swift 6 warnings), and `bash Scripts/package_installer.sh` (verifying `"Apple Development: kulievelnur1986@gmail.com (2B4F7239Y4)"` signature via `codesign --verify --deep --strict`).
5. Commit (`"Release MacRay vX.Y.Z"`), push to `origin/main`, publish GitHub Release `vX.Y.Z` with `~/Documents/MacRay/MacRay-Installer/MacRay.dmg`, verify via `gh release view`, and report back in Russian.
