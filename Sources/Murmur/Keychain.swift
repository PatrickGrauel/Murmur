import Foundation
import MurmurCore
import Security

/// The API keys live only here: one generic password per provider in the login keychain.
@MainActor
enum Keychain {
    private static func query(_ provider: Provider) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "local.murmur.app",
            kSecAttrAccount: provider == .anthropic ? "anthropic-api-key" : "openai-api-key",
        ]
    }

    static func apiKey(for provider: Provider) -> String? {
        var result: CFTypeRef?
        let read = query(provider).merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(read as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Checks for the item without reading the secret.
    static func hasKey(for provider: Provider) -> Bool {
        SecItemCopyMatching(query(provider) as CFDictionary, nil) == errSecSuccess
    }

    /// Saves the key, or removes it when `key` is empty.
    static func save(_ key: String, for provider: Provider) throws {
        let query = query(provider)
        var status: OSStatus
        if key.isEmpty {
            status = SecItemDelete(query as CFDictionary)
            if status == errSecItemNotFound { status = errSecSuccess }
        } else {
            let value = [kSecValueData: Data(key.utf8)] as [CFString: Any]
            status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(query.merging(value) { $1 } as CFDictionary, nil)
            }
        }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
