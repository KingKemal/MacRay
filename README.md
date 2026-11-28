# MacRay v2.2.1

![Platform: macOS Apple Silicon (arm64)](https://img.shields.io/badge/macOS-Apple%20Silicon%20(arm64)-000000?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)
![Telemetry: Zero](https://img.shields.io/badge/Telemetry-Zero-2ea44f)

**MacRay** — бесплатное, лёгкое open-source приложение для **macOS (Apple Silicon `arm64`)** без рекламы, подписок и телеметрии: умный переключатель раскладки клавиатуры и нативный двухколоночный переводчик в строке меню.

> **English Summary:** MacRay is a 100% free, zero-telemetry open-source macOS utility exclusively for Apple Silicon (`arm64`) combining reliable automatic keyboard layout switching (`CGEventTap` + Carbon `UCKeyTranslate`) with a clean, dynamically resizable Menu Bar two-column translator powered by Apple's free offline `Translation` framework plus optional Gemini or OpenAI-compatible AI providers (Groq, OpenRouter, Local Ollama).

---

## Возможности / Features

1. **Умное автопереключение раскладки (`RU ↔ EN` и любые системные раскладки)**
   - Динамический маппинг клавиш через Carbon `UCKeyTranslate` и `CGEventTap` (строгий FIFO `AsyncStream`, защита от рекурсии `0x4D435259`, точные UTF-16 Backspace `1.8 мс`, безопасное сохранение и восстановление буфера обмена `400 мс`).
   - Мгновенное автопереключение после пробела/Enter с защитой кода (`camelCase`, `snake_case`), URL, путей к файлам, смешанных слов (`привtn`) и автоматическим обходом полей паролей (`SecureEventInput` + `AXSecureTextField`).
   - Ручное исправление последнего слова или выделения (`⌥Space`, повторное нажатие откатывает слово и раскладку), исправление «залипшего Shift» (`ПРивет` → `Привет`), исправление знаков постфактум (`№` → `#`, `Э` → `"`), смена регистра (`⌃⌥C`), автопродолжение списков (`1. `, `- `, `* `), память раскладки по приложениям и локальный словарь исключений.

2. **Нативный двухколоночный переводчик в строке меню (`⌥T`)**
   - Привязан к иконке в Menu Bar через нативный `NSPopover` со стрелкой-указателем, плавной анимацией раскрытия/сворачивания, динамическим изменением размеров (`560…960 × 300…720`), режимом закрепления (`Pin`) поверх мессенджеров и переходом в настройки (`⚙` → `×`) внутри того же окна.
   - Быстрый выбор языков (`Auto`, `Русский`, `ไทย`, `English` + полный список языков macOS с флагами), круглая кнопка обмена языками (`⇄`) по центру разделителя, крупный читаемый вывод (`17–18 pt`, удобно для тайского `ไทย`), копирование, вставка в активное окно и отключаемая история переводов (по умолчанию выключена).
   - **Встроенная офлайн-проверка орфографии и всплывающие подсказки над словом (macOS `NSSpellChecker`)**: поле ввода переводчика автоматически подчёркивает опечатки и грамматику на русском, английском и других языках (100% бесплатно и локально). По левому клику на подчёркнутом слове прямо над ним появляется компактная панель с до 5 вариантами замены и кнопками «Запомнить слово» / «Пропустить», а контекстное меню правой кнопки мыши и автоисправление опечаток работают нативно (управляются тумблерами в *Настройки → Переводчик*).

3. **Гибкий выбор движка перевода с индикатором источника**
   - **Apple Offline (по умолчанию, 100% бесплатно и локально)** — встроенный фреймворк Apple `Translation` + `NLLanguageRecognizer`.
   - **OpenAI-совместимые провайдеры (опционально, бесплатно без карты)** — готовые пресеты **Groq** (`openai/gpt-oss-120b`), **OpenRouter** (`openrouter/free`), **Local Ollama** (`http://localhost:11434/v1`, `gemma3`, без API-ключа) или **Custom** (любой URL и модель) с кнопкой **«Проверить ключ»**.
   - **Google Gemini API (опционально)** — ключи `AIza…` и Vertex AI Express `AQ.…` с fallback моделей (`gemini-2.5-flash` → `gemini-2.5-flash-lite` → `gemini-2.0-flash`) и кнопкой **«Проверить ключ»**. (В зависимости от проекта Google Cloud, Google AI Studio может требовать привязку биллинга — тогда используйте бесплатные Apple Offline или Groq/OpenRouter).
   - Под каждым переводом отображается аккуратный бейдж источника (`Apple Offline`, `✦ Groq`, `✦ OpenRouter`, `✦ Local AI`, `✦ Gemini AI`). При отсутствии сети или ошибке API выполняется автоматический фоллбек на `Apple Offline` с краткой причиной (например, `Apple Offline · Gemini HTTP 402`).

4. **Обновления через GitHub Releases и приватный лог диагностики**
   - Ежедневная (отключаемая) и ручная проверка обновлений через GitHub Releases без скрытой перезаписи приложения.
   - Технический лог в `~/Library/Logs/MacRay/macray.log` (ротация до 1 МБ, никогда не пишет вводимый текст, переводы, буфер обмена, пароли и API-ключи) с кнопками **«Открыть лог ошибок»** и **«Скопировать отчёт об ошибке»**.

---

## Установка / Installation

1. Скачайте `MacRay.dmg` из раздела **Releases** (или соберите из исходников ниже).
2. Перетащите **`MacRay.app`** в папку **`Applications`** (Программы) и запустите.
3. Выдайте единственное разрешение — **Универсальный доступ (Accessibility)**:
   - *Системные настройки → Конфиденциальность и безопасность → Универсальный доступ → включите `MacRay`.*
   - MacRay **не запрашивает** доступ к микрофону, камере или распознаванию речи.

---

## Настройка AI-перевода (опционально) / AI Provider Setup

По умолчанию MacRay работает полностью офлайн через **Apple Offline Translation** (скачайте нужные языковые пакеты в *Системные настройки → Основные → Язык и регион → Языки перевода*).

Если нужен более естественный разговорный перевод в чатах:
1. Нажмите **`⚙`** в правом нижнем углу переводчика → вкладка **«Переводчик»**.
2. Вставьте ключ в блок **Google Gemini API** или выберите пресет в **OpenAI-совместимом провайдере** (**Groq**, **OpenRouter**, **Local Ollama** или **Custom**). Все ключи сохраняются только в локальном **macOS Keychain**.
3. Выберите режим маршрутизации: `Авто`, `Только Apple Offline`, `Google Gemini API` или `OpenAI-совместимый AI`.

---

## Сборка из исходников / Build from Source

Требуется Apple Silicon Mac (`arm64`) и Xcode с macOS SDK 26/27+:

```bash
# Run unit tests (arm64)
xcodebuild -project MacRay.xcodeproj -scheme MacRay -destination 'platform=macOS,arch=arm64' test

# Build Release (arm64)
xcodebuild -project MacRay.xcodeproj -scheme MacRay -configuration Release -destination 'platform=macOS,arch=arm64' clean build

# Package signed MacRay.app + MacRay.dmg into ~/Documents/MacRay/MacRay-Installer/
bash Scripts/package_installer.sh
```

> **Совет для локальной разработки:** если создать в *Связка ключей (Keychain Access)* локальный сертификат подписи кода с именем **`MacRay Local Sign`**, скрипт `package_installer.sh` автоматически подпишет сборку им — тогда macOS сохранит выданное разрешение «Универсальный доступ» между пересборками.

---

## Участие в разработке и обратная связь / Contributing & Contact

- Pull Requests и идеи приветствуются — см. [CONTRIBUTING.md](CONTRIBUTING.md) и [CHANGELOG.md](CHANGELOG.md).
- По вопросам, идеям и отчётам об ошибках: **kulievelnur1986@gmail.com** (или откройте Issue на GitHub, приложив отчёт из *Настройки → Основные → Скопировать отчёт об ошибке*).
- Лицензия: **MIT** ([LICENSE](LICENSE)).

## Поддержка проекта / Support

MacRay полностью бесплатен и открыт под лицензией MIT. Если приложение экономит вам время каждый день, реквизиты для добровольной поддержки (Kaspi / Crypto) находятся внутри раздела **Настройки → Поддержка**.
