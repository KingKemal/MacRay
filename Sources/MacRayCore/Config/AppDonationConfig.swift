import Foundation

public struct CryptoDonationAddress: Identifiable, Hashable, Sendable {
    public let id: String
    public let networkLabel: String
    public let address: String

    public init(id: String, networkLabel: String, address: String) {
        self.id = id
        self.networkLabel = networkLabel
        self.address = address
    }
}

/// Centralized public studio configuration for the "About Developer & Feedback" section.
/// Strictly omits all personal emails, phone numbers, cards, IBANs, and personal wallet addresses.
public struct AppDonationConfig: Sendable {
    public static let developerNickname: String = "KMLD MUSIC LAB"
    public static let developerName: String = "KMLD MUSIC LAB"
    public static let kaspiCardNumber: String = ""

    public static let usdtTrc20Address: String = ""
    public static let evmAddress: String = ""
    public static let tonAddress: String = ""
    public static let btcAddress: String = ""

    public static let feedbackEmail: String = ""
    public static var feedbackSubject: String {
        "MacRay v\(AppUpdateConfig.currentVersion) — feedback"
    }

    public static var projectWebsiteURL: URL {
        URL(string: "https://kingkemal.github.io/MacRay/")!
    }

    public static var issuesURL: URL {
        URL(string: "https://github.com/\(AppUpdateConfig.githubOwner)/\(AppUpdateConfig.githubRepo)/issues")!
    }

    public static var cryptoAddresses: [CryptoDonationAddress] {
        []
    }

    public static var feedbackMailtoURL: URL? {
        issuesURL
    }

    public static func thankYouMessage(for languageCode: String) -> String {
        if languageCode.hasPrefix("ru") {
            return "MacRay — проект студии KMLD MUSIC LAB для macOS и iOS без рекламы и телеметрии. Офлайн-перевод и подключение собственных API-ключей (BYOK) доступны свободно."
        }
        if languageCode.hasPrefix("th") {
            return "MacRay พัฒนาโดย KMLD MUSIC LAB สำหรับ macOS และ iOS ไม่มีโฆษณาและไม่มีการเก็บข้อมูลส่วนตัว รองรับการแปลออฟไลน์และคีย์ API ของคุณเอง (BYOK)"
        }
        return "MacRay is crafted by KMLD MUSIC LAB for macOS and iOS with zero ads and zero telemetry. Apple Offline translation and your own BYOK API keys work freely."
    }
}
