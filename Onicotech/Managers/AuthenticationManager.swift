import Foundation
import LocalAuthentication
import Security
import SwiftUI
import Combine

nonisolated enum StorageKeys: Sendable {
    static let authToken = "authToken"
    static let refreshToken = "refreshToken"
    static let biometricSessionToken = "biometricSessionToken"
    static let isBiometricsEnabled = "isBiometricsEnabled"
    
    // Legacy keys purged during migration so plaintext passwords are never retained
    fileprivate static let legacyBiometricEmail = "biometricEmail"
    fileprivate static let legacyBiometricPassword = "biometricPassword"
}

@MainActor
class AuthenticationManager: ObservableObject {
    @Published var isAuthenticated = false
    @Published var user: User?
    @Published var isBiometricsEnabled = false
    @Published var hasBiometricsSaved = false
    @Published var biometricsType: LABiometryType = .none
    
    private var sessionExpiredObserver: Any?
    
    var hasBiometricHardware: Bool {
        biometricsType != .none
    }
    
    var canUseBiometrics: Bool {
        biometricsType != .none && isBiometricsEnabled && hasBiometricsSaved
    }
    
    var biometricsName: String {
        switch biometricsType {
        case .faceID: return "FaceID"
        case .touchID: return "TouchID"
        case .opticID: return "OpticID"
        default: return "Biometria"
        }
    }
    
