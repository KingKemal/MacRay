## Summary
Briefly describe the changes in this Pull Request and why they are needed.

## Checklist
- [ ] Built cleanly on Apple Silicon (`arm64`) with **zero Swift 6 concurrency/compiler warnings**
- [ ] All unit tests pass (`xcodebuild test -project MacRay.xcodeproj -scheme MacRay -destination 'platform=macOS,arch=arm64'`)
- [ ] Zero telemetry, zero paid dependencies, and password/SecureEventInput bypass preserved
- [ ] Localization updated via `Scripts/generate_localization.py` (EN / RU / TH) if UI strings changed
- [ ] Xcode project updated via `Scripts/generate_xcodeproj.py` if source files were added/removed
