// GUI LAYER
// Keeps the radio password in the Keychain (per radio address and user ID),
// so it does not have to be typed every time.

import Foundation
import Security

enum PasswordStore {
    private static let service = "IC705Scope.radio-login"

    private static func query(host: String, username: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "\(host)|\(username)"]
    }

    static func load(host: String, username: String) -> String? {
        var q = query(host: host, username: username)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ password: String, host: String, username: String) {
        delete(host: host, username: username)
        var q = query(host: host, username: username)
        q[kSecValueData as String] = Data(password.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }

    static func delete(host: String, username: String) {
        SecItemDelete(query(host: host, username: username) as CFDictionary)
    }
}