    var biometricsIconName: String {
        switch biometricsType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "lock.fill"
        }
    }
    
    init() {
        // Purge any legacy plaintext biometric credentials from older versions
        KeychainHelper.shared.delete(key: StorageKeys.legacyBiometricEmail)
        KeychainHelper.shared.delete(key: StorageKeys.legacyBiometricPassword)
        
        checkBiometrics()
        refreshBiometricState()
        
        // Listen for session expiry from APIClient
        sessionExpiredObserver = NotificationCenter.default.addObserver(
            forName: .sessionExpired,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let authManager = self else { return }
            Task { @MainActor in
                authManager.logout()
            }
        }
        
        // Reading TokenStorage.accessToken also performs transparent one-time migration from UserDefaults
        if TokenStorage.accessToken != nil {
            self.isAuthenticated = true
            
            Task {
                do {
                    let user = try await APIClient.shared.getProfile()
                    self.user = user
                    WatchConnectivityManager.shared.syncState()
                } catch APIError.sessionExpired {
                    self.logout()
                } catch {
                    // Preserve local session when offline or experiencing transient network/server errors
                    print("Impossibile aggiornare il profilo (offline o errore temporaneo): \(error.localizedDescription)")
                }
            }
        }
    }
    
    deinit {
        if let observer = sessionExpiredObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    
    func login(email: String, password: String) async throws {
        let response = try await APIClient.shared.login(email: email, password: password)
        saveTokens(accessToken: response.token, refreshToken: response.refreshToken)
        
        self.user = response.user
        self.isAuthenticated = true
    }
    
    func register(firstName: String, lastName: String, email: String, password: String) async throws {
        let response = try await APIClient.shared.register(firstName: firstName, lastName: lastName, email: email, password: password)
        saveTokens(accessToken: response.token, refreshToken: response.refreshToken)
        
        self.user = response.user
        self.isAuthenticated = true
    }
    
    func logout() {
        TokenStorage.clearTokens()
        clearBiometrics()
        self.isAuthenticated = false
        self.user = nil
        WatchConnectivityManager.shared.syncState(token: "")
    }
    
    func clearBiometrics() {
        KeychainHelper.shared.delete(key: StorageKeys.biometricSessionToken)
        KeychainHelper.shared.delete(key: StorageKeys.legacyBiometricEmail)
        KeychainHelper.shared.delete(key: StorageKeys.legacyBiometricPassword)
        UserDefaults.standard.removeObject(forKey: StorageKeys.isBiometricsEnabled)
        self.isBiometricsEnabled = false
        self.hasBiometricsSaved = false
    }
    
    /// Enables or disables opt-in biometric session unlock using a biometry-protected Keychain refresh token.
    func setBiometricsEnabled(_ enabled: Bool) async throws {
        guard enabled else {
            clearBiometrics()
            return
        }
        
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw AuthError.biometricsNotAvailable
        }
        
        guard let refreshToken = TokenStorage.refreshToken, !refreshToken.isEmpty else {
            throw AuthError.noSavedCredentials
        }
        
        let reason = "Abilita l'accesso rapido con \(biometricsName)"
        do {
            let verified = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
            guard verified else { throw AuthError.biometricsFailed }
        } catch let laError as LAError where laError.code == .userCancel || laError.code == .appCancel || laError.code == .systemCancel {
            throw AuthError.biometricsCancelled
        } catch let authError as AuthError {
            throw authError
        } catch {
            throw AuthError.biometricsFailed
        }
        
        guard KeychainHelper.shared.saveBiometricProtectedString(
            key: StorageKeys.biometricSessionToken,
            value: refreshToken
        ) else {
            throw AuthError.biometricsFailed
        }
        
        UserDefaults.standard.set(true, forKey: StorageKeys.isBiometricsEnabled)
        self.isBiometricsEnabled = true
        self.hasBiometricsSaved = true
    }
    
    private func saveTokens(accessToken: String, refreshToken: String) {
        TokenStorage.saveTokens(accessToken: accessToken, refreshToken: refreshToken)
        if isBiometricsEnabled {
            KeychainHelper.shared.saveBiometricProtectedString(
                key: StorageKeys.biometricSessionToken,
                value: refreshToken
            )
            hasBiometricsSaved = true
        }
        WatchConnectivityManager.shared.syncState(token: accessToken)
    }
    
    private func refreshBiometricState() {
        let optedIn = UserDefaults.standard.bool(forKey: StorageKeys.isBiometricsEnabled)
        let hasItem = KeychainHelper.shared.hasBiometricProtectedItem(key: StorageKeys.biometricSessionToken)
        self.hasBiometricsSaved = hasItem
        self.isBiometricsEnabled = optedIn && hasItem
    }
    
    // MARK: - Biometrics
    func checkBiometrics() {
        let context = LAContext()
        var error: NSError?
        
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            biometricsType = context.biometryType
        } else {
            biometricsType = .none
        }
    }
    
    func loginWithBiometrics() async throws {
        let context = LAContext()
        var error: NSError?
        
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw AuthError.biometricsNotAvailable
        }
        
        guard isBiometricsEnabled && KeychainHelper.shared.hasBiometricProtectedItem(key: StorageKeys.biometricSessionToken) else {
            throw AuthError.noSavedCredentials
        }
        
        let reason = "Accedi al tuo account Onicotech con \(biometricsName)"
        
        let success: Bool
        do {
            success = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
        } catch let laError as LAError where laError.code == .userCancel || laError.code == .appCancel || laError.code == .systemCancel {
            throw AuthError.biometricsCancelled
        } catch {
            throw AuthError.biometricsFailed
        }
        
        guard success else {
            throw AuthError.biometricsFailed
        }
        
        guard let biometricRefreshToken = KeychainHelper.shared.readBiometricProtectedString(
            key: StorageKeys.biometricSessionToken,
            context: context
        ), !biometricRefreshToken.isEmpty else {
            clearBiometrics()
            throw AuthError.noSavedCredentials
        }
        
        do {
            let refreshed = try await APIClient.shared.refreshSession(using: biometricRefreshToken)
            saveTokens(accessToken: refreshed.token, refreshToken: refreshed.refreshToken)
            let profile = try await APIClient.shared.getProfile()
            self.user = profile
            self.isAuthenticated = true
        } catch APIError.sessionExpired {
            clearBiometrics()
            throw AuthError.credentialsInvalid
        } catch {
            throw AuthError.credentialsInvalid
        }
    }
}

enum AuthError: LocalizedError {
    case biometricsNotAvailable
    case biometricsCancelled
    case biometricsFailed
    case noSavedCredentials
    case credentialsInvalid
    
    var errorDescription: String? {
        switch self {
        case .biometricsNotAvailable:
            return "Autenticazione biometrica non disponibile su questo dispositivo."
        case .biometricsCancelled:
            return "Autenticazione annullata."
        case .biometricsFailed:
            return "Riconoscimento biometrico non riuscito."
        case .noSavedCredentials:
            return "Nessuna credenziale salvata per l'accesso rapido. Effettua l'accesso con email e password."
        case .credentialsInvalid:
            return "Sessione biometrica scaduta. Inserisci nuovamente email e password."
        }
    }
}
