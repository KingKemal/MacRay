# Changelog

All notable changes to **MacRay** are documented in this file (synchronized with `AppUpdateConfig.swift` and `docs/changelog.json`).

## [2.4.3] (52) — 2026-12-24

### Изменения (RU)
- Исправлен сбой MacRay при вводе текста. Приложение теперь проверяет текущую раскладку клавиатуры в главной очереди macOS.
- Переводчик собирает ответ Gemini из всех видимых частей, сохраняя пробелы между ними.

### Changes (EN)
- Fixed a crash while typing. MacRay now checks the active keyboard layout on the macOS main queue.
- Gemini translations now include all visible parts of the response and preserve spaces between them.

## [2.4.2] (51) — 2026-12-24

### Изменения (RU)
- Исправлен сбой при нажатии «Развернуть» и при переходе из всплывающего окна в отдельное окно перевода.
- Панель стилей больше не читает ключи из связки ключей при каждой перерисовке окна.
- При возврате к компактному виду MacRay восстанавливает размер окна без повторного пересчёта его рамки во время изменения размера.

### Changes (EN)
- Fixed a crash when expanding the translator from the menu bar into a separate window.
- The style toolbar no longer reads credentials from Keychain on each redraw.
- Returning to compact mode restores the previous window size without nested frame changes.

## [2.4.1] (50) — 2026-12-23

### Изменения (RU)
- Если предложение начинается с «С», «И», «И с» или «А я», MacRay ждёт следующего слова и учитывает возможную опечатку при выборе раскладки.
- Если до начала замены вы продолжили ввод или перешли в другое приложение, MacRay пропускает запоздалое исправление.
- После отмены автозамены то же исправление приостанавливается на пять минут в текущем приложении. Ручное преобразование снимает паузу.
- Исключения учитывают запятые и точки. Удаление исключения на Mac сохраняет перевод того же слова на iPhone.
- Переводчик учитывает характерные буквы украинского и казахского языков. Mac и iPhone используют общие правила выбора сервисов перевода и обработки ошибок.

### Changes (EN)
- For Russian sentence openings such as “С”, “И”, “И с” and “А я”, MacRay checks the following word and considers possible typos before switching layouts.
- MacRay skips a pending correction if you type another character or switch apps before replacement begins.
- Undo pauses the same correction for five minutes in the current app. Manual conversion clears the pause.
- Exceptions handle trailing commas and periods. Removing a Mac exception preserves the iPhone translation of the same word.
- The translator recognizes distinctive Ukrainian and Kazakh letters. Mac and iPhone share provider selection and error handling.

## [2.4.0] (49) — 2026-12-21

### Added & Changed (RU)
- **Мгновенная локализация интерфейса (`RU / EN / TH` и `System`)**: смена языка применяется сразу без перезапуска во всех окнах, вкладках, меню строки состояния, тултипах, онбординге, всплывающей инлайн-панели и сообщениях проверки API-ключей/фолбэков.
- **Чёткий векторный значок в строке меню macOS (`FloatingOverlays.swift`)**: чистый векторный шаблон (`NSImage.isTemplate = true`) без блёклой заливки и без глобальной подмены `NSApp.appearance` — контрастно читается на светлом и тёмном меню-баре с индикаторами активности и паузы.
- **Единая дизайн-система кнопок и динамическая ширина вкладок (`MacRayButtonStyles.swift`, `ThemeShellViews.swift`)**: 5 унифицированных компонентов (`Primary`, `Secondary`, `Destructive`, `Chip / Segmented`, `IconButton`), единый футер «Завершить MacRay» во всех вкладках настроек и динамический расчёт минимальной ширины окна настроек по активной локали без обрезки 6 верхних вкладок.
- **6 логичных вкладок настроек на `SettingsCard` без дублей (`SettingsSectionsViews.swift`)**: «Перевод и ИИ», «Раскладка», «Шорткаты» (5 чистых непересекающихся комбинаций с проверкой дублей и системных конфликтов macOS), «Система», «Логи и синк» (удалён дублирующийся блок разработчика) и обновлённый раздел «Об авторе» (**KMLD MUSIC LAB** с одним чистым крупным брендовым аватаром и карточками «О проекте», «Официальные каналы», «Приватность и BYOK», «Версия и правовая информация»).
- **3 тона перевода и чистые чипы доработки**: возвращены 3 тона (`Живой / Обычный / Вежливый`) в полном соответствии с ядром `MacRayCore` и `MacRay Mobile` (с автоматической миграцией устаревшего значения `business → polite`), убраны лишние значки рядом с чипами `Короче / Проще / Грамотнее`.
- **Диагностика, обновления и мультиязычный сайт (`docs/`)**: устранён спам `Window/Resize autoSize` в `macray.log`, добавлен пропуск одиночных символов (`count <= 1`) в ИИ-каскаде, встроен актуальный локальный `What's New` при лимитах GitHub API (HTTP 403/429), а сайт `kingkemal.github.io/MacRay` полностью переведён на `RU / EN / TH`.

