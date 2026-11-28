#!/usr/bin/env python3
"""
Generates both:
1. Resources/Localizable.xcstrings (Xcode String Catalog across 16 languages: EN, RU, TH + 13 more)
2. Sources/MacRayCore/Localization/LocalizedStringCatalog.swift
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STRINGS = {
    "app.name": {"en": "MacRay", "ru": "MacRay", "th": "MacRay"},
    "nav.general": {
        "en": "General & Updates", "ru": "Основные и обновления", "th": "ทั่วไปและการอัปเดต",
        "de": "Allgemein & Updates", "fr": "Général et mises à jour", "es": "General y actualizaciones",
        "zh-Hans": "通用与更新", "ja": "一般とアップデート", "kk": "Жалпы және жаңартулар",
        "uk": "Загальні та оновлення", "tr": "Genel ve Güncellemeler", "pt": "Geral e Atualizações",
        "it": "Generali e Aggiornamenti", "ko": "일반 및 업데이트", "pl": "Ogólne i aktualizacje", "ar": "عام والتحديثات",
    },
    "nav.switcher": {
        "en": "Layout Switcher", "ru": "Раскладка", "th": "สลับภาษาแป้นพิมพ์",
        "de": "Tastaturlayout", "fr": "Clavier", "es": "Teclado", "zh-Hans": "输入法切换",
        "ja": "レイアウト切替", "kk": "Пернетақта", "uk": "Розкладка", "tr": "Klavye",
        "pt": "Layout", "it": "Tastiera", "ko": "키보드 전환", "pl": "Układ klawiatury", "ar": "لوحة المفاتيح",
    },
    "nav.translator": {
        "en": "Translator & AI", "ru": "Переводчик и AI", "th": "ตัวแปลภาษาและ AI",
        "de": "Übersetzer & KI", "fr": "Traducteur et IA", "es": "Traductor e IA",
        "zh-Hans": "翻译与 AI", "ja": "翻訳と AI", "kk": "Аудармашы және AI",
        "uk": "Перекладач і AI", "tr": "Çevirmen ve AI", "pt": "Tradutor e IA",
        "it": "Traduttore e IA", "ko": "번역기 및 AI", "pl": "Tłumacz i AI", "ar": "المترجم والذكاء الاصطناعي",
    },
    "nav.apps": {
        "en": "Apps & Exceptions", "ru": "Приложения", "th": "แอปและข้อยกเว้น",
        "de": "Apps & Ausnahmen", "fr": "Apps", "es": "Apps", "zh-Hans": "应用与例外",
        "ja": "アプリ", "kk": "Қолданбалар", "uk": "Програми", "tr": "Uygulamalar",
        "pt": "Apps", "it": "App", "ko": "앱 및 예외", "pl": "Aplikacje", "ar": "التطبيقات",
    },
    "nav.dictionary": {
        "en": "Dictionary", "ru": "Словарь", "th": "พจนานุกรม",
        "de": "Wörterbuch", "fr": "Dictionnaire", "es": "Diccionario", "zh-Hans": "词典",
        "ja": "辞書", "kk": "Сөздік", "uk": "Словник", "tr": "Sözlük",
        "pt": "Dicionário", "it": "Dizionario", "ko": "사전", "pl": "Słownik", "ar": "القاموس",
    },
    "nav.support": {
        "en": "Support & Feedback", "ru": "Поддержать и связь", "th": "สนับสนุนและติดต่อ",
        "de": "Unterstützen & Kontakt", "fr": "Soutien et contact", "es": "Apoyo y contacto",
        "zh-Hans": "支持与反馈", "ja": "支援と連絡", "kk": "Қолдау және байланыс",
        "uk": "Підтримка та звʼязок", "tr": "Destek ve İletişim", "pt": "Apoio e Contato",
        "it": "Supporto e Contatti", "ko": "후원 및 문의", "pl": "Wsparcie i kontakt", "ar": "الدعم والتواصل",
    },

    # Menu Bar Status & Actions
    "menubar.status.active": {"en": "MacRay Active", "ru": "MacRay активен", "th": "MacRay ทำงานอยู่"},
    "menubar.status.paused": {"en": "MacRay Paused", "ru": "MacRay на паузе", "th": "MacRay หยุดชั่วคราว"},
    "menubar.status.secure": {"en": "Paused in Password Field", "ru": "Пауза в поле пароля", "th": "หยุดชั่วคราวในช่องรหัสผ่าน"},
    "menubar.status.noAccess": {"en": "Accessibility Required", "ru": "Нужен Универсальный доступ", "th": "ต้องเปิดสิทธิ์การช่วยการเข้าถึง"},
    "menubar.accessibilityWarning": {
        "en": "Auto-switch and paste need Accessibility access. If you updated MacRay, re-toggle it in System Settings.",
        "ru": "Автопереключение и вставка требуют «Универсальный доступ». После обновления приложения переключите галочку в Системных настройках.",
        "th": "การสลับภาษาอัตโนมัติและวางข้อความต้องใช้สิทธิ์การช่วยการเข้าถึงใน System Settings",
    },
    "menubar.recheckAccess": {"en": "Re-check / Grant Access", "ru": "Проверить / Выдать доступ", "th": "ตรวจสอบ / อนุญาตสิทธิ์"},
    "menubar.action.openSettingsShort": {"en": "Settings", "ru": "Настройки", "th": "ตั้งค่า"},
    "menubar.action.quit": {"en": "Quit MacRay", "ru": "Завершить MacRay", "th": "ออกจาก MacRay"},

    # Switcher Modes
    "mode.liveAutoSwitch": {"en": "Smart Auto-Switch (Default, KeyRay-style)", "ru": "Умное автопереключение (по умолчанию)", "th": "สลับภาษาอัตโนมัติอัจฉริยะ (ค่าเริ่มต้น)"},
    "mode.safeOnDemand": {"en": "Manual Hotkey Only (Safe Mode)", "ru": "Только по горячей клавише (Безопасный режим)", "th": "สลับด้วยปุ่มลัดเท่านั้น (โหมดปลอดภัย)"},

    # Translation Routing Modes
    "routing.auto": {"en": "Auto (AI if configured, else Apple Offline)", "ru": "Авто (AI если задан, иначе Apple Offline)", "th": "อัตโนมัติ (ใช้ AI หากตั้งค่าไว้ มิฉะนั้นใช้ Apple ออฟไลน์)"},
    "routing.appleOffline": {"en": "Apple Offline Only (100% Local)", "ru": "Только Apple Offline (100% локально)", "th": "Apple ออฟไลน์เท่านั้น (ทำงานในเครื่อง 100%)"},
    "routing.gemini": {"en": "Google Gemini API (2.5 Flash)", "ru": "Google Gemini API (2.5 Flash)", "th": "Google Gemini API (2.5 Flash)"},
    "routing.openAICompatible": {"en": "Custom OpenAI-Compatible AI", "ru": "OpenAI-совместимый AI (Groq / OpenRouter / Ollama)", "th": "AI ที่รองรับ OpenAI (Groq / OpenRouter / Ollama)"},

    # Translator UI
    "translator.pin": {"en": "Pin Popover Open", "ru": "Закрепить окно поверх чатов", "th": "ปักหมุดหน้าต่างค้างไว้"},
    "translator.swap": {"en": "Swap Languages", "ru": "Поменять языки местами", "th": "สลับภาษา"},
    "translator.placeholder": {"en": "Enter text to translate…", "ru": "Введите текст для перевода…", "th": "พิมพ์ข้อความที่ต้องการแปล…"},
    "translator.outputPlaceholder": {"en": "Translation will appear here…", "ru": "Перевод появится здесь…", "th": "คำแปลจะแสดงที่นี่…"},
    "translator.pasteClipboard": {"en": "Paste from Clipboard", "ru": "Вставить из буфера", "th": "วางจากคลิปบอร์ด"},
    "translator.clear": {"en": "Clear", "ru": "Очистить", "th": "ล้าง"},
    "translator.translateNow": {"en": "Translate", "ru": "Перевести", "th": "แปล"},
    "translator.translating": {"en": "Translating…", "ru": "Перевожу…", "th": "กำลังแปล…"},
    "translator.pasteIntoApp": {"en": "Insert", "ru": "Вставить", "th": "วางลงแอป"},
    "translator.history": {"en": "Translation History", "ru": "История переводов", "th": "ประวัติการแปล"},
    "translator.clearHistory": {"en": "Clear History", "ru": "Очистить историю", "th": "ล้างประวัติ"},
    "translator.historyEmpty": {"en": "No translations recorded yet.", "ru": "История переводов пока пуста.", "th": "ยังไม่มีประวัติการแปล"},
    "translator.openQuick": {"en": "Open Translator", "ru": "Открыть переводчик", "th": "เปิดหน้าต่างแปลภาษา"},
    "translator.status.needsPack": {
        "en": "Download the free Apple offline language pack in System Settings → General → Language & Region → Translation Languages.",
        "ru": "Загрузите бесплатный офлайн-пакет Apple в Системных настройках → Основные → Язык и регион → Языки перевода.",
        "th": "ดาวน์โหลดชุดภาษาออฟไลน์ฟรีของ Apple ได้ที่ System Settings → General → Language & Region → Translation Languages",
    },
    "translator.status.unsupportedPair": {
        "en": "This language pair is not supported by built-in macOS offline translation.",
        "ru": "Эта языковая пара не поддерживается встроенным офлайн-переводом macOS.",
        "th": "คู่ภาษานี้ยังไม่รองรับการแปลออฟไลน์ในตัวของ macOS",
    },

    # Updates via GitHub Releases
    "update.sectionTitle": {"en": "Updates (GitHub Releases)", "ru": "Обновления (GitHub Releases)", "th": "การอัปเดต (GitHub Releases)"},
    "update.currentVersion": {"en": "Installed version", "ru": "Текущая версия", "th": "เวอร์ชันที่ติดตั้ง"},
    "update.checkNow": {"en": "Check", "ru": "Проверить", "th": "ตรวจสอบ"},
    "update.installNow": {"en": "Update Now", "ru": "Обновить сейчас", "th": "อัปเดตทันที"},
    "update.checking": {"en": "Checking GitHub Releases…", "ru": "Проверяю GitHub Releases…", "th": "กำลังตรวจสอบอัปเดต…"},
    "update.availablePrefix": {"en": "Update available:", "ru": "Доступно обновление:", "th": "มีเวอร์ชันใหม่:"},
    "update.openRelease": {"en": "GitHub", "ru": "GitHub", "th": "GitHub"},
    "update.downloadToDownloads": {"en": "Download to Downloads", "ru": "Скачать в Загрузки", "th": "ดาวน์โหลดไปที่ Downloads"},

    # Local Diagnostics & Error Log
    "diagnostics.sectionTitle": {"en": "Diagnostics & Error Log", "ru": "Диагностика и лог ошибок", "th": "การวินิจฉัยและบันทึกข้อผิดพลาด"},
    "diagnostics.desc": {
        "en": "Stores non-sensitive technical events locally in ~/Library/Logs/MacRay/macray.log (max 1 MB). Never records typed text, translated messages, clipboard contents, passwords, or API keys.",
        "ru": "Сохраняет только технические события локально в ~/Library/Logs/MacRay/macray.log (до 1 МБ). Никогда не записывает вводимый текст, переводы, буфер обмена, пароли и API-ключи.",
        "th": "บันทึกเฉพาะเหตุการณ์ทางเทคนิคในเครื่องที่ ~/Library/Logs/MacRay/macray.log (สูงสุด 1 MB) โดยไม่เก็บข้อความที่พิมพ์ คำแปล คลิปบอร์ด รหัสผ่าน หรือคีย์ API",
    },
    "diagnostics.openLog": {"en": "Open Error Log", "ru": "Открыть лог ошибок", "th": "เปิดบันทึกข้อผิดพลาด"},
    "diagnostics.copyReport": {"en": "Copy Error Report", "ru": "Скопировать отчёт об ошибке", "th": "คัดลอกรายงานข้อผิดพลาด"},

    # Settings Controls & Mandatory Helper Descriptions
    "setting.master.title": {"en": "Enable MacRay Engine", "ru": "Включить движок MacRay", "th": "เปิดใช้งาน MacRay"},
    "setting.master.desc": {
        "en": "Turns global keyboard layout switching and hotkeys on or off. Password fields are always bypassed automatically; nothing is ever written to disk.",
        "ru": "Включает или приостанавливает автопереключение раскладки и горячие клавиши. Поля паролей всегда игнорируются автоматически; нажатия клавиш никогда не сохраняются на диск.",
        "th": "เปิดหรือปิดการสลับภาษาอัตโนมัติและปุ่มลัด ช่องรหัสผ่านจะถูกข้ามโดยอัตโนมัติเสมอ",
    },
    "setting.language.title": {"en": "Interface Language", "ru": "Язык интерфейса", "th": "ภาษาของอินเทอร์เฟซ"},
    "setting.language.desc": {
        "en": "Choose the MacRay UI language explicitly or follow your macOS system language automatically.",
        "ru": "Выберите язык интерфейса MacRay вручную или оставьте автоматическое определение по языку macOS.",
        "th": "เลือกภาษาของแอป MacRay หรือใช้ภาษาตามระบบ macOS อัตโนมัติ",
    },
    "setting.launchAtLogin.title": {"en": "Launch at Login", "ru": "Запускать при входе в систему", "th": "เปิดแอปเมื่อเข้าสู่ระบบ"},
    "setting.launchAtLogin.desc": {
        "en": "Automatically start MacRay in the menu bar when you sign in to macOS.",
        "ru": "Автоматически запускает MacRay в строке меню при входе в macOS.",
        "th": "เปิด MacRay ในแถบเมนูอัตโนมัติเมื่อเข้าสู่ระบบ macOS",
    },
    "setting.menuBadge.title": {"en": "Show Active Layout Badge in Menu Bar", "ru": "Показывать раскладку в строке меню", "th": "แสดงสัญลักษณ์ภาษาในแถบเมนู"},
    "setting.menuBadge.desc": {
        "en": "Displays a two-letter indicator (EN / RU / TH) next to the MacRay icon in the Menu Bar.",
        "ru": "Показывает двухбуквенный индикатор текущей раскладки (EN / RU / TH) рядом с иконкой MacRay.",
        "th": "แสดงตัวอักษรย่อภาษา (EN / RU / TH) ข้างไอคอน MacRay บนแถบเมนู",
    },
    "setting.hapticFeedback.title": {"en": "Haptic Feedback (Force Touch)", "ru": "Тактильный отклик (Force Touch)", "th": "การสั่นตอบสนอง (Force Touch)"},
    "setting.hapticFeedback.desc": {
        "en": "Provides crisp Force Touch trackpad micro-vibrations when switching languages, swapping text, copying, or applying spellcheck suggestions.",
        "ru": "Лёгкий тактильный отклик трекпада Force Touch при переключении языков, обмене текста, копировании, вставке и выборе подсказок орфографии.",
        "th": "สั่นเบาๆ บนแทร็กแพด Force Touch เมื่อสลับภาษา คัดลอก วาง หรือเลือกคำแก้ไข",
    },
    "setting.autoUpdate.title": {"en": "Check for Updates Daily", "ru": "Проверять обновления раз в день", "th": "ตรวจสอบอัปเดตวันละครั้ง"},
    "setting.autoUpdate.desc": {
        "en": "Checks GitHub Releases once every 24 hours and sends a native macOS notification when a new version is available. You decide when to click Update Now.",
        "ru": "Проверяет GitHub Releases раз в 24 часа и присылает системное уведомление macOS при выходе новой версии. Вы сами решаете, когда нажать «Обновить сейчас».",
        "th": "ตรวจสอบ GitHub Releases ทุก 24 ชั่วโมงและแจ้งเตือนบน macOS เมื่อมีเวอร์ชันใหม่ โดยคุณเป็นผู้ตัดสินใจกดอัปเดตเอง",
    },
    "setting.backup.title": {"en": "Settings & Dictionary Backup", "ru": "Резервная копия настроек и словаря", "th": "สำรองข้อมูลการตั้งค่าและพจนานุกรม"},
    "setting.backup.desc": {
        "en": "Export or restore all settings, app rules, and custom dictionary words as a local JSON file.",
        "ru": "Экспорт и импорт всех настроек, правил приложений и словаря исключений в локальный JSON-файл.",
        "th": "ส่งออกหรือนำเข้าการตั้งค่า กฎแอป และพจนานุกรมเป็นไฟล์ JSON ในเครื่อง",
    },

    # Switcher settings
    "setting.switcherMode.title": {"en": "Layout Switching Mode", "ru": "Режим переключения раскладки", "th": "โหมดสลับภาษาแป้นพิมพ์"},
    "setting.switcherMode.desc": {
        "en": "Smart Auto-Switch (Default) detects mistyped Russian/English words automatically on Space/Return using native system dictionary while protecting code and URLs. Safe Mode converts only when you press the hotkey.",
        "ru": "«Умное автопереключение» (по умолчанию) мгновенно исправляет слова не в той раскладке после пробела/Enter с опорой на системный словарь, не ломая код и ссылки. «Безопасный режим» срабатывает только по хоткею.",
        "th": "โหมดอัจฉริยะสลับภาษาอัตโนมัติเมื่อกด Space/Enter โดยปกป้องโค้ดและ URL ส่วนโหมดปลอดภัยจะสลับเฉพาะเมื่อกดปุ่มลัด",
    },
    "setting.primaryLang.title": {"en": "Primary Layout Language", "ru": "Основная раскладка", "th": "ภาษาแป้นพิมพ์หลัก"},
    "setting.primaryLang.desc": {
        "en": "First keyboard layout used for dynamic Carbon UCKeyTranslate mapping.",
        "ru": "Первый язык раскладки для динамического двустороннего маппинга через Carbon UCKeyTranslate.",
        "th": "ภาษาแป้นพิมพ์แรกสำหรับการแปลงปุ่มกดแบบไดนามิก",
    },
    "setting.secondaryLang.title": {"en": "Secondary Layout Language", "ru": "Вторая раскладка", "th": "ภาษาแป้นพิมพ์รอง"},
    "setting.secondaryLang.desc": {
        "en": "Second keyboard layout paired with your primary layout when converting mistyped words.",
        "ru": "Второй язык раскладки в паре с основным для исправления слов, набранных в неверной раскладке.",
        "th": "ภาษาแป้นพิมพ์ที่สองสำหรับสลับคู่กับภาษาหลัก",
    },
    "setting.protectCode.title": {"en": "Protect Code Identifiers & Anglicisms", "ru": "Защищать код, ссылки и англицизмы", "th": "ปกป้องโค้ดและ URL"},
    "setting.protectCode.desc": {
        "en": "Prevents auto-switching from touching camelCase, snake_case, URLs, paths, tech keywords, or partial mixed words like 'привtn'.",
        "ru": "Не позволяет автопереключению ломать camelCase, snake_case, URL, пути к файлам, технические термины и смешанные слова вроде «привtn».",
        "th": "ป้องกันไม่ให้สลับภาษาอัตโนมัติทับตัวแปรโค้ด URL หรือคำผสม",
    },
    "setting.perAppMemory.title": {"en": "Remember Layout Per Application", "ru": "Запоминать раскладку для каждого приложения", "th": "จดจำภาษาแยกตามแอป"},
    "setting.perAppMemory.desc": {
        "en": "Saves your last active keyboard layout per app (e.g., EN in Terminal, RU in Telegram) and restores it when switching windows.",
        "ru": "Запоминает последнюю выбранную раскладку отдельно для каждого приложения и автоматически восстанавливает её при переключении окон.",
        "th": "จดจำภาษาแป้นพิมพ์ล่าสุดของแต่ละแอปและสลับให้อัตโนมัติเมื่อเปลี่ยนหน้าต่าง",
    },

    # Hotkeys & Micro-Fixes
    "setting.hotkey.convert.title": {"en": "Convert Last Word / Selection", "ru": "Исправить последнее слово / выделение", "th": "แปลงคำล่าสุดหรือข้อความที่เลือก"},
    "setting.hotkey.convert.desc": {
        "en": "Converts the last typed word or selected text to the paired layout; pressing again reverts cleanly.",
        "ru": "Переводит последнее слово или выделенный текст в парную раскладку; повторное нажатие возвращает исходный вариант.",
        "th": "แปลงคำล่าสุดหรือข้อความที่เลือกเป็นอีกภาษา กดอีกครั้งเพื่อย้อนกลับ",
    },
    "setting.hotkey.symbolFix.title": {"en": "Post-Factum Symbol Fix", "ru": "Исправление знака препинания", "th": "แก้เครื่องหมายวรรคตอนผิดภาษา"},
    "setting.hotkey.symbolFix.desc": {
        "en": "Replaces a mistyped layout punctuation mark before the cursor (№ → #, Э → \", б → ,).",
        "ru": "Заменяет ошибочно набранный знак препинания перед курсором (№ → #, Э → \", б → ,) без смены раскладки.",
        "th": "แทนที่เครื่องหมายวรรคตอนที่พิมพ์ผิดภาษาก่อนเคอร์เซอร์",
    },
    "setting.hotkey.caseCycle.title": {"en": "Case Cycler (lower → UPPER → Title)", "ru": "Смена регистра выделенного текста", "th": "สลับตัวพิมพ์เล็ก-ใหญ่"},
    "setting.hotkey.caseCycle.desc": {
        "en": "Cycles selected text through lowercase, UPPERCASE, and Title Case while preserving your clipboard.",
        "ru": "Последовательно меняет регистр выделенного текста (строчные → ПРОПИСНЫЕ → Заглавные), сохраняя буфер обмена.",
        "th": "สลับรูปแบบตัวพิมพ์เล็ก ตัวพิมพ์ใหญ่ และขึ้นต้นตัวใหญ่โดยไม่ทับคลิปบอร์ด",
    },
    "setting.hotkey.quickAdd.title": {"en": "Quick Add Word to Dictionary", "ru": "Быстро добавить слово в словарь", "th": "เพิ่มคำลงพจนานุกรมอย่างรวดเร็ว"},
    "setting.hotkey.quickAdd.desc": {
        "en": "Adds the last word to your local exceptions dictionary so Auto-Switch will never alter it.",
        "ru": "Мгновенно добавляет последнее слово в локальный словарь исключений.",
        "th": "เพิ่มคำล่าสุดลงพจนานุกรมข้อยกเว้นเพื่อไม่ให้สลับภาษาอัตโนมัติ",
    },
    "setting.hotkey.translate.title": {"en": "Open Quick Translator Hotkey", "ru": "Открыть быстрый переводчик", "th": "ปุ่มลัดเปิดหน้าต่างแปลภาษา"},
    "setting.hotkey.translate.desc": {
        "en": "Opens the anchored Menu Bar two-column translator anywhere on macOS (default Option + T).",
        "ru": "Открывает двухколоночный переводчик в строке меню из любого приложения (по умолчанию Option + T).",
        "th": "เปิดหน้าต่างแปลภาษาแบบสองคอลัมน์ได้จากทุกแอป (ค่าเริ่มต้น Option + T)",
    },
    "setting.stickyShift.title": {"en": "Sticky Shift Correction", "ru": "Исправление залипшего Shift", "th": "แก้ไข Shift ค้าง"},
    "setting.stickyShift.desc": {
        "en": "Fixes accidental double capitals at the start of a word (ПРивет → Привет, THis → This) while preserving acronyms like API or USA.",
        "ru": "Исправляет случайные две заглавные буквы в начале слова (ПРивет → Привет, THis → This), не трогая аббревиатуры вроде API и macOS.",
        "th": "แก้ไขตัวพิมพ์ใหญ่ซ้อนสองตัวที่ต้นคำโดยไม่กระทบคำย่อ",
    },
    "setting.postFactum.title": {"en": "Enable Post-Factum Symbol Fix", "ru": "Включить исправление знаков постфактум", "th": "เปิดการแก้เครื่องหมายวรรคตอน"},
    "setting.postFactum.desc": {
        "en": "Allows fixing a single mistyped layout punctuation mark right before the cursor (№ → #, Э → \", б → ,).",
        "ru": "Позволяет горячей клавише исправлять ошибочные знаки препинания (№ → #, Э → \", б → ,).",
        "th": "อนุญาตให้ใช้ปุ่มลัดแก้เครื่องหมายวรรคตอนที่พิมพ์ผิดภาษา",
    },
    "setting.caseCycler.title": {"en": "Enable Case Cycler", "ru": "Включить смену регистра", "th": "เปิดการสลับตัวพิมพ์"},
    "setting.caseCycler.desc": {
        "en": "Allows cycling selected text between lowercase, UPPERCASE, and Title Case.",
        "ru": "Включает циклическую смену регистра выделенного текста для кириллицы и латиницы.",
        "th": "เปิดใช้งานการสลับตัวพิมพ์เล็ก-ใหญ่ของข้อความที่เลือก",
    },
    "setting.listContinuation.title": {"en": "List Auto-Continuation on Return", "ru": "Автопродолжение списков по Enter", "th": "สร้างรายการต่ออัตโนมัติเมื่อกด Enter"},
    "setting.listContinuation.desc": {
        "en": "Pressing Return on lines starting with '1. ', '- ', or '* ' inserts the next list item automatically.",
        "ru": "Нажатие Enter в списках «1. », «- » или «* » автоматически добавляет следующий пункт; Enter на пустом пункте завершает список.",
        "th": "กด Enter ในรายการ 1. / - / * เพื่อสร้างหัวข้อถัดไปอัตโนมัติ",
    },

    # Translator & Multi-Provider AI Settings
    "setting.routingMode.title": {"en": "Translation Engine Routing", "ru": "Режим выбора движка перевода", "th": "โหมดเลือกเครื่องมือแปลภาษา"},
    "setting.routingMode.desc": {
        "en": "Choose Apple Offline (100% local & free), Gemini AI, an OpenAI-compatible provider (Groq/OpenRouter/Ollama), or Auto with silent fallback to Apple Offline.",
        "ru": "Выберите Apple Offline (100% локально и бесплатно), Gemini AI, OpenAI-совместимый провайдер (Groq/OpenRouter/Ollama) или «Авто» с тихим фоллбеком на Apple Offline.",
        "th": "เลือกใช้ Apple ออฟไลน์ฟรี, Gemini AI, OpenAI-compatible (Groq/OpenRouter/Ollama) หรือโหมดอัตโนมัติที่สลับกลับ Apple ออฟไลน์เมื่อออฟไลน์",
    },
    "setting.transSource.title": {"en": "Default Source Language", "ru": "Исходный язык по умолчанию", "th": "ภาษาต้นทางเริ่มต้น"},
    "setting.transSource.desc": {
        "en": "Leave on Auto to detect Russian, Thai, English, and other languages automatically offline.",
        "ru": "Оставьте Auto для автоматического офлайн-определения русского, тайского, английского и других языков.",
        "th": "ตั้งเป็น Auto เพื่อตรวจจับภาษารัสเซีย ไทย อังกฤษ และภาษาอื่นอัตโนมัติ",
    },
    "setting.transTarget.title": {"en": "Default Target Language", "ru": "Целевой язык по умолчанию", "th": "ภาษาปลายทางเริ่มต้น"},
    "setting.transTarget.desc": {
        "en": "Default language on the right side of the two-column translator (e.g. Thai ไทย, Russian, or English).",
        "ru": "Язык перевода в правой колонке переводчика по умолчанию (например, тайский ไทย, русский или английский).",
        "th": "ภาษาปลายทางเริ่มต้นในคอลัมน์ขวาของตัวแปลภาษา",
    },
    "setting.translatorAutoGrab.title": {"en": "Auto-Grab Selected Text on Option + T", "ru": "Подхватывать выделенный текст по Option + T", "th": "ดึงข้อความที่เลือกอัตโนมัติเมื่อกด Option + T"},
    "setting.translatorAutoGrab.desc": {
        "en": "Copies any currently selected text into the translator when opening via hotkey and restores your original clipboard afterward.",
        "ru": "При открытии переводчика горячей клавишей автоматически подставляет выделенный текст и возвращает прежнее содержимое буфера обмена.",
        "th": "ดึงข้อความที่เลือกเข้าตัวแปลอัตโนมัติและคืนค่าคลิปบอร์ดเดิม",
    },
    "setting.translatorSpellCheck.title": {
        "en": "Underline Misspellings & Suggest Fixes",
        "ru": "Подчёркивать ошибки и предлагать замены",
        "th": "ขีดเส้นใต้คำผิดและแนะนำคำแก้ไข",
    },
    "setting.translatorSpellCheck.desc": {
        "en": "Highlights spelling and grammar errors in the translator input and opens clickable suggestions above any clicked word. Runs 100% locally and free via built-in macOS dictionaries.",
        "ru": "Подчёркивает опечатки и грамматику в поле ввода переводчика и показывает всплывающие варианты замены над словом по клику. Работает на 100% локально и бесплатно через встроенные словари macOS.",
        "th": "ขีดเส้นใต้คำสะกดผิดในช่องพิมพ์และแสดงคำแนะนำเมื่อคลิก ทำงานแบบออฟไลน์และฟรี 100% ผ่านพจนานุกรมในตัวของ macOS",
    },
    "setting.translatorAutoCorrect.title": {
        "en": "Auto-Correct Typos",
        "ru": "Автоисправление опечаток",
        "th": "แก้คำผิดอัตโนมัติ",
    },
    "setting.translatorAutoCorrect.desc": {
        "en": "Automatically corrects obvious typos as you type inside the translator using free built-in macOS offline dictionaries (never affects other apps).",
        "ru": "Автоматически исправляет явные опечатки во время ввода в переводчике с помощью бесплатных встроенных офлайн-словарей macOS (не затрагивает другие приложения).",
        "th": "แก้ไขคำพิมพ์ผิดที่ชัดเจนโดยอัตโนมัติขณะพิมพ์ในตัวแปลภาษาด้วยพจนานุกรมออฟไลน์ฟรีของ macOS",
    },
    "setting.historyEnabled.title": {"en": "Translation History", "ru": "История переводов", "th": "ประวัติการแปล"},
    "setting.historyEnabled.desc": {
        "en": "Off by default for maximum minimalism. When enabled, keeps the last 10 translations locally and shows a compact clock button in the translator.",
        "ru": "Выключено по умолчанию ради минимализма. При включении сохраняет последние 10 переводов локально и добавляет компактную кнопку часов в переводчик.",
        "th": "ปิดไว้เป็นค่าเริ่มต้นเพื่อความเรียบง่าย เมื่อเปิดจะเก็บคำแปลล่าสุด 10 รายการในเครื่องและแสดงปุ่มนาฬิกาในหน้าต่างแปล",
    },
    "setting.geminiKey.sectionTitle": {"en": "Optional Google Gemini API Key", "ru": "Опциональный Google Gemini API Key", "th": "Google Gemini API Key (ไม่บังคับ)"},
    "setting.geminiKey.statusActive": {"en": "Gemini 2.5 Flash active (Key stored in macOS Keychain)", "ru": "Gemini 2.5 Flash активен (ключ в macOS Keychain)", "th": "เปิดใช้งาน Gemini 2.5 Flash แล้ว (เก็บใน Keychain)"},
    "setting.geminiKey.statusInactive": {"en": "Not configured — using 100% free Apple Offline Translation", "ru": "Не задан — используется бесплатный офлайн Apple Translation", "th": "ยังไม่ได้ตั้งค่า — ใช้ Apple Translation ออฟไลน์ฟรี 100%"},
    "setting.geminiKey.placeholder": {"en": "Paste AIza… or AQ.… API key (optional)", "ru": "Вставьте ключ AIza… или AQ.… (необязательно)", "th": "วางคีย์ AIza… หรือ AQ.… (ไม่บังคับ)"},
    "setting.geminiKey.save": {"en": "Save to Keychain", "ru": "Сохранить в Keychain", "th": "บันทึกใน Keychain"},
    "setting.testKey": {"en": "Test Key", "ru": "Проверить ключ", "th": "ทดสอบคีย์"},
    "setting.geminiKey.desc": {
        "en": "Optional. Depending on your Google Cloud project, Google AI Studio may require billing (Payment required). Built-in Apple Offline and Groq / OpenRouter presets work free without a credit card.",
        "ru": "Опционально. В зависимости от проекта Google Cloud, Google AI Studio может требовать привязку биллинга (Payment required). Встроенный Apple Offline и пресеты Groq / OpenRouter работают бесплатно без банковской карты.",
        "th": "ไม่บังคับ ทั้งนี้ Google AI Studio อาจต้องเปิดการเรียกเก็บเงินตามโปรเจกต์ Google Cloud ส่วน Apple ออฟไลน์ในตัว และพรีเซ็ต Groq / OpenRouter ใช้งานฟรีโดยไม่ต้องใช้บัตรเครดิต",
    },
    "setting.openai.sectionTitle": {"en": "Optional OpenAI-Compatible AI Provider", "ru": "Опциональный OpenAI-совместимый AI-провайдер", "th": "ผู้ให้บริการ AI แบบ OpenAI-Compatible (ไม่บังคับ)"},
    "setting.openai.presetTitle": {"en": "Provider Preset", "ru": "Пресет провайдера", "th": "พรีเซ็ตผู้ให้บริการ"},
    "setting.openai.presetDesc": {
        "en": "Free without a credit card: Groq (openai/gpt-oss-120b) or OpenRouter (openrouter/free), plus Local Ollama (gemma3, no key required) or any custom OpenAI-compatible endpoint.",
        "ru": "Бесплатно без карты: Groq (openai/gpt-oss-120b) и OpenRouter (openrouter/free), а также локальная Ollama (gemma3, без ключа) или любой свой OpenAI-совместимый эндпоинт.",
        "th": "ใช้งานฟรีไม่ต้องใช้บัตรเครดิต: Groq (openai/gpt-oss-120b) หรือ OpenRouter (openrouter/free), Local Ollama (gemma3 ไม่ต้องใช้คีย์) หรือเซิร์ฟเวอร์ของคุณเอง",
    },

    # Onboarding (2 Steps — Accessibility Only)
    "onboarding.step1.title": {"en": "Welcome to MacRay v2.1.2", "ru": "Добро пожаловать в MacRay v2.1.2", "th": "ยินดีต้อนรับสู่ MacRay v2.1.2"},
    "onboarding.step1.subtitle": {
        "en": "100% free, open-source keyboard layout switcher and native Menu Bar two-column translator for Apple Silicon.",
        "ru": "Бесплатный переключатель раскладки и нативный двухколоночный переводчик в строке меню для Apple Silicon без телеметрии.",
        "th": "ตัวสลับภาษาแป้นพิมพ์และตัวแปลสองคอลัมน์บนแถบเมนูฟรี 100% สำหรับ Apple Silicon",
    },
    "onboarding.step2.title": {"en": "One Permission: Accessibility", "ru": "Одно разрешение: Универсальный доступ", "th": "สิทธิ์เดียวที่ต้องใช้: การช่วยการเข้าถึง"},
    "onboarding.step2.subtitle": {
        "en": "MacRay needs ONLY Accessibility access for keyboard switching and pasting translations. No microphone, no camera, no telemetry.",
        "ru": "MacRay запрашивает ТОЛЬКО «Универсальный доступ» для автопереключения раскладки и вставки переводов. Без микрофона, камеры и телеметрии.",
        "th": "MacRay ต้องการเพียงสิทธิ์การช่วยการเข้าถึงเท่านั้น ไม่มีไมโครโฟน ไม่มีกล้อง และไม่มีการเก็บข้อมูล",
    },
    "onboarding.perm.accessibility": {"en": "Accessibility (Keyboard Switching & Paste)", "ru": "Универсальный доступ (Раскладка и вставка)", "th": "การช่วยการเข้าถึง (สลับภาษาและวางข้อความ)"},
    "onboarding.perm.openSettings": {"en": "Open System Settings", "ru": "Открыть Системные настройки", "th": "เปิด System Settings"},
    "onboarding.perm.granted": {"en": "Granted ✓", "ru": "Разрешено ✓", "th": "อนุญาตแล้ว ✓"},
    "onboarding.perm.needed": {"en": "Required", "ru": "Требуется", "th": "จำเป็น"},
    "onboarding.button.back": {"en": "Back", "ru": "Назад", "th": "ย้อนกลับ"},
    "onboarding.button.next": {"en": "Continue", "ru": "Далее", "th": "ถัดไป"},
    "onboarding.button.finish": {"en": "Start Using MacRay", "ru": "Начать работу с MacRay", "th": "เริ่มใช้งาน MacRay"},

    # Donation & Feedback (No phone/IIN/IBAN)
    "donation.title": {"en": "Support the Developer", "ru": "Поддержать разработчика", "th": "สนับสนุนผู้พัฒนา"},
    "donation.developer": {"en": "Author", "ru": "Автор", "th": "ผู้พัฒนา"},
    "donation.kaspiCard": {"en": "Kaspi Card", "ru": "Карта Kaspi", "th": "บัตร Kaspi"},
    "donation.cryptoSection": {"en": "Crypto Donations", "ru": "Поддержка в криптовалюте", "th": "สนับสนุนด้วยคริปโต"},
    "donation.feedbackTitle": {"en": "Feedback & Bug Reports", "ru": "Обратная связь и отчёты об ошибках", "th": "ข้อเสนอแนะและแจ้งปัญหา"},
    "donation.feedbackDesc": {
        "en": "Found a bug or have an idea for MacRay? Email the developer directly (you can attach a copied diagnostic log from General → Diagnostics).",
        "ru": "Нашли ошибку или есть идея для MacRay? Напишите напрямую разработчику (можно приложить скопированный лог из раздела «Основные → Диагностика»).",
        "th": "พบข้อผิดพลาดหรือมีไอเดียสำหรับ MacRay? ส่งอีเมลถึงผู้พัฒนาได้โดยตรงพร้อมแนบรายงานการวินิจฉัย",
    },
    "donation.writeEmail": {"en": "Email Developer / Send Log", "ru": "Написать разработчику / Отправить лог", "th": "ส่งอีเมลถึงผู้พัฒนา / ส่งบันทึก"},
    "donation.copy": {"en": "Copy", "ru": "Копировать", "th": "คัดลอก"},
    "donation.copied": {"en": "Copied ✓", "ru": "Скопировано ✓", "th": "คัดลอกแล้ว ✓"},
    "donation.copiedShort": {"en": "Copied", "ru": "Готово", "th": "คัดลอกแล้ว"},

    # Common
    "common.add": {"en": "Add", "ru": "Добавить", "th": "เพิ่ม"},
    "common.remove": {"en": "Remove", "ru": "Удалить", "th": "ลบ"},
    "common.export": {"en": "Export JSON", "ru": "Экспорт JSON", "th": "ส่งออก JSON"},
    "common.import": {"en": "Import JSON", "ru": "Импорт JSON", "th": "นำเข้า JSON"},
}

ALL_LANGS = ["en", "ru", "th", "de", "fr", "es", "zh-Hans", "ja", "kk", "uk", "tr", "pt", "it", "ko", "pl", "ar"]

xcstrings = {
    "sourceLanguage": "en",
    "version": "1.0",
    "strings": {},
}

for key, translations in sorted(STRINGS.items()):
    localizations = {}
    en_val = translations["en"]
    for lang in ALL_LANGS:
        val = translations.get(lang, en_val)
        localizations[lang] = {
            "stringUnit": {
                "state": "translated" if lang in translations else "needs_review",
                "value": val,
            }
        }
    xcstrings["strings"][key] = {
        "extractionState": "manual",
        "localizations": localizations,
    }

os.makedirs(f"{ROOT}/Resources", exist_ok=True)
with open(f"{ROOT}/Resources/Localizable.xcstrings", "w", encoding="utf-8") as f:
    json.dump(xcstrings, f, ensure_ascii=False, indent=2)

def swift_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")

lines = [
    "import Foundation",
    "",
    "/// Compiled localization fallback table synchronized with `Resources/Localizable.xcstrings`.",
    "public enum LocalizedStringCatalog {",
    "    public static let allKeys: Set<String> = Set(table.keys)",
    "",
    "    public static func lookup(key: String, languageCode: String) -> String? {",
    "        guard let entry = table[key] else { return nil }",
    "        return entry[languageCode] ?? entry[\"en\"]",
    "    }",
    "",
    "    public static func hasTranslation(key: String, languageCode: String) -> Bool {",
    "        guard let entry = table[key] else { return false }",
    "        guard let value = entry[languageCode] else { return false }",
    "        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty",
    "    }",
    "",
    "    private static let table: [String: [String: String]] = [",
]

for key, translations in sorted(STRINGS.items()):
    pairs = ", ".join(
        f'"{lang}": "{swift_escape(val)}"'
        for lang, val in sorted(translations.items())
    )
    lines.append(f'        "{swift_escape(key)}": [{pairs}],')

lines.append("    ]")
lines.append("}")
lines.append("")

os.makedirs(f"{ROOT}/Sources/MacRayCore/Localization", exist_ok=True)
with open(f"{ROOT}/Sources/MacRayCore/Localization/LocalizedStringCatalog.swift", "w", encoding="utf-8") as f:
    f.write("\n".join(lines))

print(f"Generated {len(STRINGS)} clean v2.1.2 localization keys across {len(ALL_LANGS)} languages (100% EN/RU/TH).")
