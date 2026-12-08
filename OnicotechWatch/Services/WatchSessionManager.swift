import Foundation
import WatchConnectivity
import Combine

/// Sendable snapshot of WCSession payload primitives extracted before hopping to `@MainActor`.
private struct WatchSyncPayload: Sendable {
    let authToken: String?
    let salonId: String?
    let salonName: String?
    let serverUrl: String?
    
    nonisolated init(from dictionary: [String: Any]) {
        self.authToken = dictionary["authToken"] as? String
        self.salonId = dictionary["salonId"] as? String
        self.salonName = dictionary["salonName"] as? String
        self.serverUrl = dictionary["serverUrl"] as? String
    }
}

/// Manages WCSession on the Apple Watch to receive authentication credentials and active salon from the iPhone.
@MainActor
final class WatchSessionManager: NSObject, ObservableObject {
    static let shared = WatchSessionManager()
    
    static let defaultServerURL = "https://onicotech.gslab.cc/onicotech-api/api/v1"
    private static let legacyServerHost = "dokploy-1.tail74c1a.ts.net"
    
    @Published var authToken: String?
    @Published var salonId: String?
    @Published var salonName: String?
    @Published var serverUrl: String = WatchSessionManager.defaultServerURL
    @Published var isReachable: Bool = false
    
    private let tokenKey = "watchAuthToken"
    private let userDefaultsSalonIdKey = "watchSalonId"
    private let userDefaultsSalonNameKey = "watchSalonName"
    private let userDefaultsServerUrlKey = "watchServerUrl"
    
    var isAuthenticated: Bool {
        guard let token = authToken, !token.isEmpty else { return false }
        return true
    }
    
    override init() {
        super.init()
        // Restore token from Keychain (with one-time migration from UserDefaults)
        self.authToken = WatchKeychainHelper.shared.readMigratedToken(key: tokenKey)
        self.salonId = UserDefaults.standard.string(forKey: userDefaultsSalonIdKey)
        self.salonName = UserDefaults.standard.string(forKey: userDefaultsSalonNameKey) ?? "Salone"
        
        if let savedServer = UserDefaults.standard.string(forKey: userDefaultsServerUrlKey),
           Self.isValidSecureServerURL(savedServer),
           !savedServer.contains(Self.legacyServerHost) {
            self.serverUrl = savedServer
        } else {
            UserDefaults.standard.removeObject(forKey: userDefaultsServerUrlKey)
        }
        
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }
    
    /// Requests the iPhone to immediately send back the active authentication credentials.
    func requestPhoneSync() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        
        // Immediately apply any cached applicationContext delivered while the Watch app was closed
        let cachedContext = session.receivedApplicationContext
        if !cachedContext.isEmpty {
            handlePayload(WatchSyncPayload(from: cachedContext))
        }
        
        guard session.isReachable else { return }
        
        session.sendMessage(["request": "syncState"]) { [weak self] reply in
            let payload = WatchSyncPayload(from: reply)
            Task { @MainActor in
                self?.handlePayload(payload)
            }
        } errorHandler: { error in
            print("[WatchSession] requestPhoneSync error: \(error.localizedDescription)")
        }
    }
    
    private static func isValidSecureServerURL(_ rawURL: String) -> Bool {
        guard let url = URL(string: rawURL),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else {
            return false
        }
        return true
    }
    
    private func handlePayload(_ payload: WatchSyncPayload) {
        if let token = payload.authToken {
            self.authToken = token.isEmpty ? nil : token
            WatchKeychainHelper.shared.saveOrClearToken(key: tokenKey, value: token)
        }
        if let salonId = payload.salonId {
            self.salonId = salonId
            UserDefaults.standard.set(salonId, forKey: userDefaultsSalonIdKey)
        }
        if let salonName = payload.salonName {
            self.salonName = salonName
            UserDefaults.standard.set(salonName, forKey: userDefaultsSalonNameKey)
        }
        if let serverUrl = payload.serverUrl, Self.isValidSecureServerURL(serverUrl) {
            self.serverUrl = serverUrl
            UserDefaults.standard.set(serverUrl, forKey: userDefaultsServerUrlKey)
        }
    }
}

// MARK: - WCSessionDelegate
extension WatchSessionManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let reachable = session.isReachable
        let isActivated = (activationState == .activated)
        let cachedPayload = session.receivedApplicationContext.isEmpty
            ? nil
            : WatchSyncPayload(from: session.receivedApplicationContext)
        Task { @MainActor in
            self.isReachable = reachable
            if let cachedPayload {
                self.handlePayload(cachedPayload)
            }
            if isActivated && !self.isAuthenticated {
                // Brief delay lets the WatchConnectivity IDS link finish warming up before sendMessage
                try? await Task.sleep(nanoseconds: 800_000_000)
                if !self.isAuthenticated {
                    self.requestPhoneSync()
                }
            }
        }
    }
    
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
            if reachable && !self.isAuthenticated {
                self.requestPhoneSync()
            }
        }
    }
    
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        let payload = WatchSyncPayload(from: applicationContext)
        Task { @MainActor in
            self.handlePayload(payload)
        }
    }
    
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any] = [:]) {
        let payload = WatchSyncPayload(from: userInfo)
        Task { @MainActor in
            self.handlePayload(payload)
        }
    }
    
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        let payload = WatchSyncPayload(from: message)
        Task { @MainActor in
            self.handlePayload(payload)
        }
    }
}
