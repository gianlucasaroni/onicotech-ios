import Foundation
import SwiftUI
import Combine
import UserNotifications
#if canImport(WatchKit)
import WatchKit
#endif

@MainActor
final class CuringTimerManager: NSObject, ObservableObject {
    static let shared = CuringTimerManager()
    
    private static let notificationIdentifier = "onicotech.watch.curingTimer.finished"
    
    @Published var totalSeconds: Int = 60
    @Published var remainingSeconds: Int = 0
    @Published var isRunning: Bool = false
    
    private var endDate: Date?
    private var timerSubscription: AnyCancellable?
    private var hasRequestedNotificationPermission = false
    
    #if os(watchOS)
    private var extendedSession: WKExtendedRuntimeSession?
    #endif
    
    private override init() {
        super.init()
    }
    
    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return max(0, min(1, 1.0 - (Double(remainingSeconds) / Double(totalSeconds))))
    }
    
    var formattedRemainingTime: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        if mins > 0 {
            return String(format: "%d:%02d", mins, secs)
        }
        return "\(secs)s"
    }
    
    func start(seconds: Int) {
        stop()
        let clamped = max(1, seconds)
        self.totalSeconds = clamped
        self.remainingSeconds = clamped
        self.endDate = Date().addingTimeInterval(TimeInterval(clamped))
        self.isRunning = true
        
        #if canImport(WatchKit)
        WKInterfaceDevice.current().play(.start)
        #endif
        
        startExtendedRuntimeSession()
        scheduleLocalNotification(after: TimeInterval(clamped))
        scheduleTicker()
    }
    
    func pause() {
        syncRemainingTime()
        guard isRunning else { return }
        isRunning = false
        endDate = nil
        timerSubscription?.cancel()
        timerSubscription = nil
        cancelLocalNotification()
        invalidateExtendedRuntimeSession()
    }
    
    func resume() {
        guard remainingSeconds > 0 else { return }
        endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        isRunning = true
        startExtendedRuntimeSession()
        scheduleLocalNotification(after: TimeInterval(remainingSeconds))
        scheduleTicker()
    }
    
    func stop() {
        isRunning = false
        endDate = nil
        remainingSeconds = 0
        timerSubscription?.cancel()
        timerSubscription = nil
        cancelLocalNotification()
        invalidateExtendedRuntimeSession()
    }
    
    /// Recomputes remaining time from wall-clock `endDate` so wrist-down suspension never freezes the countdown.
    func syncRemainingTime() {
        guard isRunning, let endDate else { return }
        let remaining = Int(ceil(endDate.timeIntervalSinceNow))
        if remaining > 0 {
            remainingSeconds = remaining
        } else {
            timerFinished()
        }
    }
    
    private func scheduleTicker() {
        timerSubscription?.cancel()
        timerSubscription = Timer.publish(every: 0.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.syncRemainingTime()
            }
    }
    
    private func timerFinished() {
        stop()
        #if canImport(WatchKit)
        WKInterfaceDevice.current().play(.notification)
        #endif
    }
    
    // MARK: - Local Notification Fallback (fires reliably even when wrist drops / app backgrounds)
    
    private func scheduleLocalNotification(after seconds: TimeInterval) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationIdentifier])
        
        let triggerSeconds = max(1, seconds)
        let scheduleRequest = {
            let content = UNMutableNotificationContent()
            content.title = "Timer UV Completato"
            content.body = "La polimerizzazione in lampada è terminata."
            content.sound = .default
            
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: triggerSeconds, repeats: false)
            let request = UNNotificationRequest(
                identifier: Self.notificationIdentifier,
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
        
        if !hasRequestedNotificationPermission {
            hasRequestedNotificationPermission = true
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                if granted {
                    scheduleRequest()
                }
            }
        } else {
            scheduleRequest()
        }
    }
    
    private func cancelLocalNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.notificationIdentifier]
        )
    }
    
    // MARK: - watchOS Extended Runtime Session
    
    private func startExtendedRuntimeSession() {
        #if os(watchOS)
        invalidateExtendedRuntimeSession()
        let session = WKExtendedRuntimeSession()
        session.delegate = self
        session.start()
        extendedSession = session
        #endif
    }
    
    private func invalidateExtendedRuntimeSession() {
        #if os(watchOS)
        if let session = extendedSession, session.state == .running || session.state == .scheduled {
            session.invalidate()
        }
        extendedSession = nil
        #endif
    }
}

#if os(watchOS)
extension CuringTimerManager: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {}
    
    nonisolated func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor [weak self] in
            self?.syncRemainingTime()
        }
    }
    
    nonisolated func extendedRuntimeSession(
        _ extendedRuntimeSession: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: Error?
    ) {
        Task { @MainActor [weak self] in
            if self?.extendedSession === extendedRuntimeSession {
                self?.extendedSession = nil
            }
        }
    }
}
#endif
