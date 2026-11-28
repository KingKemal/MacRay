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

/// Centralized configuration for the optional "Support Developer & Feedback" section.
/// Intentionally omits personal phone numbers, IIN, or full IBAN for author privacy.
public struct AppDonationConfig: Sendable {
    public static let developerNickname: String = "KingKemal"
    public static let developerName: String = "ELNUR KULIEV"
    public static let kaspiCardNumber: String = "4400 4303 0535 2541"

    public static let usdtTrc20Address: String = "TAdPn56N9XstC6UCGKyfRKFonpm7eVC1J6"
    public static let evmAddress: String = "0x2349d1a8353FFdEe9b248fB44ef08274A4DdDA31"
    public static let tonAddress: String = "UQB-aPnqWTfpRYnGayg0D30AFhWUgyb0yN1i9j-EZONeX74G"
    public static let btcAddress: String = "bc1qjed0gzh7ajs7mvhxxtsuns9rz099mq48jzrzfa"

    public static let feedbackEmail: String = "kulievelnur1986@gmail.com"
    public static let feedbackSubject: String = "MacRay v2.0.0 — отзыв или ошибка"

    public static var cryptoAddresses: [CryptoDonationAddress] {
        [
            CryptoDonationAddress(id: "usdt_trc20", networkLabel: "USDT (TRC-20)", address: usdtTrc20Address),
            CryptoDonationAddress(id: "evm", networkLabel: "USDT / ETH / BNB (EVM)", address: evmAddress),
            CryptoDonationAddress(id: "ton", networkLabel: "TON", address: tonAddress),
            CryptoDonationAddress(id: "btc", networkLabel: "Bitcoin (BTC)", address: btcAddress),
        ].filter { !$0.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public static var feedbackMailtoURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = feedbackEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: feedbackSubject),
        ]
        return components.url
    }

    public static func thankYouMessage(for languageCode: String) -> String {
        if languageCode.hasPrefix("ru") {
            return "MacRay — 100% бесплатное приложение с открытым исходным кодом, без подписок, рекламы и телеметрии. Если оно экономит вам время каждый день, вы можете поддержать разработчика или прислать идею на почту."
        }
        if languageCode.hasPrefix("th") {
            return "MacRay เป็นแอปฟรีและโอเพ่นซอร์ส 100% ไม่มีโฆษณา ไม่มีค่าสมาชิก และไม่เก็บข้อมูล หากแอปนี้ช่วยประหยัดเวลาของคุณ สามารถสนับสนุนผู้พัฒนาหรือส่งข้อเสนอแนะได้"
        }
        return "MacRay is 100% free and open-source with no subscriptions, no ads, and zero telemetry. If it saves you time every day, you can support the developer or email your ideas."
    }
}
