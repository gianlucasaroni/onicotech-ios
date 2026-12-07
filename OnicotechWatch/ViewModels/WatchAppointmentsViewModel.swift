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
    
    /// Finds the currently active treatment (not completed, closest to current time).
    var activeAppointment: WatchAppointment? {
        let activeList = appointments.filter { !$0.isCompleted && !$0.isCancelled }
        guard !activeList.isEmpty else { return nil }
        
        let now = Date()
        let calendar = Calendar.current
        let currentHour = calendar.component(.hour, from: now)
        let currentMin = calendar.component(.minute, from: now)
        let currentTotalMins = currentHour * 60 + currentMin
        
        // Find appointment that spans current time
        for apt in activeList {
            let startParts = apt.startTime.split(separator: ":").compactMap { Int($0) }
            if startParts.count == 2 {
                let startMins = startParts[0] * 60 + startParts[1]
                let endMins: Int
                if let end = apt.endTime, let endParts = Optional(end.split(separator: ":").compactMap { Int($0) }), endParts.count == 2 {
                    endMins = endParts[0] * 60 + endParts[1]
                } else {
                    endMins = startMins + 60
                }
                
                if currentTotalMins >= (startMins - 15) && currentTotalMins <= endMins {
                    return apt
                }
            }
        }
        
        // Default to first active appointment
        return activeList.first
    }
    
    /// Finds the next upcoming appointment after the currently active one.
    var nextAppointment: WatchAppointment? {
        guard let active = activeAppointment else { return nil }
        let remaining = appointments.filter {
            !$0.isCompleted && !$0.isCancelled && $0.id != active.id
        }
        return remaining.first
    }
    
    var upcomingList: [WatchAppointment] {
        appointments.filter { !$0.isCompleted && !$0.isCancelled }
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
            // Update widget schedule with upcoming appointments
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
        
        // Request widget reload
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: AppointmentSchedule.widgetKind)
        #endif
    }
    
    func markCompleted(id: UUID) {
        guard !completingIds.contains(id),
              let index = appointments.firstIndex(where: { $0.id == id }) else {
            return
        }
        
        let original = appointments[index]
        completingIds.insert(id)
        errorMessage = nil
        
        // Optimistic UI update
        appointments[index].status = "completed"
        
        Task {
            defer { completingIds.remove(id) }
            do {
                try await WatchAPIClient.shared.markAppointmentCompleted(original)
                updateWidgetSchedule(with: appointments)
                #if canImport(WatchKit)
                WKInterfaceDevice.current().play(.success)
                #endif
            } catch {
                // Rollback optimistic update on failure
                if let currentIdx = appointments.firstIndex(where: { $0.id == id }) {
                    appointments[currentIdx].status = original.status
                }
                errorMessage = error.localizedDescription
                #if canImport(WatchKit)
                WKInterfaceDevice.current().play(.failure)
                #endif
            }
        }
    }
}
