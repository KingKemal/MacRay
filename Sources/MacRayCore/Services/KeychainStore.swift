import Foundation
import Security

/// Lightweight macOS Keychain helper used exclusively to store optional user-provided AI API keys.
public enum KeychainStore {
    private static let serviceName = "com.kingkemal.macray.secrets"
    public static let geminiAPIKeyAccount = "gemini_api_key"
    public static let openAIAPIKeyAccount = "openai_compatible_api_key"

    public static func accountName(for provider: MacRayAIProvider) -> String {
        provider.keychainAccount
    }

    public static func saveProviderKey(_ value: String, for provider: MacRayAIProvider) -> Bool {
        let saved = saveSecret(value, account: provider.keychainAccount)
        if provider == .gemini {
            _ = saveSecret(value, account: geminiAPIKeyAccount)
        }
        return saved
    }

    public static func loadProviderKey(
        for provider: MacRayAIProvider,
        legacyOpenAIPreset: OpenAICompatiblePreset? = nil
    ) -> String? {
        if let direct = loadSecret(account: provider.keychainAccount), !direct.isEmpty {
            return direct
        }
        if provider == .gemini, let legacy = loadSecret(account: geminiAPIKeyAccount), !legacy.isEmpty {
            return legacy
        }
        if let legacyOpenAIPreset,
           provider.mappedOpenAIPreset == legacyOpenAIPreset,
           let legacy = loadSecret(account: openAIAPIKeyAccount),
           !legacy.isEmpty {
            return legacy
        }
        return nil
    }

    @discardableResult
    public static func deleteProviderKey(
        for provider: MacRayAIProvider,
        legacyOpenAIPreset: OpenAICompatiblePreset? = nil
    ) -> Bool {
        var ok = deleteSecret(account: provider.keychainAccount)
        if provider == .gemini {
            ok = deleteSecret(account: geminiAPIKeyAccount) && ok
        }
        if let legacyOpenAIPreset, provider.mappedOpenAIPreset == legacyOpenAIPreset {
            _ = deleteSecret(account: openAIAPIKeyAccount)
        }
        return ok
    }

    public static func sanitizeKey(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func saveSecret(_ value: String, account: String) -> Bool {
        let trimmed = sanitizeKey(value)
        guard !trimmed.isEmpty else {
            return deleteSecret(account: account)
        }
        guard let data = trimmed.data(using: .utf8) else { return false }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
        ]

        let statusCheck = SecItemCopyMatching(baseQuery as CFDictionary, nil)
        if statusCheck == errSecSuccess {
            let update: [String: Any] = [kSecValueData as String: data]
            return SecItemUpdate(baseQuery as CFDictionary, update as CFDictionary) == errSecSuccess
        } else {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }
    }

    public static func loadSecret(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let raw = String(data: data, encoding: .utf8) else {
            return nil
        }
        let value = sanitizeKey(raw)
        return value.isEmpty ? nil : value
    }

    @discardableResult
    public static func deleteSecret(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
