import Foundation
import Security

struct StoredCredentials {
    let username: String
    let password: String
}

enum KeychainStore {
    private static let service = "de.hda.moodle.wrapper.credentials"
    private static let accountKey = "lernen.h-da.de"

    static func save(username: String, password: String) {
        let payload: [String: String] = ["u": username, "p": password]
        guard let data = try? JSONEncoder().encode(payload) else { return }

        delete()

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountKey,
            kSecAttrLabel as String: "h_da Moodle (lernen.h-da.de)",
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load() -> StoredCredentials? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let payload = try? JSONDecoder().decode([String: String].self, from: data),
              let u = payload["u"],
              let p = payload["p"] else {
            return nil
        }
        return StoredCredentials(username: u, password: p)
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountKey
        ]
        SecItemDelete(query as CFDictionary)
    }
}