### Added & Changed (EN)
- **Live Trilingual UI (`EN / RU / TH` & `System`)**: immediate zero-restart localization across all windows, status bar menus, tooltips, onboarding, inline selection bar, and API error/fallback hints.
- **High-Contrast Vector Menu Bar Template Icon**: pure vector `isTemplate = true` status item icon isolated from window-scoped dark appearance overrides so it never washes out on light macOS menu bars.
- **Unified Button Design System & Dynamic 6-Tab Settings Width**: reusable `Primary`, `Secondary`, `Destructive`, `Chip / Segmented`, and `IconButton` styles, consistent Settings Quit footer, and locale-aware minimum Settings width preventing tab truncation.
- **6-Tab `SettingsCard` Architecture & Cleaned 5-Shortcut Set**: reorganized Settings into *Translate & AI*, *Layout*, *Shortcuts* (`⌥T`, `⌥⇧T`, `⌥Space`, `⌃⌥C`, `⌃⌥D` with internal + macOS conflict warnings), *System*, *Logs & Sync*, and a redesigned *About* view (**KMLD MUSIC LAB**) with zero duplicated sections.
- **3 Core Tones & Clean Refinement Chips**: aligned tones to *Casual / Neutral / Polite* 1:1 with `MacRayCore` (migrating legacy `"business"` → `.polite`) and removed shortcut badge clutter from *Shorter / Simpler / Smarter*.
- **Diagnostics, Rate-Limit Fallback & Trilingual GitHub Pages Site**: debounced `Window/Resize autoSize` log entries, bypassed cloud/on-device AI cascade for single-character inputs, added local `What's New` fallback during GitHub API rate limits, and redesigned `docs/` with full client-side `RU / EN / TH` switching.

---

## [2.3.21 – 2.3.23] (46–48) — 2026-12-14 .. 2026-12-15

### Added & Fixed
- **Window Focus, Unpinned Popover & Floating Panel Policy (`FloatingOverlays.swift`, `TranslatorWindowFocusPolicy`)**:
  - Unpinned popovers and Settings views close cleanly and reset `isShowingSettingsInWindow = false` upon focus loss, outside click, or Space change; pinned (`📌`) windows remain visible at `.floating` level while releasing key focus so external apps never lose keyboard input.
  - Preserved a single root `NSHostingController` across popover ↔ detached floating panel transitions and isolated `preSettingsSize` / `preExpandSize` dimensions.
- **Unified 2-Bubble (`⇄`) Iconography & Softened Light / Dark Themes**:
  - Updated macOS/iOS app icons and brand assets; tuned softened Light theme (`#F2F4F9` / `#FBFAFE`, zero harsh `#FFFFFF` glare) and Dark theme (`#161822` / `#1E1C26`).
- **Language Pair & Provider Hardening**:
  - Bidirectional `Auto` target flip when input language matches selected target language; migrated deprecated Gemini models to `gemini-2.5-flash-lite` to prevent HTTP 404 failures; protected Russian abbreviation «ии» → «ИИ» from false `EN ↔ RU` layout conversion.
  - Added Quick Commands popover (`⌘K`), 3-step first-launch Setup Wizard, and in-app diagnostic log viewer.

---

## [2.3.2 – 2.3.20] (27–45) — 2026-12-11 .. 2026-12-14

