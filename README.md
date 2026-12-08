# MacRay v2.3.1 (26)

![Version: v2.3.1 (26)](https://img.shields.io/badge/Version-2.3.1%20(26)-007AFF)
![Platform: macOS Apple Silicon (arm64)](https://img.shields.io/badge/macOS-Apple%20Silicon%20(arm64)-000000?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Core: MacRayCore](https://img.shields.io/badge/Core-MacRayCore-5E5CE6)
![Telemetry: Zero](https://img.shields.io/badge/Telemetry-Zero-2ea44f)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

**MacRay** — быстрое нативное open-source приложение для **macOS (Apple Silicon `arm64`)** от **KMLD MUSIC LAB** с нулевой телеметрией и **0% наценки на BYOK-токены**: умное управление раскладкой клавиатуры (`RU ↔ EN` и системные раскладки), динамический двухколоночный Liquid Glass переводчик в строке меню (`⌥T`) с плавностью **120 Гц** и каскадом ИИ-провайдеров, объединённый с **MacRay Mobile (iOS)** через общее кроссплатформенное ядро **`MacRayCore`**.

🌐 **Официальный сайт / Website:** [https://kingkemal.github.io/MacRay/](https://kingkemal.github.io/MacRay/) · 📋 **История изменений:** [CHANGELOG.md](CHANGELOG.md)

> **English Summary:** **MacRay v2.3.1 (26)** is a fast, zero-telemetry open-source macOS utility for **Apple Silicon (`arm64`)** by **KMLD MUSIC LAB**. It combines reliable automatic keyboard layout switching (`CGEventTap` + Carbon `UCKeyTranslate`) with a 120Hz Apple Liquid Glass Menu Bar translator (`⌥T`) featuring native zero-jitter corner/edge resizing, a clean top window header with Close (`✕`), live Light / Dark / Auto themes, tones & AI refinements, a 3-provider free/BYOK AI cascade (`Groq → Gemini → OpenRouter` + backups + Apple Offline fallback), and shared cross-platform `MacRayCore` sync with **MacRay Mobile (iOS)**.

---

## Возможности (RU)

### 1. Умное управление раскладкой (`RU ↔ EN` и любые системные раскладки)
- **Движок `CGEventTap` + Carbon `UCKeyTranslate`**: строгий FIFO `AsyncStream`, защита от рекурсии (`0x4D435259`), точные UTF-16 Backspace и безопасное сохранение/восстановление буфера обмена, устойчивое восстановление после таймаутов macOS.
- **Точное автопереключение**: исправляет слова после пробела/Enter (`ghbdtn` → `привет`), русские буквы на клавишах пунктуации (`,eltn` → `будет`, `[jhjij` → `хорошо`), 2-буквенные слова с сохранением пунктуации и регистра (`Ye` → `Ну`, `ye,` → `ну,`, `lf,` → `да,`, `YE` → `НУ`).
- **Защита кода и паролей**: не трогает `camelCase`, `snake_case`, URL, пути к файлам, короткие английские слова (`ok`, `in`, `on`, `git`, `api`) и автоматически отключается в полях паролей (`SecureEventInput` + `AXSecureTextField`).
- **Быстрые инструменты**: ручное исправление последнего слова или выделения (`⌥Space`, повторное нажатие откатывает замену и раскладку), смена регистра (`⌃⌥C`), исправление «залипшего Shift» (`ПРивет` → `Привет`), автопродолжение списков (`1. `, `- `, `* `), память раскладки по приложениям и личный словарь исключений.

### 2. Динамический Liquid Glass переводчик в строке меню (`⌥T`) — 120 Гц
- **Чистая верхняя шапка и симметричная сетка**: служебные кнопки `30×30` с шагом `6 pt` вынесены в отдельную `46 pt` шапку окна (переключатель темы, развернуть, закрепление `Pin`, настройки `⚙`, **кнопка закрытия `✕`**, опциональная история). Языковые капсулы выровнены строго по осям карточек с круглой кнопкой `⇄` по центру, а внизу расположены 4 симметричные кнопки (`Из буфера` / `Перевести` || `Копировать` / `Вставить ⌘↩`).
- **Плавный ресайз за угол и автоувеличение (120 Гц)**: нативный AppKit-ресайз за правый нижний угол и нижнюю кромку (`NativeWindowResizeGrip`) с `CATransaction.setDisableActions(true)` отслеживает курсор 1:1 без рывков (двойной клик сбрасывает к компактному размеру). `TranslatorWindowSizer` плавно расширяет окно под длинный многострочный текст (`720…1440 × 360…1000` в пределах экрана) и возвращает компактный вид при очистке.
- **Живые Светлая, Тёмная и Авто темы + 120 Гц ProMotion**: мгновенное переключение **Авто / Светлая / Тёмная** без залипания на старой теме сразу во всех окнах, Настройках, Мастере настройки и поле ввода `NSTextView`. Все переходы и нажатия построены на единой пружинной системе ProMotion 120 Гц.
- **Тоны, ИИ-доработки и орфография**:
  - Симметричные полосы тонов (**Живой / Обычный / Вежливый**) и доработок (**Короче / Проще / Грамотнее**) с безопасным откатом при сбое.
  - Встроенная офлайн-проверка орфографии (`NSSpellChecker`) со всплывающими подсказками над подчёркнутым словом по левому клику.
  - Голосовой ввод опирается на системную диктовку macOS — приложение **не запрашивает** доступ к микрофону и камере.

### 3. Каскад ИИ-провайдеров и офлайн-резерв (0% наценки BYOK)
- **Каскад 3 базовых провайдеров**: **`Groq → Google Gemini → OpenRouter`** с живой проверкой ключей, индивидуальными кулдаунами при ошибках/лимитах (`60 с → 120 с → 300 с`), защитой от превышения размера запроса (`HTTP 413`) и автоматическим переключением на следующий доступный движок.
- **Резервные и локальные движки**: **Mistral AI**, **OpenAI**, **DeepSeek**, **Local Ollama** (`http://localhost:11434/v1`, без API-ключа) или любой совместимый Custom endpoint. Все ключи хранятся исключительно в защищённом **Apple Keychain**.
- **Apple Offline Translation (автоматический резерв и режим по умолчанию)**: 100% локальный и бесплатный перевод на устройстве с поддержкой многострочного пакетного перевода длинных текстов и пропорциональным автоопределением смешанных языков (`EN + RU` переводятся на русский корректно). Под каждым переводом отображается прозрачный индикатор источника.

### 4. Общее ядро `MacRayCore`, экосистема macOS + iOS и подписка
- **Единый Swift-пакет `MacRayCore`** связывает **MacRay (macOS)** и **MacRay Mobile (iOS)**:
  - `CloudSyncEngine` (iCloud Private DB / `CKSyncEngine`) — бессерверная LWW-синхронизация личного словаря, истории переводов и пресетов тонов.
  - `SynchronizableKeychainStore` — безопасная синхронизация облачных BYOK-ключей через iCloud Keychain (локальная Ollama остаётся только на Mac).
  - `AppleAuthManager` и `EntitlementSyncBridge` — вход через **Sign in with Apple** и передача единого статуса подписки **MacRay Pro** между iOS (App Store / StoreKit 2) и macOS.
- **Прозрачная модель**: настольная версия **MacRay для macOS** распространяется бесплатно с открытым исходным кодом через GitHub Releases (`.dmg`) — офлайн-перевод и ваши BYOK-ключи работают свободно с **0% наценки**. В **MacRay Mobile (iOS)** базовый офлайн-перевод бесплатен, а подписка **MacRay Pro** в App Store открывает расширенные возможности iOS и синхронизирует статус Pro на Mac.

### 5. Раздел разработчика KMLD MUSIC LAB, обновления и диагностика
- В настройках (*Настройки → Поддержка / О разработчике*) доступна карточка студии **KMLD MUSIC LAB**, статус экосистемы и подписки, ссылки на проект и публичный трекер.
- **1-кликовый автообновлятель** через GitHub Releases с ETag/304 кэшированием, проверкой Bundle ID и сохранением прав Универсального доступа.
- **Приватный технический лог** (`~/Library/Logs/MacRay/macray.log`, ротация до 1 МБ): фиксирует только технические события и никогда не записывает пользовательский текст, переводы, буфер обмена, пароли или API-ключи.

---

## English Overview

### Key Highlights (`v2.3.1`, Build `26`)
- **Smart Keyboard Layout Switcher (`RU ↔ EN` & system layouts)**: Carbon `UCKeyTranslate` + `CGEventTap` with strict FIFO processing, punctuation-key Russian mapping (`,eltn` → `будет`), 2-letter punctuation preservation (`ye,` → `ну,`, `Ye` → `Ну`), manual fix (`⌥Space`), case toggle (`⌃⌥C`), per-app layout memory, code/URL exclusions, and automatic password-field bypass (`SecureEventInput` + `AXSecureTextField`).
- **120Hz Liquid Glass Menu Bar Translator (`⌥T`)**:
  - Dedicated `46pt` top utility header (`30×30` buttons, `6pt` spacing) with live **Theme**, **Expand**, **Pin**, **Settings (`⚙`)**, and **Close (`✕`)** buttons.
  - Native AppKit **120Hz zero-jitter corner & bottom-edge resizing** (`NativeWindowResizeGrip`, double-click to reset) plus automatic screen-bounded growth (`TranslatorWindowSizer`) for long multi-line texts.
  - Instant live **Auto / Light / Dark** appearance switching across all panels, Settings, Onboarding, and `NSTextView`.
  - Equal-width **Tone** (`Живой / Обычный / Вежливый`) and **Refinement** (`Короче / Проще / Грамотнее`) bars, native `NSSpellChecker` popovers, and macOS system dictation (zero microphone/camera permissions requested).
- **Multi-Provider AI Cascade & Offline Fallback (0% BYOK Markup)**:
  - Automatic cascade **`Groq → Google Gemini → OpenRouter`** with escalating cooldowns (`60s → 120s → 300s`), HTTP 413 payload guards, live key verification, backup providers (**Mistral**, **OpenAI**, **DeepSeek**, **Local Ollama**, Custom OpenAI-compatible), and automatic **Apple Offline Translation** fallback (including multi-line batch translation and mixed-script `EN + RU` language detection).
- **Shared `MacRayCore` Ecosystem (macOS + iOS)**:
  - Cross-platform Swift package syncing personal dictionary (LWW), history, tones (`CKSyncEngine`), cloud BYOK API keys (`SynchronizableKeychainStore`), Sign in with Apple (`AppleAuthManager`), and **MacRay Pro** subscription status (`EntitlementSyncBridge`) between macOS and **MacRay Mobile (iOS)**.
- **KMLD MUSIC LAB Developer Section & Privacy**:
  - Built-in **KMLD MUSIC LAB** developer card, 1-click GitHub Releases updater (ETag/304 cached), and zero-PII diagnostic logging (`~/Library/Logs/MacRay/macray.log`).

---

## Установка и настройка / Installation & AI Setup

1. Скачайте **`MacRay.dmg`** из раздела [GitHub Releases](https://github.com/KingKemal/MacRay/releases/latest) (или соберите из исходников ниже).
2. Перетащите **`MacRay.app`** в папку **`Applications`** (Программы) и запустите.
3. Выдайте единственное разрешение — **Универсальный доступ (Accessibility)**:
   - *Системные настройки → Конфиденциальность и безопасность → Универсальный доступ → включите `MacRay`.*
   - MacRay для macOS **не запрашивает** доступ к микрофону, камере или распознаванию речи.
4. **Офлайн или BYOK-каскад**:
   - По умолчанию перевод работает бесплатно и офлайн через **Apple Translation** (загрузите нужные языковые пакеты в *Системные настройки → Основные → Язык и регион → Языки перевода*).
   - Для ИИ-каскада, тонов и доработок нажмите **`⚙`** в верхней шапке окна → вкладка **«Переводчик»** → добавьте ключи **Groq**, **Google Gemini**, **OpenRouter** или резервных провайдеров (Mistral / OpenAI / DeepSeek / Local Ollama) и нажмите **«Проверить»**. Ключи сохраняются только в **Apple Keychain**.

---

## Сборка из исходников / Build from Source

Требуется **Apple Silicon Mac (`arm64`)** и Xcode с актуальным macOS SDK:

```bash
# Run unit tests (arm64)
xcodebuild -project MacRay.xcodeproj -scheme MacRay -destination 'platform=macOS,arch=arm64' test

# Build Release (arm64)
xcodebuild -project MacRay.xcodeproj -scheme MacRay -configuration Release -destination 'platform=macOS,arch=arm64' clean build

# Package signed MacRay.app + MacRay.dmg into MacRay-Installer/
bash Scripts/package_installer.sh
```

> **Совет для локальной разработки / Local signing tip:** если в *Связка ключей (Keychain Access)* присутствует сертификат **`Apple Development`** или локальный сертификат **`MacRay Local Sign`**, скрипт `Scripts/package_installer.sh` автоматически подпишет сборку с постоянным Designated Requirement — macOS сохранит выданное разрешение «Универсальный доступ» между пересборками и обновлениями.

---

## Обратная связь и ссылки / Links & Support

- 🌐 **Официальный сайт / Website:** [https://kingkemal.github.io/MacRay/](https://kingkemal.github.io/MacRay/)
- 🔒 **Политика конфиденциальности / Privacy Policy:** [privacy.html](https://kingkemal.github.io/MacRay/privacy.html)
- 📄 **Условия использования / Terms of Use:** [terms.html](https://kingkemal.github.io/MacRay/terms.html)
- 🐛 **Поддержка и баг-репорты / Issues:** [GitHub Issues](https://github.com/KingKemal/MacRay/issues) (приложите отчёт из *Настройки → Основные → Скопировать отчёт об ошибке*)
- 🎬 **Разработчик / Developer:** **KMLD MUSIC LAB** · [YouTube (@KMLDMusicLab)](https://www.youtube.com/@KMLDMusicLab)
- 📜 **Участие и лицензия / Contributing & License:** [CONTRIBUTING.md](CONTRIBUTING.md) · [CHANGELOG.md](CHANGELOG.md) · **MIT** ([LICENSE](LICENSE))
