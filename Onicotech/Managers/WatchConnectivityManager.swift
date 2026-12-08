import Foundation
import Combine
#if canImport(WatchConnectivity)
import WatchConnectivity
#endif

/// Manages synchronization between the iOS App and Apple Watch companion app via WatchConnectivity.
@MainActor
final class WatchConnectivityManager: NSObject, ObservableObject {
    static let shared = WatchConnectivityManager()
    
    @Published var isWatchPaired: Bool = false
    @Published var isWatchAppInstalled: Bool = false
    @Published var isReachable: Bool = false
    @Published var lastSyncStatus: String?
    
    #if canImport(WatchConnectivity)
    private var session: WCSession?
    #endif
    private var currentToken: String?
    private var currentSalon: Salon?
    
    override init() {
        super.init()
        #if canImport(WatchConnectivity)
        if WCSession.isSupported() {
            let session = WCSession.default
            self.session = session
            session.delegate = self
            session.activate()
        }
        #endif
    }
    
    /// Synchronizes authentication token, active salon and backend server URL with the Apple Watch.
    func syncState(token: String? = nil, salon: Salon? = nil, clearSalon: Bool = false) {
        if let token { self.currentToken = token }
        if clearSalon {
            self.currentSalon = nil
            UserDefaults.standard.set("Tutte le Sedi", forKey: "selectedSalonName")
        } else if let salon {
            self.currentSalon = salon
            UserDefaults.standard.set(salon.name, forKey: "selectedSalonName")
        }
        
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported(), let session else {
            lastSyncStatus = "WatchConnectivity non supportato"
            return
        }
        if session.activationState != .activated {
            session.activate()
            lastSyncStatus = "Attivazione sessione Watch..."
            return
        }
        
        self.isWatchPaired = session.isPaired
        self.isWatchAppInstalled = session.isWatchAppInstalled
        self.isReachable = session.isReachable
        
        let tokenToSync = currentToken ?? TokenStorage.accessToken ?? ""
        var payload: [String: Any] = [
            "authToken": tokenToSync,
            "serverUrl": APIClient.baseServerURL,
            "syncedAt": Date().timeIntervalSince1970
        ]
        
        if let salon = currentSalon {
            payload["salonId"] = salon.id.uuidString
            payload["salonName"] = salon.name
        } else if let savedSalonId = UserDefaults.standard.string(forKey: "selectedSalonId"), !savedSalonId.isEmpty {
            payload["salonId"] = savedSalonId
            let savedName = UserDefaults.standard.string(forKey: "selectedSalonName")
            payload["salonName"] = savedName ?? (savedSalonId == "all" ? "Tutte le Sedi" : "Salone")
        }
        
        var contextError: String?
        do {
            try session.updateApplicationContext(payload)
        } catch {
            contextError = error.localizedDescription
            print("[WatchConnectivity] updateApplicationContext error: \(error.localizedDescription)")
        }
        
        // Guaranteed FIFO background delivery even when sendMessage times out (IDS error 35)
        session.transferUserInfo(payload)
        
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { err in
                print("[WatchConnectivity] sendMessage error: \(err.localizedDescription)")
            }
        }
        
        if let contextError {
            lastSyncStatus = "Errore: \(contextError)"
        } else {
            let timeStr = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
            lastSyncStatus = session.isReachable
                ? "Inviato in tempo reale (\(timeStr))"
                : "Accodato per il Watch (\(timeStr))"
        }
        #endif
    }
}

#if canImport(WatchConnectivity)
// MARK: - WCSessionDelegate
extension WatchConnectivityManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let isPaired = session.isPaired
        let isInstalled = session.isWatchAppInstalled
        let reachable = session.isReachable
        let isActivated = (activationState == .activated)
        
        Task { @MainActor in
            self.isWatchPaired = isPaired
            self.isWatchAppInstalled = isInstalled
            self.isReachable = reachable
            if isActivated {
                self.syncState()
            }
        }
    }
    
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        // Required for iOS
    }
    
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Reactivate for multi-watch support
        session.activate()
    }
    
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        let isPaired = session.isPaired
        let isInstalled = session.isWatchAppInstalled
        let reachable = session.isReachable
        Task { @MainActor in
            self.isWatchPaired = isPaired
            self.isWatchAppInstalled = isInstalled
            self.isReachable = reachable
            if isInstalled {
                self.syncState()
            }
        }
    }
    
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
            if reachable {
                self.syncState()
            }
        }
    }
    
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String : Any], replyHandler: @escaping ([String : Any]) -> Void) {
        let requestType = message["request"] as? String
        if requestType == "syncState" {
            let token = TokenStorage.accessToken ?? ""
            var reply: [String: Any] = [
                "authToken": token,
                "serverUrl": APIClient.baseServerURL
            ]
            if let savedSalonId = UserDefaults.standard.string(forKey: "selectedSalonId"), !savedSalonId.isEmpty {
                reply["salonId"] = savedSalonId
                let savedName = UserDefaults.standard.string(forKey: "selectedSalonName")
                reply["salonName"] = savedName ?? (savedSalonId == "all" ? "Tutte le Sedi" : "Salone")
            }
            replyHandler(reply)
        } else {
            replyHandler(["status": "ok"])
        }
    }
}
#endif