### Added
- **On-Device Apple Intelligence Tier (`AppleIntelligenceService`, `FoundationModels`)**:
  - Optional free local cascade tier (`beforeCloud`, `afterCloud`, or `disabled`) splitting long texts into paragraph-preserving ~1,500-character chunks with automatic fallback to cloud AI or Apple Offline.
- **Floating Non-Activating Inline Selection Bar (`InlineSelectionBarPanel.swift`, `⌥⇧T`)**:
  - Appears near selection bounds (or cursor fallback) without stealing focus from the active app; supports quick language swap, tones, refinements, custom AI instruction prompt, Reading & Back-Translation mode, and `Replace (⌘↩)` / `Copy` / `Try again`, plus anti-orphan watchdog dismissal (`InlineOverlayDismissPolicy`).
- **Safe Accessibility Capture & Replacement (`InlineSelectionReplacer.swift`)**:
  - Reads selections via `kAXSelectedTextAttribute` and `AXSelectedTextMarkerRange` (Apple Mail / WebKit) without clobbering the clipboard, posts transient `org.nspasteboard.TransientType` replacements, guards password fields (`SecureInputGuard`), and restores prior clipboard items safely.
- **Per-App Tone Memory & Streaming Shimmer**:
  - Added `rememberTonePerApp` per `bundleIdentifier` and `AppleIntelligenceTextGlow` gradient shimmer during active AI generation (respecting Reduce Motion).

---

## [2.3.1] (26) — 2026-12-08

### Added & Changed
- **Symmetrical 50/50 Window Grid & Clean Header (`MenuBarPopoverView.swift`)**:
  - Dedicated `46pt` top utility header with `30×30` controls and Close (`✕`), mirrored language pill tracks around centered `36×36` swap (`⇄`), equal-width Tone and Refinement tracks, and symmetrical `36pt` bottom action toolbars.
- **Native 120Hz Zero-Jitter Corner & Edge Resize (`NativeWindowResizeGrip`, `TranslatorWindowSizer`)**:
  - Global-coordinate AppKit resizing (`CATransaction.setDisableActions(true)`) with double-click compact reset and dynamic auto-expansion for multi-line texts.
- **Smooth 120Hz Theme Crossfade & Zero-PII Diagnostics**:
  - Synchronized AppKit/SwiftUI Light, Dark, and Auto appearance transitions, structured `[Theme]`, `[Window/Resize]`, `[Translator]`, and `[Core/Sync]` logs with zero user text/keys, mixed-script (`EN + RU`) proportional language detection, and multi-line batch Apple Offline translation.

---

## [2.3.0] (25) — 2026-12-08

### Added
- **Multi-Provider AI Cascade (`Groq → Gemini → OpenRouter` + Backups + Apple Offline)** with escalating cooldowns (`60s → 120s → 300s`), HTTP 413 payload guards, and live API key verification.
- **Tones (`Живой / Обычный / Вежливый`) & AI Refinements (`Короче / Проще / Грамотнее`)** with safe rollback on failure.
- **Shared `MacRayCore` Ecosystem & KMLD MUSIC LAB Section**: CloudKit (`CKSyncEngine`), `SynchronizableKeychainStore`, `AppleAuthManager`, `EntitlementSyncBridge`, and ETag/304 cached GitHub Releases update checks.

---

## [2.2.1] (22) — 2026-11-28

### Fixed
- **2-Letter Russian Whitelist Punctuation Preservation (`TextTransformEngine.swift`)**: `ye,` → `ну,`, `lf,` → `да,`, `Ye` → `Ну`, `YE` → `НУ`.
- **Hardened `CGEventTap` Timeout Recovery (`EventTapService.swift`)** and Light Mode Liquid Glass contrast improvements.

---

## [2.2.0] — 2026-11-28

### Changed & Fixed
- High-contrast Light Mode Liquid Glass surfaces, 2-letter Russian whitelist auto-switch (`EN → RU`), and clean typing buffer reset on `Backspace` across word boundaries.

---

## [2.1.0 – 2.1.2] — 2026-11-28

### Added
- **1-Click In-App Self-Updater (`SelfUpdateInstaller.swift`)**, daily GitHub Releases check with native macOS notifications, and persistent Apple Development / `MacRay Local Sign` code signing in `Scripts/package_installer.sh` to preserve macOS TCC Accessibility permissions across updates.
