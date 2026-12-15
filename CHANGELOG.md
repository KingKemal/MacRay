# Changelog

All notable changes to **MacRay** are documented in this file.

## [2.3.23] (48) - 2026-12-15

### Added & Changed

- Единый визуал переводчика с двумя перекрывающимися пузырями и знаком обмена (⇄) для macOS и iOS (1024×1024 Light/Dark), чёткий шаблонный значок статус-бара StatusBarTranslateTemplate@2x (18×18 pt), мягкая светлая (#F2F4F9 / #FBFAFE) и тёмная (#161822 / #1E1C26) темы без белых вспышек, защита от коллизий RU→RU / EN→EN и авто-миграция моделей Gemini без HTTP 404


## [2.3.22] (47) - 2026-12-15

### Added & Changed

- Обновление иконок переводчика (светлая/тёмная тема) и значка статус-бара MacRay


## [2.3.21] (46) - 2026-12-14

### Added & Changed

- Чистка мёртвых заглушек MacRayInWindowTranslateCard, адаптивные дневные/ночные иконки KMLD + чёткий template-значок статус-бара, автопереключение одинакового языка в режиме Auto, 4 стиля перевода (включая Деловой) и точная передача разговорной лексики, 3-шаговый мастер настройки, панель быстрых команд ⌘K и просмотр/очистка логов в Настройках


## [2.3.20] (45) - 2026-12-11

### Added & Changed

- Балансировка скобок и быстрые команды в MacRayInWindowTranslateCard


## [2.3.19] (44) - 2026-12-11

### Added & Changed

- Добавление наглядного блока коротких команд и раскладки в интерфейс MacRayInWindowTranslateCard


## [2.3.18] (43) - 2026-12-11

### Added & Changed

- Балансировка скобок в MenuBarPopoverView.swift и релиз MacRay


## [2.3.17] (42) - 2026-12-11

### Added & Changed

- Балансировка скобок MacRayInWindowTranslateCard и релиз MacRay


## [2.3.16] (41) - 2026-12-11

### Added & Changed

- Закрытие скобки структуры MacRayInWindowTranslateCard и зелёный релиз MacRay


## [2.3.15] (40) - 2026-12-11

### Added & Changed

- Исправление скобок на строке 1232 в MenuBarPopoverView.swift и релиз MacRay


## [2.3.14] (39) - 2026-12-11

### Added & Changed

- Фикс синтаксиса строки 1232 и встройка MacRayInWindowTranslateCard в MenuBarPopoverView


## [2.3.13] (38) - 2026-12-11

### Added & Changed

- Исправление синтаксиса в MenuBarPopoverView.swift и встройка MacRayInWindowTranslateCard


## [2.3.12] (37) - 2026-12-11

### Added & Changed

- Встраивание MacRayInWindowTranslateCard в основной поток поповера MacRay


## [2.3.11] (36) - 2026-12-11

### Added & Changed

- Фикс вызова TextTransformEngine().polishPunctuationAndSpacing в MenuBarPopoverView.swift


## [2.3.10] (35) - 2026-12-11

### Added & Changed

- Подключение TextTransformEngine, кнопка Поменять и подсветка обработки в MacRayInWindowTranslateCard


## [2.3.9] (34) - 2026-12-11

### Added & Changed

- Асинхронная обработка режимов перевода/грамматики, кнопка В ввод и раскрываемая карточка в MacRay


## [2.3.8] (33) - 2026-12-11

### Added & Changed

- Фикс ButtonStyle в MenuBarPopoverView.swift и зелёный релиз v2.3.x


## [2.3.7] (32) - 2026-12-11

### Added & Changed

- Раскрывающаяся карточка перевода и правок, полноэкранный текст и быстрый подхват буфера в MacRay


## [2.3.6] (31) - 2026-12-11

### Added & Changed

- Фикс сборки MenuBarPopoverView.swift и чистый релиз MacRayInWindowTranslateCard


## [2.3.5] (30) - 2026-12-11

### Added & Changed

- Встроенное окно перевода и правок (Перевод/Грамматика/Короче/Деловой тон) в поповере MacRay


## [2.3.4] (29) - 2026-12-11

### Added & Changed

- Пакетное обновление UI: быстрый блок Перевод/Грамматика/Улучшить и плавный переход тем


## [2.3.3] (28) - 2026-12-11

### Added & Changed

- Улучшение UI: доработка тем, оверлеев и поповера MacRay


## [2.3.2] (27) - 2026-12-11

### Added & Changed

- Поле своей инструкции в баре, смягчённый светлый фон outputCard и быстрое копирование


## [2.3.1] — 2026-12-08

### Added & Changed
- **Strict Grid Symmetry & Clean Window Header (`MenuBarPopoverView.swift`, `ThemeShellViews.swift`, `LiquidGlassComponents.swift`)**:
  - Separated window utility controls (`Theme`, `Expand`, `Pin`, `Settings`, `Close ✕`, optional `History`) into a dedicated `46pt` top header bar with uniform `30×30` Liquid Glass circles and `6pt` spacing.
  - Aligned source and target language pill tracks flush to their respective `50% / 50%` card axes with the `36×36` swap button (`⇄`) centered cleanly between them.
  - Made Tone (`Живой / Обычный / Вежливый`) and Refinement (`Короче / Проще / Грамотнее`) strips strictly `50% / 50%` with equal-width segments and legible disabled contrast.
  - Built a symmetrical 4-button `36pt` bottom action row (`Из буфера` / `Перевести` || `Копировать` / `Вставить ⌘↩`) with zero empty gaps.
- **Native 120Hz Zero-Jitter Resize & Dynamic Auto-Sizing (`FloatingOverlays.swift`, `MacRaySettings.swift`)**:
  - Implemented `NativeWindowResizeGrip` using global AppKit screen coordinates (`NSEvent.mouseLocation`) with `CATransaction.setDisableActions(true)` for butter-smooth corner and bottom-edge resizing (double-click resets to compact size).
  - Added `TranslatorWindowSizer` to expand smoothly for long/multi-line texts inside screen bounds and return to the compact baseline when cleared.
- **Smooth 120Hz Light / Dark / Auto Theme Switching (`MacRayAppState.swift`, `FloatingOverlays.swift`, `LiquidGlassDesignSystem.swift`, `SpellCheckingTextView.swift`)**:
  - Synchronized AppKit `NSAppearance` (`CATransaction` + subtle `0.18s` fade transition, zero geometry relayout or shadow invalidation) with SwiftUI `withAnimation(MacRayMotion.themeFade)` and permanently mounted `opacity`-crossfaded Dark/Light glass layers on a stable `.popover` material for jitter-free 120Hz switching across all windows, Settings, Onboarding, and `NSTextView`.
- **Enhanced Zero-PII Diagnostics & Quick Logs Access (`ErrorLogService.swift`, `MacRayAppState.swift`, `FloatingOverlays.swift`, `SettingsSectionsViews.swift`)**:
  - Added structured operational logging for `[Theme]`, `[Window/Resize]`, `[Translator]` (provider/model, character count, tone/refinement, fallback reason, duration in ms, status), and `[Core/Sync]` — strictly zero user text, clipboard, passwords, emails, or API keys.
  - Added one-click **Logs Folder** (`~/Library/Logs/MacRay`), **Open Log**, and **Copy Diagnostics** controls in Settings.
- **Mixed-Language Auto Detection & Multi-Line Apple Offline (`TranslationRouterService.swift`, `MenuBarPopoverView.swift`)**:
  - Replaced single-character script checks with proportional script-ratio detection (`detectEffectiveSourceLanguage`) so mixed EN+RU texts translate cleanly into Russian instead of passing through untranslated.
  - Preserved exact line breaks for long multi-line texts in Apple Offline via batched `TranslationSession.translations(from:)`.
- **Audit, Cleanup & Privacy**:
  - Removed unused `MacRayDesktopVoiceService.swift` and unused microphone/speech Info.plist keys (macOS uses system dictation).
  - Scrubbed all remaining personal contacts/names across config, docs, skills, and installer scripts in favor of studio branding (**KMLD MUSIC LAB**) and GitHub Issues.
  - Updated official website (`docs/index.html` + `docs/changelog-data.js`) with data-driven release history, shared `MacRayCore` architecture overview, responsive mobile navigation, and **KMLD MUSIC LAB** creator section.

## [2.3.0] — 2026-12-08

### Added
- **Multi-Provider AI Cascade (`Groq → Gemini → OpenRouter` + Backups + Apple Offline)**:
  - Escalating per-provider cooldowns (`60s → 120s → 300s`), HTTP 413 payload guards, live API key verification, and automatic failover to healthy backups or Apple Offline.
- **Tones & AI Refinements**:
  - Added `Живой / Обычный / Вежливый` tones and `Короче / Проще / Грамотнее` refinements with clean rollback on failure.
- **Shared `MacRayCore` Ecosystem & Developer Section**:
  - Integrated cross-platform `MacRayCore` (`CloudSyncEngine`, `SynchronizableKeychainStore`, `AppleAuthManager`, `EntitlementSyncBridge`), subscription status card, and **KMLD MUSIC LAB** About Developer screen with studio avatar & adaptive logos.
  - Added ETag/304 caching and rate-limit backoff in `UpdateService`.

## [2.2.1] — 2026-11-28

### Fixed & Hardened
- **2-Letter Russian Whitelist Punctuation Preservation (`TextTransformEngine.swift`)**:
  - High-confidence short wrong-layout Russian tokens followed by `,` or `.` (e.g., `ye,` → `ну,`, `Ye,` → `Ну,`, `lf,` → `да,`, `Lf,` → `Да,`, `yj,` → `но,`, `rfr,` → `как,`, `ye.` → `ну.`) now preserve trailing punctuation instead of letting `,` convert into Cyrillic `б` (`нуб` / `даб`), alongside full all-caps support (`YE` → `НУ`, `LF` → `ДА`).
- **Hardened `CGEventTap` Replacement & Timeout Recovery (`EventTapService.swift`)**:
  - Guarded `handleWordCompleted` during active synthetic replacements so layout switching and replacement history only record when a replacement actually executed.
  - Reset transient Right-Option state and active typing buffer whenever macOS emits `.tapDisabledByTimeout` or `.tapDisabledByUserInput` while re-enabling the event tap.
- **Light Mode Liquid Glass Consistency (`ThemeShellViews.swift`, `SettingsSectionsViews.swift`)**:
  - Upgraded `OnboardingWizardView` from flat opaque system backgrounds to `LiquidGlassPopoverCanvas()` with crisp Light Mode hairlines and elevated high-contrast typography, and aligned remaining Settings helper captions to legible Light Mode slate (`#474F5E`) while keeping Dark Mode untouched.

### Website (`docs/index.html`)
- Updated official GitHub Pages site to `v2.2.1` with `requestAnimationFrame`-throttled scroll progress, active-section pill tracking in the sticky Liquid Glass navbar, `:focus-visible` keyboard focus rings, working mockup **«Копировать»** / **«Перевести»** buttons, and a new **`ye, → ну,`** interactive showcase scenario.

## [2.2.0] — 2026-11-28

### Changed
- **Crisp, High-Contrast Light Mode Liquid Glass (`LiquidGlassDesignSystem.swift`, `LiquidGlassComponents.swift`, `MenuBarPopoverView.swift`, `ThemeShellViews.swift`, `SettingsSectionsViews.swift`, `SpellCheckingTextView.swift`)**:
  - Upgraded the Light Mode popover backing to a luminous frosted white glass veil (`0.77–0.84` over vibrancy) with a crisp `0.75pt` outer hairline (`black 0.10`) and `1pt` inner top specular edge (`white 0.95`) so dark or busy desktop wallpapers never bleed through as muddy gray fog.
  - Increased Light Mode text and control contrast: deep charcoal/ink primary text (`#171A21`) across SwiftUI & AppKit `NSTextView`, cool slate secondary labels & inactive language pills (`#474F5E`), bright frosted white secondary buttons (`white 0.86`) with `0.75pt` bottom/side hairline (`black 0.11`) + white top specular highlight and clean feather elevation (`black 0.07`, `radius: 5, y: 2`), elevated Settings cards (`white 0.82` + `black 0.08` hairline), and vibrant Apple Blue primary gradient pills (`#007AFF` → `#0062E6`).
  - Kept Dark Mode completely untouched and balanced.

### Fixed
- **High-Confidence 2-Letter Russian Whitelist in `EN -> RU` Auto-Switch (`TextTransformEngine.swift`)**:
  - Verified capitalization-preserving conversion for common 2-letter and short Russian words typed on English layout (`Ye` → `Ну`, `ye` → `ну`, `Lf` → `Да`, `Yt` → `Не`, `Jy` → `Он`, `Ns` → `Ты`, `Vs` → `Мы`, `Ds` → `Вы`, `Bp` → `Из`, `Jn` → `От`, `Lj` → `До`, `Pf` → `За`, `Yj` → `Но`, `Kb` → `Ли`, `nfr` → `так`, `Rfr` → `Как`, `xnj` → `что`, `dct` → `все`, `tcnm` → `есть`) while keeping genuine 1-letter keys (`r`, `k`, `a`, `i`) and 2-letter English words (`in`, `on`, `no`, `ok`, `me`, `we`, `he`, `to`, `do`, `go`, `so`, `up`, `by`, `my`, `as`, `at`, `or`, `if`, `is`, `it`, `be`) untouched.
- **Clean Buffer Reset on `Backspace` Across Word Boundaries (`EventTapService.swift`)**:
  - Pressing `Backspace` right after a Space or punctuation boundary cleanly resets the active word buffer instead of merging stale committed characters.

## [2.1.2] — 2026-11-28

### Fixed
- **High-Confidence 2-Letter Russian Whitelist in `EN -> RU` Auto-Switch (`TextTransformEngine.swift`)**:
  - Added immediate capitalization-preserving conversion for common 2-letter and short Russian words typed in English layout (`Ye` → `Ну`, `ye` → `ну`, `Lf` → `Да`, `Yt` → `Не`, `Jy` → `Он`, `Ns` → `Ты`, `Vs` → `Мы`, `Ds` → `Вы`, `Bp` → `Из`, `Jn` → `От`, `Lj` → `До`, `Pf` → `За`, `Yj` → `Но`, `Kb` → `Ли`, `nfr` → `так`, `Rfr` → `Как`, `xnj` → `что`, `dct` → `все`, `tcnm` → `есть`).
  - Preserved strict protection for genuine 1-letter keys (`r`, `k`, `a`, `i`) and valid 2-letter English words (`ok`, `in`, `on`, `no`, `me`, `to`, `is`, `it`, etc.).
- **Clean Buffer Reset on `Backspace` Across Word Boundaries (`EventTapService.swift`)**:
  - Pressing `Backspace` immediately after a Space or punctuation word boundary now cleanly resets the active word buffer instead of resurrecting stale committed characters, eliminating merged keystrokes and backspace miscounts.

## [2.1.1] — 2026-11-28

### Changed
- **Persistent Apple Development Code Signing for Stable macOS TCC Permissions**:
  - Updated `Scripts/package_installer.sh` to prioritize a valid `Apple Development` certificate from Keychain (falling back to `MacRay Local Sign` with stable Designated Requirement, then ad-hoc) and verify every packaged build with `codesign --verify --deep --strict`, `codesign -dv --verbose=2`, and `codesign -d -r -`.
  - Enables live end-to-end verification of the 1-click self-updater (`v2.1.0` → `v2.1.1`) while preserving macOS Accessibility permissions across updates.

## [2.1.0] — 2026-11-28

### Added
- **1-Click In-App Self-Updater (`SelfUpdateInstaller.swift`)**:
  - Downloads `MacRay.dmg` with live byte-level progress, silently mounts via `hdiutil attach -nobrowse -quiet -plist`, verifies `CFBundleIdentifier == "com.kingkemal.macray"`, stages the updated app, detaches the DMG cleanly, spawns a detached `/bin/sh` helper that waits for exit, atomically swaps the bundle, clears quarantine xattr, and relaunches the new `MacRay.app` automatically (with graceful fallback to Downloads/Finder if `/Applications` isn't writable).
- **Automated Daily Update Check + Native macOS Notification + Expandable «Что нового»**:
  - Checks GitHub Releases once every 24 hours (starting 10 seconds after launch), posts a single native `UNUserNotificationCenter` notification per discovered version tag, shows a subtle Liquid Glass notification dot on the `⚙` icon, and renders a collapsible `DisclosureGroup` («Что нового в vX.Y.Z») with cleanly formatted release notes right inside Settings → Основные.
- **Stable Designated Requirement Code Signing in `Scripts/package_installer.sh`**:
  - Automatically signs `MacRay.app` with `"MacRay Local Sign"` and stable Designated Requirement (`=designated => identifier "com.kingkemal.macray" and certificate leaf[subject.CN] = "MacRay Local Sign"`) when installed in Keychain so macOS TCC preserves Accessibility permission across updates, verifying with `codesign --verify --deep --strict` and `codesign -d -r -`.

### Changed
- **Logical 4-Tab Settings Order (`Основные` First)**:
  - Reordered the centered Liquid Glass Settings tab bar to **`Основные` | `Переводчик` | `Раскладка` | `Поддержка`** with `Основные` as default first tab.

### Fixed
- **Hardened `CGEventTap` Russian Punctuation-Letter Auto-Switching & Short English Protection**:
  - Punctuation keys representing Russian letters (`,eltn` → `будет`, `nfr;t` → `также`, `[jhjij` → `хорошо`, `.,rf` → `юбка`, `cj;fktyb.` → `сожалению`) stay intact inside the typing buffer and convert cleanly, while trailing sentence punctuation (`ghbdtn,` → `привет,`) is preserved accurately.
  - Added built-in protection for genuine short English words & tech acronyms (`ok`, `no`, `in`, `on`, `mac`, `git`, `api`, `url`, `http`, `com`) so they are never falsely converted.
  - Increased backspace pacing (`2.6 ms` external / `3.5 ms` fallback + atomic in-process `NSTextView` replacer inside MacRay) for zero dropped characters.
- **Spellcheck Suggestions on Both Left-Click & Single-Word Selection**:
  - Floating Liquid Glass suggestion bubble now opens reliably on both left-click and single-word selection of genuinely misspelled words while strictly validating complete word tokens and dismissing immediately on typing.

## [2.0.1] — 2026-11-28

### Fixed
- **Softened Centered Swap Button (`⇄`) Liquid Glass Styling (`LiquidGlassDesignSystem.swift`)**:
  - Removed the harsh solid blue ring/tint on hover and disabled default macOS focus ring (`.focusEffectDisabled()`).
  - Replaced with pure Apple Liquid Glass (`0.75pt` diagonal white specular rim), soft diffused optical highlight on hover, gentle `0.95` press-down response, spring `180°` rotation, and Force Touch haptic tick.
- **Eliminated Stale / False Spellcheck Suggestion Bubbles (`TranslatorSpellHelper.swift`, `SpellCheckingTextView.swift`)**:
  - Immediately dismisses the suggestion popover on `shouldChangeTextIn`, `textDidChange`, non-empty selection change, `Esc`, outside click, focus loss, and popover close.
  - Always expands to complete full-word boundaries and validates the full word token against `NSSpellChecker` — valid completed words (e.g., `комфортно`, `comfortable`) never display stale prefix suggestions (such as `комар`).
- **Instant macOS Light / Dark Mode & Wallpaper Appearance Sync (`LiquidGlassDesignSystem.swift`, `SpellCheckingTextView.swift`, `FloatingOverlays.swift`)**:
  - Added `viewDidChangeEffectiveAppearance()` overrides on both `DynamicLiquidGlassEffectView` (`NSVisualEffectView`) and `MacRayTranslatorNSTextView` (`NSTextView`) to refresh dynamic `.labelColor` / `.controlAccentColor` / `.clear` text & vibrancy immediately.
  - Kept `popover.appearance = nil` and added `AppleInterfaceThemeChangedNotification` refresh so Liquid Glass surfaces update instantaneously on macOS Light/Dark switches.

## [2.0.0] — 2026-11-28

### Changed
- **Full Apple Liquid Glass Redesign (macOS 26/27.3 HIG — Light & Dark Modes)**:
  - Created `LiquidGlassDesignSystem.swift` replacing opaque white/flat-gray boxes and heavy drop shadows with genuine macOS translucency (`NSVisualEffectView` `.popover` vibrancy + adaptive glass veil) and native SwiftUI `.glassEffect(...)` with `0.75pt` diagonal refractive rims and feather-light elevation (`radius: 8, y: 3`).
  - Grouped left/right language selectors, top-right utility cluster (`History | Pin | ⚙`), and the centered 4-tab Settings bar (`Переводчик | Раскладка | Основные | Поддержка`) into unified Apple-style floating Liquid Glass pill tracks (`LiquidGlassPillTrack`) with gliding Apple System Blue (`#007AFF` / `#0A84FF`) active lenses.
  - Removed the duplicate left `←` back button in Settings (keeping one clean circular frosted glass `×` close button on the top right), upgraded Settings cards to continuous `16pt` frosted glass cards with `0.5pt` refractive rims, and styled the centered `36×36` `⇄` swap lens and Spellcheck suggestion bubble in matching Apple Liquid Glass.
  - Moved the redundant Quick Translator hotkey row out of Settings → Переводчик into Раскладка → Горячие клавиши so the Translator tab stays cleanly focused.

### Fixed
- **Eliminated `dможет` Auto-Switch Corruption Inside MacRay & After Punctuation (`/`)**:
  - Added `/` (and `\`, `=`, `+`, `|`) to hard word boundaries in `VolatileTypingBuffer`, added automatic buffer reset on manual layout switches and `NSTextView` autocorrect/click events, and implemented an atomic in-process `NSTextView` replacer (`MacRayTranslatorNSTextView.replaceInActiveEditor`) eliminating synthetic backspace races inside MacRay.
- **Fixed Click-to-Suggest Spellcheck Popover on Misspelled Russian/English/Hyphenated Words**:
  - `MacRayTranslatorNSTextView.mouseDown` now hit-tests the exact clicked character index via `characterIndexForInsertion(at:)` AND reads macOS `NSLayoutManager`'s `.spellingState` red-underline range directly, paired with multilingual `NSSpellChecker` auto-detection (`language: nil` + `ru`/`ru_RU`/`en`/`en_US`) and `correction` + `guesses` lookup.
- **Smart Auto-Flip When Pasting Target-Language Text (`TranslatorLanguageLogic.resolveAutoFlipIfTargetLanguagePasted`)**:
  - Pasting or typing text clearly belonging to the target language (confidence `>= 0.75` via script ratio + `NLLanguageRecognizer`) into a manually locked source language automatically flips source ↔ target before translating so untranslated text is never echoed.
- **Zero Corrupted / Identical-Text History Entries**:
  - `TranslationHistoryStore` strictly rejects identical `source == translated` entries, and `MacRayAppState` commits strictly from the completed translation snapshot (`lastCompletedSnapshot`), preventing pre-swap text from ever mixing with post-swap language codes.

## [1.5.0] — 2026-11-28

### Added
- **Liquid Glass (macOS 26/27.3 `.glassEffect`) + Floating 3D Depth (`TactileButtonStyle.swift`)**:
  - Upgraded the popover toolbars and all action controls to authentic Liquid Glass surfaces with refractive top-left specular rims, curved glass luminance sheen, multi-layer floating levitation shadows, and living hover/press physics (gentle upward float `-1.5pt` on hover, physical sink `+1.5pt` + `0.965` scale + collapsed shadow + spring bounce-back on press) in both Light Mode and Dark Mode.
  - Calmed live-typing feedback: removed jarring spinner jumps inside the `Перевести` button and placed a subtle progress indicator inside the output engine pill.
- **Native Force Touch Haptic Feedback (`HapticFeedback.swift`)**:
  - Added `NSHapticFeedbackManager` tactile feedback (`.alignment` for pills/tabs/swap/toggles, `.generic` for primary actions & successful key tests, `.levelChange` for spellcheck suggestion replacement & copy confirmation), controlled by the new **«Тактильный отклик (Force Touch)»** (`hapticFeedbackEnabled`) toggle in Settings → Основные.
- **German-Cockpit Ergonomics & 4-Tab Settings**:
  - Consolidated 6 crowded Settings tabs into **4 spacious, zero-truncation tabs**: **`Переводчик`**, **`Раскладка`** (with collapsible **Правила приложений** and **Личный словарь** subsections), **`Основные`**, and **`Поддержка`**, with clear `←` / `×` navigation back to Translator.
  - Reorganized Translator button zones cleanly: compact right-aligned utility cluster (History when enabled, Pin, `⚙`) in the top bar; single clear button (`×`) inside the input pane (removed duplicate Trash button); removed redundant «Открыть переводчик» button and history transcript list from Settings (keeping only the toggle + compact clear button).

### Fixed
- **Language Swap (`⇄`) & Dynamic Active Pill Promotion (`TranslatorLanguageLogic.swift`)**:
  - Swapping `Русский → ไทย` now cleanly switches source to `ไทย` and target to `Русский`, dynamically promoting non-default active languages directly into the visible left/right quick-pill rows so the active pill is never hidden or stale.
- **Hardened AI Translation Prompts**:
  - Hardened Groq/OpenAI-compatible and Gemini prompts to strictly return only the translated text, never reply conversationally or ask for text, and translate cleanly even if the pasted text differs from the declared source language.
- **Zero-Spam Translation History Deduplication (`TranslationHistoryStore.swift`)**:
  - Live-typing debounce ticks no longer spam partial keystrokes into history; entries are recorded on explicit finalize actions (Copy, Insert, Translate, Swap, Paste) or after a calm typing pause, automatically merging progressive prefixes into ONE clean entry.

## [1.4.1] — 2026-11-28

### Changed
- **Tactile 3D / Raised Button Design System (`TactileButtonStyle.swift`) Across Light & Dark Modes**:
  - **Primary Blue 3D Capsule Buttons** (`Перевести`, `Вставить`, primary Settings actions): top-to-bottom vivid blue gradient (`#2E9BFF` → `#0063E5`), overhead `1pt` specular bevel highlight, blue ambient glow + tight contact shadow, hover brightness lift (`+4%`), and physical press-down (`offset(y: 1.5)`, `scaleEffect(0.97)`, collapsed shadow, pressed inner-top dark shade, `.spring(response: 0.20, dampingFraction: 0.65)` bounce-back).
  - **Secondary & Icon Raised 3D Buttons** (`Копировать`, Paste, Clear, Pin, `⚙`, Settings actions): Soft-3D light gradient (`#FFFFFF` → `#EFF2F7`) with crisp white specular bevel in Light Mode, and elevated dark graphite hardware-key gradient (`#34363C` → `#24262B`) with overhead specular rim and dual-layer deep shadows in Dark Mode (zero flat dark buttons or muddy glows).
  - **Raised 3D Active Language & Settings Pills**: upgraded selected language tabs (`Auto`, `Русский`, `English`, `ไทย`, `•••`) and Settings category tabs to raised 3D blue capsules preserving `matchedGeometryEffect` transitions, with subtle hover lift on inactive tabs and generous `ScrollView` padding so drop shadows are never clipped.
  - **Tactile Circular Swap Disc (`⇄`, `34×34`) & Recessed Engine Badge**: raised 3D circular disc for centered `⇄` swap (with spring `180°` rotation) and clean subtly recessed pill finish for the engine source badge (`✦ Groq`, `Apple Offline`).

## [1.4.0] — 2026-11-28

### Added
- **Native Offline Spellcheck & Click-to-Suggest Popover in Translator (100% Free Apple `NSSpellChecker`)**:
  - Replaced SwiftUI `TextEditor` in the translator input pane with a native AppKit `NSTextView` (`SpellCheckingTextView.swift`) featuring continuous spellchecking, grammar checking, optional auto-correction, `NSSpellChecker.shared.automaticallyIdentifiesLanguages = true` (seamlessly supporting Russian, English, etc.), smart-quote/dash suppression for clean translations, `⌘↩` submit shortcut, and full right-click spelling context menu.
  - Added an interactive floating **Suggestions Bubble** (`SpellSuggestionBubbleController`) that appears directly above any left-clicked misspelled word (`textView.firstRect(forCharacterRange:)`), showing up to 5 clickable replacement pills plus **Learn Word** (`NSSpellChecker.shared.learnWord`) and **Ignore Word** (`NSSpellChecker.shared.ignoreWord`) actions with full macOS Undo support and immediate translation refresh.
  - Added two toggles in **Настройки → Переводчик** (both enabled by default): **«Подчёркивать ошибки и предлагать замены»** (`translatorSpellCheckEnabled`) and **«Автоисправление опечаток»** (`translatorAutoCorrectEnabled`).
  - Added `TranslatorSpellHelper` and comprehensive unit tests in `MacRayTests` covering word-range detection, UTF-16 replacement bounds, live `NSSpellChecker` suggestions, and settings persistence.

## [1.3.1] — 2026-11-28

### Changed
- **Updated Free AI Provider Presets (No Credit Card Required)**:
  - **Groq**: updated default model from deprecated `llama-3.3-70b-versatile` to **`openai/gpt-oss-120b`** (`https://api.groq.com/openai/v1`), with automatic migration for existing users upgrading from v1.3.0.
  - **OpenRouter**: updated default free model to **`openrouter/free`** (`https://openrouter.ai/api/v1`).
  - **Local Ollama**: updated default endpoint & model to `http://localhost:11434/v1` and **`gemma3`**.
  - Clarified in Gemini Settings helper text that Google AI Studio may require billing (`Payment required`) depending on the Google Cloud project, while built-in **Apple Offline** and **Groq / OpenRouter** work free without a credit card.

### Fixed
- **Clear HTTP Error Diagnostics (No Opaque `-1011`) & `AIza…` / `AQ.…` Gemini Support**:
  - Added full support for both classic Google AI Studio keys (`AIza…`) via `generativelanguage.googleapis.com` (`x-goog-api-key` header) AND new Google AI Studio / Vertex AI Express keys (`AQ.…`) via `aiplatform.googleapis.com/v1/publishers/google/models/<model>:generateContent` with `"role": "user"` and automatic cross-endpoint fallback.
  - Added automatic Gemini model fallback chain (`gemini-2.5-flash` → `gemini-2.5-flash-lite` → `gemini-2.0-flash`) on `404` / `429`.
  - Replaced opaque `-1011` (`NSURLErrorBadServerResponse`) errors across both Gemini and OpenAI-compatible services with structured `TranslationProviderError` parsing exact `HTTP <code>: <server message>` (with strict redaction for `AIza…`, `AQ.…`, `gsk_…`, `sk-…`, and `Bearer` tokens) and logging cleanly to `~/Library/Logs/MacRay/macray.log`.
  - Automatically trims whitespace, newlines, BOM, and zero-width characters from all saved/loaded API keys.
- **UI Refinements**:
  - Moved the circular **`⇄`** swap button (`32×32`) out of the top header and vertically centered it directly on the vertical divider between the source and output text areas, with balanced inner padding so text never overlaps it.
  - Fixed bottom-right button truncation (`Копир…`, `Встав…`): full labels **`Копировать`** and **`Вставить`** now render completely on a single line at both default (`760pt`) and minimum (`700pt`) window widths.

### Added
- **Live "Проверить ключ" (`Test Key`) Buttons**: Inline test probe (`"Hello"` → `"Привет"`) in Settings → Переводчик for both Gemini and OpenAI-compatible providers (Groq / OpenRouter / Ollama) showing green `✓ Ключ работает (<model>)` or exact red HTTP diagnostic hints (`401`, `402`, `403`, `404`, `429`).
- **Clear Fallback Hint on Output Badge**: When an AI provider falls back to Apple Offline, the output badge shows a compact hint (e.g., `Apple Offline · Gemini HTTP 402` / `Apple Offline · Groq HTTP 429`) with full tooltip details.

## [1.3.0] — 2026-11-28

### Added
- **Native Menu Bar `NSPopover` with Centered Pointer Arrow**: Anchored directly beneath the Menu Bar status item with smooth Genie-like scale-from-anchor open/close animations (`0.22–0.26s`), `Pin` mode (`applicationDefined` behavior) to keep the translator above chats, and smooth dynamic resizing (`560…960 × 300…720`).
- **Multi-Provider Translation Router (`TranslationRouterService`)**:
  - Free **Apple Offline Translation** by default.
  - Optional **Google Gemini API** (`gemini-2.5-flash`) stored in macOS Keychain.
  - Optional **OpenAI-Compatible AI Provider** (`OpenAICompatibleTranslationService`) with one-click presets for **Groq**, **OpenRouter**, **Local Ollama** (no key required), and **Custom** endpoints.
  - Routing modes (`Auto`, `Apple Offline Only`, `Gemini API`, `Custom OpenAI-Compatible`) with automatic silent fallback to Apple Offline.
- **Translation Engine Source Badge**: Subtle pill in the output pane showing the exact engine (`Apple Offline`, `✦ Gemini AI`, `✦ Groq`, `✦ OpenRouter`, `✦ Local AI`, `✦ Custom AI`).
- **Toggleable Translation History**: Off by default for minimalism; when enabled, shows a compact clock popover in the translator with the last 10 entries and "Clear History".
- **Privacy-Safe Diagnostics Log (`ErrorLogService`)**: Non-sensitive technical logging to `~/Library/Logs/MacRay/macray.log` (1 MB rotation, strict secret redaction) with **"Открыть лог ошибок"** and **"Скопировать отчёт об ошибке"** buttons in Settings.
- **Persistent Local Code Signing**: `Scripts/package_installer.sh` automatically uses `"MacRay Local Sign"` certificate if installed in Keychain (preserving Accessibility trust across rebuilds) with clean ad-hoc fallback.
- **Complete GitHub Repository Kit**: `.gitignore`, `CHANGELOG.md`, `RELEASE_NOTES_v1.3.md`, `.github/ISSUE_TEMPLATE/*`, `.github/PULL_REQUEST_TEMPLATE.md`, updated `README.md`, `CONTRIBUTING.md`, and MIT `LICENSE`.

### Changed
- **In-Window Settings (`⚙` → `×`)**: Settings open smoothly inside the same anchored popover with animated category pills (`matchedGeometryEffect`) — no detached Settings window.
- **Hola-Style Two-Column Polish**: Flag-badged `•••` language menus, circular center `⇄` swap button with spring rotation, animated active blue language pills, and equal-height (`34pt`) symmetrical toolbars with hover/press feedback.
- Updated feedback contact to GitHub Issues.

### Removed
- Completely removed custom Snippets (`{cursor}` templates, snippet editor UI, snippet settings, tests, and localization keys) for a leaner, more focused architecture.

## [1.2.0] — 2026-11-28
- Full codebase & UI symmetry audit, stale translation request cancellation (`translationGeneration`), `VolatileTypingBuffer` focus/revert reset fix, layout fallback switching, and graceful GitHub `404` / no-releases handling.

## [1.1.0] — 2026-11-28
- Removed voice dictation/speech modules and dual-theme switcher; introduced clean two-column Hola-style translator, optional Gemini API Key in Keychain, and GitHub Releases auto-update check.

## [1.0.0] — 2026-11-28
- Initial Apple Silicon (`arm64`) release of MacRay with Carbon `UCKeyTranslate` + `CGEventTap` keyboard layout switching.
