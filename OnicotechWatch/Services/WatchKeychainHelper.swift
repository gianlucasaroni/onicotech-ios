import Foundation
import Security

/// Lightweight Keychain wrapper for watchOS with one-time migration from legacy UserDefaults.
nonisolated final class WatchKeychainHelper: Sendable {
    static let shared = WatchKeychainHelper()
    private init() {}
    
    private let service = "com.gsdev.Onicotech.watchkitapp"
    
    @discardableResult
    func saveString(key: String, value: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        delete(key: key)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }
    
    func readString(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
    func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
    
    /// Reads token from Keychain, transparently migrating any legacy UserDefaults value once.
    func readMigratedToken(key: String) -> String? {
        if let token = readString(key: key), !token.isEmpty {
            if UserDefaults.standard.object(forKey: key) != nil {
                UserDefaults.standard.removeObject(forKey: key)
            }
            return token
        }
        if let legacy = UserDefaults.standard.string(forKey: key), !legacy.isEmpty {
            saveString(key: key, value: legacy)
            UserDefaults.standard.removeObject(forKey: key)
            return legacy
        }
        return nil
    }
    
    /// Writes or clears token in Keychain and removes any legacy UserDefaults entry.
    func saveOrClearToken(key: String, value: String?) {
        UserDefaults.standard.removeObject(forKey: key)
        if let value, !value.isEmpty {
            saveString(key: key, value: value)
        } else {
            delete(key: key)
        }
    }
}
