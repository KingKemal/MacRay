/**
 * Auto-synchronized with docs/changelog.json (v2.4.0 build 49).
 * Single source of truth for the MacRay trilingual (RU / EN / TH) website changelog & download metadata.
 */
window.MACRAY_SITE_DATA = {
  "latestVersion": "2.4.0",
  "latestBuild": "49",
  "latestDate": "2026-12-21",
  "macOSDownloadURL": "https://github.com/KingKemal/MacRay/releases/download/v2.4.0/MacRay-v2.4.0.dmg",
  "releasesURL": "https://github.com/KingKemal/MacRay/releases",
  "releases": [
    {
      "version": "2.4.0",
      "build": "49",
      "date": "2026-12-21",
      "tags": ["macOS arm64", "Liquid Glass", "RU · EN · TH", "Design System"],
      "i18n": {
        "ru": {
          "badge": "Актуальный релиз",
          "title": "Единая дизайн-система кнопок, 6 вкладок настроек, мгновенные языки RU / EN / TH и очищенные шорткаты",
          "highlights": [
            "Мгновенное переключение языка интерфейса (Русский / English / ไทย / Системный) без перезапуска во всех окнах, меню строки состояния, онбординге, инлайн-панели и сообщениях ошибок API.",
            "Чёткий векторный шаблонный значок в строке меню macOS (NSImage isTemplate = true) без блёклой заливки — контрастно читается на светлом, тёмном и полупрозрачном меню-баре.",
            "Единая система кнопок Liquid Glass (Primary, Secondary, Destructive, Chip/Segmented, IconButton) и динамическая ширина окна настроек под 6 вкладок без обрезки подписей (...).",
            "Пересборка настроек на карточки SettingsCard без дублей: «Перевод и ИИ», «Раскладка», «Шорткаты» (5 чистых глобальных комбинаций с проверкой конфликтов macOS), «Система», «Логи и синк» и обновлённый раздел «Об авторе» (KMLD MUSIC LAB).",
            "Возврат к 3 выверенным тонам (Живой / Обычный / Вежливый) 1-в-1 с ядром MacRayCore и MacRay Mobile (с автоматической миграцией старых настроек) и чистые чипы доработки (Короче / Проще / Грамотнее).",
            "Оптимизация диагностики и обновлений: дебаунс логов Window/Resize autoSize, пропуск одиночных символов в ИИ-каскаде и локальный блок «Что нового» при лимитах GitHub API (HTTP 403/429)."
          ]
        },
        "en": {
          "badge": "Latest Release",
          "title": "Unified Button Design System, 6 Settings Tabs, Live EN / RU / TH Switching & Clean Shortcuts",
          "highlights": [
            "Instant live interface language switching (English / Русский / ไทย / System) across every window, status bar menu, setup wizard, inline bar, and API diagnostic hint without restarting.",
            "Crisp vector template macOS menu bar icon (NSImage isTemplate = true) with high contrast on light, dark, and translucent menu bars.",
            "Unified Liquid Glass button design system (Primary, Secondary, Destructive, Chip/Segmented, IconButton) and locale-aware dynamic width for all 6 Settings tabs with zero text truncation.",
            "Reorganized 6-tab SettingsCard layout with zero duplicate blocks: Translate & AI, Layout, Shortcuts (5 clean global shortcuts with macOS conflict detection), System, Logs & Sync, and a redesigned About tab (KMLD MUSIC LAB).",
            "Restored 3 core translation tones (Casual / Neutral / Polite) aligned 1:1 with MacRayCore and MacRay Mobile (with automatic migration of legacy values) alongside clean refinement chips (Shorter / Simpler / Smarter).",
            "Diagnostics & update resilience: debounced Window/Resize autoSize logging, single-character AI cascade bypass, and up-to-date embedded What's New fallback during GitHub API rate limits."
          ]
        },
        "th": {
          "badge": "เวอร์ชันล่าสุด",
          "title": "ระบบดีไซน์ปุ่มรูปแบบเดียว ตั้งค่า 6 หมวด สลับภาษา RU / EN / TH ทันที และคีย์ลัดชุดใหม่",
          "highlights": [
            "สลับภาษาของอินเทอร์เฟซ (ไทย / English / Русский / ตามระบบ) ได้ทันทีในทุกหน้าต่าง เมนูแถบสถานะ ตัวช่วยตั้งค่า และแถบอินไลน์โดยไม่ต้องเปิดแอปใหม่",
            "ไอคอนแถบเมนู macOS แบบเวกเตอร์ (NSImage isTemplate = true) คมชัดทั้งบนแถบเมนูพื้นสว่างและพื้นมืด",
            "ระบบปุ่ม Liquid Glass มาตรฐานเดียวทั้งแอป (Primary, Secondary, Destructive, Chip/Segmented, IconButton) พร้อมปรับความกว้างแท็บตั้งค่า 6 หมวดตามความยาวข้อความโดยไม่ถูกตัด",
            "จัดโครงสร้างหน้าตั้งค่าใหม่ด้วย SettingsCard 6 หมวดไร้ส่วนซ้ำซ้อน พร้อมแท็บคีย์ลัด 5 คำสั่งหลักที่ตรวจจับการชนกับระบบ macOS และหน้าเกี่ยวกับโฉมใหม่ (KMLD MUSIC LAB)",
            "ปรับโทนคำแปลเป็น 3 โทนมาตรฐาน (กันเอง / ปกติ / สุภาพ) ซิงค์ตรงกับ MacRayCore และ MacRay Mobile พร้อมปุ่มปรับแต่งคำแปลที่สะอาดตา",
            "ลดการบันทึกล็อกซ้ำของ Window/Resize autoSize ข้ามการส่งอักขระเดี่ยวเข้าลำดับ AI และแสดงรายการอัปเดตในเครื่องเสมอแม้ติดขีดจำกัด GitHub API"
          ]
        }
      }
    },
    {
      "version": "2.3.23",
      "build": "48",
      "date": "2026-12-15",
      "tags": ["Focus Policy", "Soft Light Theme", "Icons", "Auto Language"],
      "i18n": {
        "ru": {
          "badge": "Стабильность окон и тем",
          "title": "Фокус поповера и плавающей панели, мягкая светлая тема и защита языковых пар (сборки 46–48)",
          "highlights": [
            "Исправлено закрытие незакреплённого поповера и сброс окна Настроек при потере фокуса или переходе в другое приложение; закреплённое булавкой окно остаётся поверх без перехвата клавиатурного фокуса.",
            "Единая символика переводчика с двумя пузырями и знаком обмена (⇄), смягчённая светлая тема (#F2F4F9 / #FBFAFE без слепящего белого) и тёмная тема (#161822 / #1E1C26).",
            "Автоматическое переключение целевого языка при совпадении исходного и целевого языков в режиме Auto, защита моделей Gemini (gemini-2.5-flash-lite) от ошибок HTTP 404 и улучшенная обработка слова «ИИ» в раскладке.",
            "Добавлены панель быстрых команд (⌘K), 3-шаговый мастер первоначальной настройки и встроенный просмотр логов в приложении."
          ]
        },
        "en": {
          "badge": "Window Focus & Themes",
          "title": "Popover & Floating Panel Focus Policy, Softened Light Theme & Language Guards (builds 46–48)",
          "highlights": [
            "Fixed unpinned popover dismissal and Settings state reset when clicking into external apps, while pinned windows stay visible without stealing keyboard focus.",
            "Unified two-bubble (⇄) translator iconography, softened Light theme (#F2F4F9 / #FBFAFE with zero harsh white glare), and deep Dark theme (#161822 / #1E1C26).",
            "Bidirectional Auto target language flip when source matches target, Gemini model migration guard (gemini-2.5-flash-lite) preventing HTTP 404 errors, and improved short-token layout rules.",
            "Added Quick Commands popover (⌘K), 3-step first-launch Setup Wizard, and in-app diagnostic log viewer."
          ]
        },
        "th": {
          "badge": "โฟกัสหน้าต่างและธีม",
          "title": "ปรับปรุงการจัดการโฟกัสป๊อปโอเวอร์ ธีมสว่างนุ่มตา และระบบสลับคู่ภาษาอัตโนมัติ (บิลด์ 46–48)",
          "highlights": [
            "แก้ไขการปิดป๊อปโอเวอร์เมื่อคลิกไปยังแอปอื่นและรีเซ็ตหน้าตั้งค่าอัตโนมัติ ส่วนหน้าต่างที่ปักหมุดจะแสดงค้างไว้โดยไม่แย่งโฟกัสแป้นพิมพ์",
            "ไอคอนนักแปลภาษาแบบบอลลูนคู่ (⇄) พร้อมธีมสว่างโทนละมุน (#F2F4F9 / #FBFAFE) และธีมมืด (#161822 / #1E1C26)",
            "สลับภาษาปลายทางอัตโนมัติเมื่อภาษาต้นทางตรงกับปลายทางในโหมด Auto ป้องกัน HTTP 404 ของโมเดล Gemini และเพิ่มเมนูคำสั่งด่วน (⌘K) พร้อมตัวช่วยตั้งค่า 3 ขั้นตอน"
          ]
        }
      }
    },
    {
      "version": "2.3.20",
      "build": "45",
      "date": "2026-12-14",
      "tags": ["Apple Intelligence", "Inline Bar ⌥⇧T", "AX Replace"],
      "i18n": {
        "ru": {
          "badge": "Инлайн-панель и локальный ИИ",
          "title": "Apple Intelligence в каскаде, всплывающая инлайн-панель (⌥⇧T) и замена выделения на месте (сборки 27–45)",
          "highlights": [
            "Интеграция локального Apple Intelligence (FoundationModels) как бесплатного офлайн-уровня каскада до или после облачных ИИ с разбивкой длинных текстов по 1500 символов и сохранением абзацев.",
            "Всплывающая инлайн-панель Liquid Glass рядом с выделенным текстом (⌥⇧T) без перехвата фокуса: быстрый выбор языка, тона, доработки, своя ИИ-инструкция, режим чтения с обратным переводом и замена (⌘↩).",
            "Безопасный захват и подстановка выделения (InlineSelectionReplacer) с поддержкой Apple Mail / WebKit (AXSelectedTextMarkerRange), защитой полей паролей и сохранением буфера обмена.",
            "Память выбранного тона по приложениям (rememberTonePerApp) и переливающийся эффект AppleIntelligenceTextGlow при генерации перевода."
          ]
        },
        "en": {
          "badge": "Inline Bar & On-Device AI",
          "title": "On-Device Apple Intelligence Cascade, Floating Inline Bar (⌥⇧T) & In-Place Selection Replace (builds 27–45)",
          "highlights": [
            "Integrated on-device Apple Intelligence (FoundationModels) as a free local cascade tier before or after cloud AI, splitting long texts into paragraph-preserving ~1,500-char chunks.",
            "Added non-activating floating Liquid Glass inline selection bar (⌥⇧T) with instant language/tone/refinement switching, custom AI instructions, Reading & Back-Translation mode, and Replace (⌘↩).",
            "Built InlineSelectionReplacer supporting standard Accessibility ranges and Apple Mail / WebKit text markers while protecting password fields and preserving clipboard history.",
            "Added per-application tone memory (rememberTonePerApp) and AppleIntelligenceTextGlow streaming shimmer."
          ]
        },
        "th": {
          "badge": "แถบอินไลน์และ AI ในเครื่อง",
          "title": "รองรับ Apple Intelligence ในเครื่อง แถบแปลอินไลน์ (⌥⇧T) และแทนที่ข้อความทันที (บิลด์ 27–45)",
          "highlights": [
            "เชื่อมต่อ Apple Intelligence (FoundationModels) ในเครื่องเป็นระดับ AI ออฟไลน์ฟรีก่อนหรือหลังคลาวด์ พร้อมแบ่งข้อความยาวโดยคงย่อหน้าเดิม",
            "เพิ่มแถบอินไลน์ Liquid Glass ข้างข้อความที่เลือก (⌥⇧T) โดยไม่แย่งโฟกัส รองรับการเลือกโทน คำสั่งกำหนดเอง โหมดอ่านแปลย้อนกลับ และปุ่มแทนที่ (⌘↩)",
            "ระบบดึงและแทนที่ข้อความที่เลือกอย่างปลอดภัย รองรับ Apple Mail / WebKit ป้องกันช่องรหัสผ่าน และคืนค่าคลิปบอร์ดอัตโนมัติ",
            "จดจำโทนคำแปลแยกตามแอป (rememberTonePerApp) พร้อมเอฟเฟกต์แสง AppleIntelligenceTextGlow ขณะสตรีมคำแปล"
          ]
        }
      }
    },
    {
      "version": "2.3.1",
      "build": "26",
      "date": "2026-12-08",
      "tags": ["macOS", "Liquid Glass", "120Hz Resize"],
      "i18n": {
        "ru": {
          "badge": "Сетка и 120 Гц",
          "title": "Симметричная сетка главного окна, нативный 120 Гц ресайз за угол и приватная диагностика",
          "highlights": [
            "Верхняя шапка окна с кнопками 30×30, зеркальный языковой ряд с центральной кнопкой ⇄ и симметричные нижние панели действий высотой 36 pt.",
            "Нативный AppKit-ресайз за угол и нижнюю кромку на 120 Гц без рывков + автоподстройка высоты под длинные тексты.",
            "Структурированное приватное логирование [Theme], [Window/Resize], [Translator], [Core/Sync] без сохранения пользовательских текстов и ключей."
          ]
        },
        "en": {
          "badge": "120Hz Grid & Resize",
          "title": "Symmetrical Window Grid, Native 120Hz Corner Resize & Zero-PII Diagnostics",
          "highlights": [
            "Dedicated 46pt top utility header with uniform 30×30 controls, mirrored language pill tracks around centered ⇄ swap, and symmetrical 36pt bottom action bars.",
            "Native AppKit 120Hz corner and bottom-edge resizing with automatic growth for multi-line texts.",
            "Structured zero-PII diagnostic logging ([Theme], [Window/Resize], [Translator], [Core/Sync]) with never-logged user text or keys."
          ]
        },
        "th": {
          "badge": "กริดสมมาตร 120Hz",
          "title": "เลย์เอาต์หน้าต่างสมมาตร ปรับขนาดมุมหน้าต่าง 120Hz ลื่นไหล และล็อกวินิจฉัยแบบไม่เก็บข้อมูลส่วนตัว",
          "highlights": [
            "แถบเครื่องมือด้านบนขนาดปุ่ม 30×30 เท่ากัน แถบเลือกภาษาสมมาตรพร้อมปุ่มสลับ ⇄ กึ่งกลาง และแถบปุ่มด้านล่างสูง 36 pt",
            "ปรับขนาดหน้าต่างที่มุมและขอบล่างแบบเนทีฟ 120Hz ไร้การกระตุก พร้อมขยายอัตโนมัติตามความยาวข้อความ",
            "บันทึกล็อกเทคนิคแบบไม่เก็บข้อความผู้ใช้ คลิปบอร์ด หรือ API Key"
          ]
        }
      }
    },
    {
      "version": "2.3.0",
      "build": "25",
      "date": "2026-12-08",
      "tags": ["MacRayCore", "AI Cascade", "KMLD MUSIC LAB"],
      "i18n": {
        "ru": {
          "badge": "Экосистема и ИИ",
          "title": "Каскад 3 бесплатных ИИ, тоны и доработки, общее ядро MacRayCore",
          "highlights": [
            "Мульти-провайдерный каскад Groq → Google Gemini → OpenRouter + резервные Mistral, OpenAI, DeepSeek, Local Ollama и Apple Offline с эскалацией пауз (60 → 120 → 300 с).",
            "Общее кроссплатформенное ядро MacRayCore: синхронизация словаря (LWW), истории, тонов, iCloud Keychain и статуса подписки MacRay Pro между macOS и iOS."
          ]
        },
        "en": {
          "badge": "Ecosystem & AI Cascade",
          "title": "3-Provider Free AI Cascade, Tones & Refinements, Shared MacRayCore",
          "highlights": [
            "Multi-provider AI cascade (Groq → Google Gemini → OpenRouter + Mistral, OpenAI, DeepSeek, Local Ollama & Apple Offline) with escalating cooldowns (60 → 120 → 300s).",
            "Shared cross-platform MacRayCore engine syncing personal dictionary (LWW), history, tones, iCloud Keychain keys, and MacRay Pro entitlement between macOS and iOS."
          ]
        },
        "th": {
          "badge": "ระบบนิเวศและแคสเคด AI",
          "title": "ลำดับ AI ฟรี 3 ผู้ให้บริการ โทนคำแปล และแกนกลาง MacRayCore ร่วมกัน",
          "highlights": [
            "ลำดับผู้ให้บริการ AI อัตโนมัติ Groq → Google Gemini → OpenRouter พร้อมตัวสำรองและ Apple Offline",
            "แกนกลาง MacRayCore เชื่อมต่อพจนานุกรม ประวัติ โทน และคีย์ใน iCloud Keychain ระหว่าง macOS และ iOS"
          ]
        }
      }
    },
    {
      "version": "2.2.1",
      "build": "22",
      "date": "2026-11-28",
      "tags": ["Layout Engine", "CGEventTap"],
      "i18n": {
        "ru": {
          "badge": "Раскладка",
          "title": "Пунктуация коротких слов EN → RU и защита CGEventTap",
          "highlights": [
            "Сохранение пунктуации в коротких словах (ye, → ну,, lf, → да,, Ye → Ну) и автоматическое восстановление CGEventTap после системных таймаутов."
          ]
        },
        "en": {
          "badge": "Layout Engine",
          "title": "Short-Word Punctuation Preservation & Hardened CGEventTap Recovery",
          "highlights": [
            "Preserves trailing punctuation on 2-letter wrong-layout words (ye, → ну,, lf, → да,, Ye → Ну) and hardens CGEventTap timeout recovery."
          ]
        },
        "th": {
          "badge": "ระบบสลับแป้นพิมพ์",
          "title": "คงเครื่องหมายวรรคตอนในคำสั้นและเพิ่มความเสถียรของ CGEventTap",
          "highlights": [
            "รักษาเครื่องหมายวรรคตอนท้ายคำสั้นเมื่อสลับผังแป้นพิมพ์ (ye, → ну,) และกู้คืน CGEventTap อัตโนมัติเมื่อระบบหมดเวลา"
          ]
        }
      }
    }
  ]
};
