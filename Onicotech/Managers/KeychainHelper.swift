import Foundation
import LocalAuthentication
import Security

/// Thread-safe Keychain wrapper with standard and biometry-protected storage.
nonisolated final class KeychainHelper: Sendable {
    static let shared = KeychainHelper()
    private init() {}
    
    private let service = "com.gsdev.Onicotech"
    
    @discardableResult
    func save(
        key: String,
        data: Data,
        accessibility: CFString = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ) -> Bool {
        delete(key: key)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: accessibility
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    @discardableResult
    func saveString(
        key: String,
        value: String,
        accessibility: CFString = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        return save(key: key, data: data, accessibility: accessibility)
    }
    
    func read(key: String) -> Data? {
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
        return data
    }
    
    func readString(key: String) -> String? {
        guard let data = read(key: key) else { return nil }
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
    
    // MARK: - Biometry-Protected Keychain Items
    
    /// Stores a secret gated by `.biometryCurrentSet` and `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
    @discardableResult
    func saveBiometricProtectedString(key: String, value: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        delete(key: key)
        
        var accessControlError: Unmanaged<CFError>?
        guard let accessControl = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .biometryCurrentSet,
            &accessControlError
        ) else {
            return false
        }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessControl as String: accessControl
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    /// Reads a biometry-protected secret using an already-evaluated `LAContext`.
    func readBiometricProtectedString(key: String, context: LAContext) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
    /// Checks whether a biometry-protected item exists in Keychain without triggering a biometric prompt.
    func hasBiometricProtectedItem(key: String) -> Bool {
        let context = LAContext()
        context.interactionNotAllowed = true
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context
        ]
        
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }
}

// MARK: - Keychain-Backed Token Storage with Transparent One-Time Migration

nonisolated enum TokenStorage: Sendable {
    static var accessToken: String? {
        get {
            if let token = KeychainHelper.shared.readString(key: StorageKeys.authToken), !token.isEmpty {
                // Ensure any legacy plaintext UserDefaults entry is cleaned up
                if UserDefaults.standard.object(forKey: StorageKeys.authToken) != nil {
                    UserDefaults.standard.removeObject(forKey: StorageKeys.authToken)
                }
                return token
            }
            // Transparent one-time migration from legacy UserDefaults
            if let legacy = UserDefaults.standard.string(forKey: StorageKeys.authToken), !legacy.isEmpty {
                KeychainHelper.shared.saveString(key: StorageKeys.authToken, value: legacy)
                UserDefaults.standard.removeObject(forKey: StorageKeys.authToken)
                return legacy
            }
            return nil
        }
        set {
            UserDefaults.standard.removeObject(forKey: StorageKeys.authToken)
            if let value = newValue, !value.isEmpty {
                KeychainHelper.shared.saveString(key: StorageKeys.authToken, value: value)
            } else {
                KeychainHelper.shared.delete(key: StorageKeys.authToken)
            }
        }
    }
    
    static var refreshToken: String? {
        get {
            if let token = KeychainHelper.shared.readString(key: StorageKeys.refreshToken), !token.isEmpty {
                if UserDefaults.standard.object(forKey: StorageKeys.refreshToken) != nil {
                    UserDefaults.standard.removeObject(forKey: StorageKeys.refreshToken)
                }
                return token
            }
            // Transparent one-time migration from legacy UserDefaults
            if let legacy = UserDefaults.standard.string(forKey: StorageKeys.refreshToken), !legacy.isEmpty {
                KeychainHelper.shared.saveString(key: StorageKeys.refreshToken, value: legacy)
                UserDefaults.standard.removeObject(forKey: StorageKeys.refreshToken)
                return legacy
            }
            return nil
        }
        set {
            UserDefaults.standard.removeObject(forKey: StorageKeys.refreshToken)
            if let value = newValue, !value.isEmpty {
                KeychainHelper.shared.saveString(key: StorageKeys.refreshToken, value: value)
            } else {
                KeychainHelper.shared.delete(key: StorageKeys.refreshToken)
            }
        }
    }
    
    static func saveTokens(accessToken: String, refreshToken: String) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
    }
    
    static func clearTokens() {
        self.accessToken = nil
        self.refreshToken = nil
    }
    
    /// Decodes the Base64URL payload of a JWT for non-authoritative UI claims (role, activeSalonId, isSuperadmin).
    static func jwtPayload(from token: String? = nil) -> [String: Any]? {
        guard let rawToken = token ?? accessToken else { return nil }
        let segments = rawToken.split(separator: ".")
        guard segments.count >= 2 else { return nil }
        var base64 = String(segments[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json
    }
}
