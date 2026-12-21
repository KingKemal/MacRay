import Foundation

/// Central configuration and embedded trilingual release changelog source-of-truth for MacRay.
/// Ensures `What's New` in Settings always reflects the installed version/build even when GitHub API is rate-limited.
public enum AppUpdateConfig {
    public static let githubOwner: String = "KingKemal"
    public static let githubRepo: String = "MacRay"
    public static let fallbackVersion: String = "2.4.0"
    public static let fallbackBuild: String = "49"

    public static let currentVersion: String = (
        Bundle.main.bundleIdentifier == "com.kingkemal.macray"
            ? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            : nil
    ) ?? fallbackVersion

    public static let currentBuild: String = (
        Bundle.main.bundleIdentifier == "com.kingkemal.macray"
            ? Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
            : nil
    ) ?? fallbackBuild

    public static var latestReleaseAPIURL: URL {
        URL(string: "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest")!
    }

    public static var releasesPageURL: URL {
        URL(string: "https://github.com/\(githubOwner)/\(githubRepo)/releases")!
    }

    public static var repositoryURL: URL {
        URL(string: "https://github.com/\(githubOwner)/\(githubRepo)")!
    }

    public static var releaseTagName: String {
        "v\(currentVersion)"
    }

    public static var releaseDMGAssetName: String {
        "MacRay-v\(currentVersion).dmg"
    }

    public static var releaseDMGDownloadURL: URL {
        URL(string: "https://github.com/\(githubOwner)/\(githubRepo)/releases/download/\(releaseTagName)/\(releaseDMGAssetName)")!
    }

    /// Embedded localized `What's New` summary for the installed release (`v2.4.0 (49)`), matching `CHANGELOG.md` and `docs/changelog.json`.
    public static func localizedCurrentReleaseNotes(languageCode: String) -> String {
        let code = MacRayLocalizer.normalizeUILanguageCode(languageCode)
        switch code {
        case "ru":
            return """
            • Мгновенное переключение языка интерфейса (RU / EN / TH и Системный) без перезапуска во всех окнах, меню и инлайн-панели.
            • Чёткий векторный значок в строке меню macOS (isTemplate) с высокой читаемостью на светлом и тёмном меню-баре.
            • Единая дизайн-система кнопок Liquid Glass (Primary, Secondary, Destructive, Chip/Segmented, IconButton) и динамическая ширина 6 вкладок настроек без обрезки текста.
            • Новая структура настроек на карточках SettingsCard: «Перевод и ИИ», «Раскладка», «Шорткаты» (5 чистых комбинаций с проверкой конфликтов macOS), «Система», «Логи и синк» и обновлённый раздел «Об авторе» (KMLD MUSIC LAB).
            • 3 выверенных тона перевода (Живой / Обычный / Вежливый) с авто-миграцией старых настроек и чистыми чипами доработки (Короче / Проще / Грамотнее).
            • Устранён спам Window/Resize autoSize в логах, добавлен пропуск одиночных символов в ИИ-каскаде и защита блока «Что нового» при лимитах GitHub API.
            """
        case "th":
            return """
            • สลับภาษาของอินเทอร์เฟซ (RU / EN / TH และตามระบบ) ได้ทันทีในทุกหน้าต่าง เมนู และแถบอินไลน์โดยไม่ต้องรีสตาร์ทแอป
            • ไอคอนแถบเมนู macOS แบบเวกเตอร์ (isTemplate) คมชัดทั้งบนพื้นสว่างและพื้นมืด
            • ระบบปุ่ม Liquid Glass รูปแบบเดียวทั้งแอป (Primary, Secondary, Destructive, Chip/Segmented, IconButton) พร้อมปรับความกว้างแท็บตั้งค่า 6 หมวดอัตโนมัติโดยไม่ตัดข้อความ
            • จัดระเบียบหน้าตั้งค่าใหม่ด้วย SettingsCard 6 หมวดหมู่ พร้อมแท็บคีย์ลัด 5 คำสั่งหลักที่ตรวจจับการชนกับระบบ macOS และหน้า «เกี่ยวกับ» โฉมใหม่ (KMLD MUSIC LAB)
            • ปรับโทนคำแปลเป็น 3 รูปแบบมาตรฐาน (กันเอง / ปกติ / สุภาพ) ซิงค์ตรงกับ MacRayCore และล้างไอคอนส่วนเกินข้างปุ่มปรับแต่งคำแปล
            • ลดการบันทึกซ้ำของ Window/Resize autoSize ข้ามการส่งอักขระเดี่ยวไปยังลำดับ AI และแสดงบันทึกการเปลี่ยนแปลงในเครื่องเสมอแม้ติดขีดจำกัด GitHub API
            """
        default:
            return """
            • Instant live UI language switching (EN / RU / TH & System) across all windows, menus, onboarding, and the inline bar without restart.
            • High-contrast vector template menu bar icon (isTemplate) rendering crisply on both light and dark macOS menu bars.
            • Unified Liquid Glass button design system (Primary, Secondary, Destructive, Chip/Segmented, IconButton) and locale-aware dynamic width for all 6 Settings tabs with zero truncation.
            • Reorganized 6-tab SettingsCard architecture: Translate & AI, Layout, Shortcuts (5 clean non-overlapping global shortcuts with macOS conflict detection), System, Logs & Sync, and redesigned About (KMLD MUSIC LAB).
            • Streamlined 3 core translation tones (Casual / Neutral / Polite) aligned 1:1 with MacRayCore (with automatic migration of legacy values) and clean refinement chips (Shorter / Simpler / Smarter).
            • Debounced Window/Resize autoSize logging, single-character AI cascade bypass, and resilient local What's New fallback during GitHub API rate limits.
            """
        }
    }

    public static func localFallbackReleaseInfo(
        forVersion version: String = currentVersion,
        languageCode: String = "en"
    ) -> ReleaseInfo {
        ReleaseInfo(
            versionString: version,
            title: "MacRay v\(version) (\(currentBuild))",
            releaseNotes: localizedCurrentReleaseNotes(languageCode: languageCode),
            releasePageURL: releasesPageURL,
            downloadableAssetURL: releaseDMGDownloadURL,
            downloadableAssetName: releaseDMGAssetName
        )
    }
}
