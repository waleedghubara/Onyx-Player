import Foundation
import Security

enum KeychainStore {
    private static let service = "tv.onyx.player.credentials"
    private static let usernameAccount = "xtream_username"
    private static let passwordAccount = "xtream_password"

    struct Credentials: Sendable {
        let username: String
        let password: String
    }

    static func saveCredentials(username: String, password: String) {
        saveString(username, account: usernameAccount)
        saveString(password, account: passwordAccount)
    }

    static func loadCredentials() -> Credentials? {
        guard
            let user = loadString(account: usernameAccount),
            let pass = loadString(account: passwordAccount),
            !user.isEmpty,
            !pass.isEmpty
        else {
            return nil
        }
        return Credentials(username: user, password: pass)
    }

    static func clearCredentials() {
        deleteString(account: usernameAccount)
        deleteString(account: passwordAccount)
    }

    private static func saveString(_ value: String, account: String) {
        guard let data = value.data(using: .utf8) else { return }
        deleteString(account: account)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData: data,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func loadString(account: String) -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func deleteString(account: String) {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
