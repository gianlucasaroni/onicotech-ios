import Foundation
import SwiftUI
import Combine
#if canImport(WatchKit)
import WatchKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
final class WatchAppointmentsViewModel: ObservableObject {
    @Published var appointments: [WatchAppointment] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    @Published var lastRefresh: Date? = nil
    
    var completedCount: Int {
        appointments.filter { $0.isCompleted }.count
    }
    
    var totalCount: Int {
        appointments.count
    }
    
    /// Finds the current or next open appointment closest to current time.
    var primaryAppointment: WatchAppointment? {
        let openList = appointments.filter { !$0.isCompleted && !$0.isCancelled }
        guard !openList.isEmpty else { return nil }
        
        let now = Date()
        let calendar = Calendar.current
        let currentTotalMins = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        
        for apt in openList {
            let startParts = apt.startTime.split(separator: ":").compactMap { Int($0) }
            if startParts.count == 2 {
                let startMins = startParts[0] * 60 + startParts[1]
                let endMins: Int
                if let end = apt.endTime,
                   let endParts = Optional(end.split(separator: ":").compactMap { Int($0) }),
                   endParts.count == 2 {
                    endMins = endParts[0] * 60 + endParts[1]
                } else {
                    endMins = startMins + 60
                }
                
                if currentTotalMins >= (startMins - 15) && currentTotalMins <= endMins {
                    return apt
                }
            }
        }
        
        return openList.first
    }
    
    /// Finds the following open appointment after `primaryAppointment`.
    var nextAppointment: WatchAppointment? {
        guard let primary = primaryAppointment else { return nil }
        return appointments.first {
            !$0.isCompleted && !$0.isCancelled && $0.id != primary.id
        }
    }
    
    func loadAppointments() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        
        do {
            let fetched = try await WatchAPIClient.shared.fetchTodayAppointments()
            self.appointments = fetched
            self.lastRefresh = Date()
            self.isLoading = false
            updateWidgetSchedule(with: fetched)
            #if canImport(WatchKit)
            WKInterfaceDevice.current().play(.click)
            #endif
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    private static let appointmentDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        return formatter
    }()
    
    private var completingIds: Set<UUID> = []
    
    private func updateWidgetSchedule(with appointments: [WatchAppointment]) {
        let now = Date()
        
        let upcoming = appointments
            .filter { !$0.isCompleted && !$0.isCancelled }
            .compactMap { apt -> Date? in
                let dateString = "\(apt.date) \(apt.startTime)"
                return Self.appointmentDateTimeFormatter.date(from: dateString)
            }
            .filter { $0 > now }
            .sorted()
        
        let schedule = AppointmentSchedule(
            starts: upcoming,
            expires: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now.addingTimeInterval(86400)
        )
        AppointmentSchedule.replace(with: schedule)
        
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: AppointmentSchedule.widgetKind)
        #endif
    }
    
    /// Completes an appointment and saves the collected amount + payment method.
    /// Returns `nil` on success, or a localized error string on failure.
    func checkout(
        id: UUID,
        amountPaidCents: Int,
        paymentMethod: WatchPaymentMethod
    ) async -> String? {
        guard !completingIds.contains(id),
              let index = appointments.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        
        let original = appointments[index]
        completingIds.insert(id)
        errorMessage = nil
        defer { completingIds.remove(id) }
        
        do {
            let updated = try await WatchAPIClient.shared.checkoutAppointment(
                original,
                amountPaidCents: amountPaidCents,
                paymentMethod: paymentMethod
            )
            if let currentIdx = appointments.firstIndex(where: { $0.id == id }) {
                if let updated {
                    appointments[currentIdx] = updated
                } else {
                    appointments[currentIdx].status = "completed"
                    appointments[currentIdx].priceCents = amountPaidCents
                    appointments[currentIdx].paymentMethod = paymentMethod.rawValue
                }
            }
            updateWidgetSchedule(with: appointments)
            #if canImport(WatchKit)
            WKInterfaceDevice.current().play(.success)
            #endif
            return nil
        } catch {
            #if canImport(WatchKit)
            WKInterfaceDevice.current().play(.failure)
            #endif
            return error.localizedDescription
        }
    }
}
