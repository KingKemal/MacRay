# MacRay v2.4.2 (51)

![Version: v2.4.2 (51)](https://img.shields.io/badge/Version-2.4.2%20(51)-007AFF)
![Platform: macOS Apple Silicon (arm64)](https://img.shields.io/badge/macOS-Apple%20Silicon%20(arm64)-000000?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Core: MacRayCore](https://img.shields.io/badge/Core-MacRayCore-5E5CE6)
![Languages: RU · EN · TH](https://img.shields.io/badge/UI-RU%20%C2%B7%20EN%20%C2%B7%20TH-0d9488)
![Telemetry: Zero](https://img.shields.io/badge/Telemetry-Zero-2ea44f)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

**MacRay** — быстрое нативное open-source приложение для **macOS (Apple Silicon `arm64`)** от **KMLD MUSIC LAB** с нулевой телеметрией и **0% наценки на BYOK-токены**: локальное автопереключение раскладки клавиатуры (`RU ↔ EN` и системные раскладки), динамический двухколоночный Liquid Glass переводчик в строке меню (`⌥T`), всплывающая инлайн-панель у выделения (`⌥⇧T`) и каскад ИИ-провайдеров с поддержкой **Apple Intelligence** и **Apple Offline**, объединённые с **MacRay Mobile (iOS)** через общее ядро **`MacRayCore`**.

🌐 **Официальный сайт / Website (RU · EN):** [https://kingkemal.github.io/MacRay/](https://kingkemal.github.io/MacRay/) · 📦 **Скачать / Download:** [MacRay-v2.4.2.dmg](https://github.com/KingKemal/MacRay/releases/latest) · 📋 **Changelog:** [CHANGELOG.md](CHANGELOG.md)

> **English Summary:** **MacRay v2.4.2 (51)** is a fast, zero-telemetry open-source macOS utility for **Apple Silicon (`arm64`)** by **KMLD MUSIC LAB**. It combines on-device keyboard layout auto-switching (`CGEventTap` + Carbon `UCKeyTranslate`) with a 120Hz Liquid Glass Menu Bar translator (`⌥T`), a non-activating floating inline selection bar (`⌥⇧T`), instant live `EN / RU / TH` localization, softened Light (`#F2F4F9`) & Dark (`#161822`) themes, 3 calibrated tones & 3 AI refinements, an automatic AI cascade (`Groq → Gemini → OpenRouter` + on-device **Apple Intelligence** + backups + **Apple Offline**), and shared `MacRayCore` sync with **MacRay Mobile (iOS)**.

---

## Возможности (RU)

### 1. Переводчик Liquid Glass (`⌥T`) и инлайн-панель у выделения (`⌥⇧T`)
- **Двухколоночное окно 120 Гц (`⌥T`)**: чистая верхняя шапка с кнопками `30×30` (команды `⌘K`, карточка чтения, история, тема, разворот `⌘⇧F`, закрепление `📌`, настройки `⚙`, закрытие `✕`), зеркальный ряд языков с кнопкой `⇄` по центру и нативный 120 Гц ресайз за угол/край без рывков.
- **Всплывающая инлайн-панель (`⌥⇧T`)**: открывается прямо у выделенного текста (включая Apple Mail и WebKit через `AXSelectedTextMarkerRange`) без потери фокуса, поддерживает выбор языка, тона, доработки, свободную ИИ-инструкцию, карточку чтения с обратным переводом и мгновенную подстановку (`⌘↩`) с сохранением буфера обмена.
- **3 тона и 3 ИИ-доработки**: тоны **Живой / Обычный / Вежливый** (с памятью тона по `bundleIdentifier` активного приложения) и чистые чипы доработки **Короче / Проще / Грамотнее**.
- **Живые языки и темы**: мгновенное переключение интерфейса **Русский / English / ไทย / Системный** без перезапуска, смягчённая светлая (`#F2F4F9` / `#FBFAFE`) и тёмная (`#161822` / `#1E1C26`) темы, чёткий векторный шаблонный значок в строке меню macOS.

### 2. Каскад ИИ-провайдеров, Apple Intelligence и Apple Offline (0% наценки BYOK)
- **Облачный каскад**: **`Groq → Google Gemini → OpenRouter`** + резервные **Mistral AI**, **ChatGPT (OpenAI)**, **DeepSeek** и локальная **Ollama** (`http://localhost:11434/v1`) с проверкой ключей, кулдаунами (`60 → 120 → 300 с`) и хранением ключей строго в **macOS Keychain**.
- **Локальный ИИ и офлайн-резерв**: поддержка **Apple Intelligence** (`FoundationModels`) на устройстве до или после облачного каскада и 100% локальный системный перевод **Apple Offline Translation**.

### 3. Умное автопереключение раскладки и чистые шорткаты
- **Локальный движок `CGEventTap` + `UCKeyTranslate`**: исправляет `ghbdtn → привет`, `,eltn → будет`, 2-буквенные слова с пунктуацией (`Ye → Ну`, `ye, → ну,`), защищает код, URL, активный ввод IME и поля паролей (`SecureEventInput` + `AXSecureTextField`).
- **5 чистых глобальных шорткатов** (вкладка *Настройки → Шорткаты* с проверкой дублей и конфликтов macOS):
  - `⌥T` — открыть/закрыть окно переводчика;
  - `⌥⇧T` — инлайн-панель перевода, доработок, чтения и замены у выделения;
  - `⌥Space` — исправить/откатить раскладку последнего слова или выделения;
  - `⌃⌥C` — переключить регистр выделенного текста;
  - `⌃⌥D` — быстро добавить слово в словарь исключений.

### 4. Общее ядро `MacRayCore` (macOS + iOS) и 6 разделов настроек
- **6 чистых вкладок на `SettingsCard`**: *Перевод и ИИ*, *Раскладка*, *Шорткаты*, *Система*, *Логи и синк*, *Об авторе* (**KMLD MUSIC LAB**).
- **Синхронизация `MacRayCore`**: словарь (LWW), история, пресеты тонов (`CKSyncEngine`), облачные ключи (`SynchronizableKeychainStore`) и единый статус подписки **MacRay Pro** между **MacRay (macOS)** и **MacRay Mobile (iOS)**.

---

## English Overview (`v2.4.2`, Build `51`)

- **120Hz Liquid Glass Translator (`⌥T`) & Floating Inline Bar (`⌥⇧T`)**: non-activating inline selection popup with WebKit/Apple Mail Accessibility text-marker support, safe transient clipboard replacement (`⌘↩`), Reading & Back-Translation mode, custom AI instructions, and smooth 120Hz corner/edge window resizing.
- **Unified Design System & Instant `EN / RU / TH` UI**: 5 unified button styles (`Primary`, `Secondary`, `Destructive`, `Chip / Segmented`, `IconButton`), crisp vector template status bar icon, softened Light & Dark themes, and 6 non-duplicated `SettingsCard` tabs with dynamic locale-aware width.
- **3 Tones, 3 Refinements & Multi-Tier AI Cascade**: *Casual / Neutral / Polite* tones (with per-app tone memory) and *Shorter / Simpler / Smarter* refinements powered by `Groq → Gemini → OpenRouter`, on-device **Apple Intelligence**, local **Ollama**, and automatic **Apple Offline Translation** fallback — with **0% BYOK token markup**.
- **Privacy-First Layout Auto-Switcher**: on-device `CGEventTap` + `UCKeyTranslate` engine with IME & password-field protection and 5 streamlined global shortcuts (`⌥T`, `⌥⇧T`, `⌥Space`, `⌃⌥C`, `⌃⌥D`).

---

## Установка / Installation

1. Скачайте **`MacRay-v2.4.2.dmg`** из раздела [GitHub Releases](https://github.com/KingKemal/MacRay/releases/latest).
2. Перетащите **`MacRay.app`** в папку **`Applications`** (Программы) и запустите.
3. Выдайте разрешение **Универсальный доступ (Accessibility)** в *Системные настройки → Конфиденциальность и безопасность → Универсальный доступ* (микрофон и камера на macOS **не запрашиваются**).
4. Начните работать сразу с **Apple Offline / Apple Intelligence** или подключите бесплатные BYOK-ключи (**Groq**, **Google Gemini**, **OpenRouter**) в *Настройки → Перевод и ИИ*.

---

## Сборка из исходников / Build from Source

> Версия 2.4.2 собрана из MacRaySuite. Здесь сохранены исходники предыдущей версии. Для установки используйте [MacRay-v2.4.2.dmg](https://github.com/KingKemal/MacRay/releases/download/v2.4.2/MacRay-v2.4.2.dmg).
>
> The 2.4.2 binary comes from MacRaySuite. These legacy build instructions and source files correspond to the previous release.

Требуется **Apple Silicon Mac (`arm64`)** и Xcode:

```bash
# Run unit tests (arm64)
xcodebuild test -project MacRay.xcodeproj -scheme MacRay -destination "platform=macOS,arch=arm64"

# Build Release (arm64)
xcodebuild build -project MacRay.xcodeproj -scheme MacRay -configuration Release -destination "platform=macOS,arch=arm64"

# Package the legacy signed DMG into MacRay-Installer/ (does not overwrite /Applications/MacRay.app)
bash Scripts/package_installer.sh
```

---

## Ссылки / Links & Support

- 🌐 **Официальный сайт / Website (RU · EN):** [https://kingkemal.github.io/MacRay/](https://kingkemal.github.io/MacRay/)
- 🔒 **Privacy Policy (RU · EN):** [https://kingkemal.github.io/MacRay/privacy.html](https://kingkemal.github.io/MacRay/privacy.html)
- 📄 **Terms of Use (RU · EN):** [https://kingkemal.github.io/MacRay/terms.html](https://kingkemal.github.io/MacRay/terms.html)
- 🐛 **Поддержка / Issues:** [GitHub Issues](https://github.com/KingKemal/MacRay/issues)
- 🎬 **Студия / Studio:** **KMLD MUSIC LAB** · [YouTube (@KMLDMusicLab)](https://www.youtube.com/@KMLDMusicLab)
- 📜 **Лицензия / License:** [CHANGELOG.md](CHANGELOG.md) · **MIT** ([LICENSE](LICENSE))
