import Foundation
import Security

struct Settings: Codable, Equatable {
    var commitment = Commitment(goal: "", exceptions: "")
    var observeOnly = false

    var isValid: Bool {
        VisionClient.validText(commitment.goal, limit: 1000, required: true)
            && VisionClient.validText(commitment.exceptions, limit: 1000)
    }

    static func load(from defaults: UserDefaults = .standard) -> Settings {
        guard let data = defaults.data(forKey: "settings"),
              let saved = try? JSONDecoder().decode(Settings.self, from: data) else {
            return Settings()
        }
        return saved
    }

    func save(to defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: "settings")
    }
}

enum APIKey {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "org.opennag.OpenNag",
         kSecAttrAccount as String: "api.openai.com"]
    }

    enum Failure: Error { case keychain }

    static func read() throws -> String? {
        var search = query
        search[kSecReturnData as String] = true
        var item: CFTypeRef?
        let result = SecItemCopyMatching(search as CFDictionary, &item)
        if result == errSecItemNotFound { return nil }
        guard result == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else { throw Failure.keychain }
        return key
    }

    static func save(_ key: String) throws {
        let value = [kSecValueData as String: Data(key.utf8)]
        let result = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if result == errSecItemNotFound {
            var item = query
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            item[kSecValueData as String] = Data(key.utf8)
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Failure.keychain }
        } else if result != errSecSuccess {
            throw Failure.keychain
        }
    }

    static func remove() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw Failure.keychain }
    }
}
