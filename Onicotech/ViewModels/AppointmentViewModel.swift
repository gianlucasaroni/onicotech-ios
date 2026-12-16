import Foundation
import Observation
internal import EventKit
import SwiftUI
import Combine
#if canImport(WidgetKit)
import WidgetKit
#endif

enum AppointmentViewMode: String, CaseIterable, Identifiable {
    case day = "Giorno"
    case week = "Settimana"
    var id: String { rawValue }
}

@Observable
@MainActor
class AppointmentViewModel {
    var appointments: [Appointment] = [] {
        didSet {
            rebuildAppointmentsByDate()
        }
    }
    private(set) var appointmentsByDate: [String: [Appointment]] = [:]
    
    var isLoading = false
    var hasLoadedOnce = false
    var errorMessage: String?
    var showError = false
    var selectedDate: Date = .now
    var viewMode: AppointmentViewMode = .week
    var statusFilter: AppointmentStatus? = nil
    
    var displayedDayAppointments: [Appointment] {
        guard let filter = statusFilter else { return appointments }
        return appointments.filter { $0.status == filter }
    }
    
    private let api = APIClient.shared
    private var lastLoadedSalonId: UUID?
    
    // Cached formatters to eliminate repeated allocations
    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    private static let shortMonthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "MMM"
        return f
    }()
    
    private static let yearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "yyyy"
        return f
    }()
    
    private func rebuildAppointmentsByDate() {
        var grouped: [String: [Appointment]] = [:]
        for appt in appointments {
            grouped[appt.date, default: []].append(appt)
        }
        for (dateKey, list) in grouped {
            grouped[dateKey] = list.sorted { $0.startMinutes < $1.startMinutes }
        }
        appointmentsByDate = grouped
    }
    
    var selectedDateString: String {
        Self.isoDateFormatter.string(from: selectedDate)
    }
    
    var currentWeekMonday: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: selectedDate)
        return cal.date(from: comps) ?? selectedDate
    }
    
    var currentWeekSunday: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        return cal.date(byAdding: .day, value: 6, to: currentWeekMonday) ?? selectedDate
    }
    
    var currentWeekDays: [Date] {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let monday = currentWeekMonday
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }
    
    var currentWeekRangeStrings: (start: String, end: String) {
        (Self.isoDateFormatter.string(from: currentWeekMonday), Self.isoDateFormatter.string(from: currentWeekSunday))
    }
    
    var weekRangeTitle: String {
        let cal = Calendar(identifier: .gregorian)
        let monday = currentWeekMonday
        let sunday = currentWeekSunday
        
        let mDay = cal.component(.day, from: monday)
        let sDay = cal.component(.day, from: sunday)
        let mMonth = Self.shortMonthFormatter.string(from: monday).capitalized
        let sMonth = Self.shortMonthFormatter.string(from: sunday).capitalized
        let sYear = Self.yearFormatter.string(from: sunday)
        
        if cal.component(.month, from: monday) == cal.component(.month, from: sunday) {
            return "\(mDay) – \(sDay) \(sMonth) \(sYear)"
        } else {
            return "\(mDay) \(mMonth) – \(sDay) \(sMonth) \(sYear)"
        }
    }
    
    var isCurrentWeekToday: Bool {
        let cal = Calendar.current
        return currentWeekDays.contains { cal.isDateInToday($0) }
    }
    
    func appointments(for date: Date) -> [Appointment] {
        let dateStr = Self.isoDateFormatter.string(from: date)
        return appointmentsByDate[dateStr] ?? []
    }
    
    func changeWeek(by weeks: Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        if let newDate = cal.date(byAdding: .day, value: weeks * 7, to: selectedDate) {
            selectedDate = newDate
        }
    }
    
    func goToToday() {
        selectedDate = .now
    }
    
    func loadAppointments(salonId: UUID? = nil) async {
        isLoading = true
        errorMessage = nil
        let salonChanged = (salonId != lastLoadedSalonId)
        do {
            if viewMode == .week {
                // Fetch a 3-week sliding window (prev + current + next week)
                // so swiping continuously between weeks always shows events immediately.
                var cal = Calendar(identifier: .gregorian)
                cal.firstWeekday = 2
                let windowStartDate = cal.date(byAdding: .day, value: -7, to: currentWeekMonday) ?? currentWeekMonday
                let windowEndDate = cal.date(byAdding: .day, value: 7, to: currentWeekSunday) ?? currentWeekSunday
                let startStr = Self.isoDateFormatter.string(from: windowStartDate)
                let endStr = Self.isoDateFormatter.string(from: windowEndDate)
                
                let fetched = try await api.getAppointments(startDate: startStr, endDate: endStr, salonId: salonId)
                if salonChanged || appointments.isEmpty {
                    appointments = fetched
                } else {
                    // Merge: replace entries inside the fetched window while preserving adjacent cached weeks
                    let keepStart = Self.isoDateFormatter.string(from: cal.date(byAdding: .day, value: -45, to: currentWeekMonday) ?? windowStartDate)
                    let keepEnd = Self.isoDateFormatter.string(from: cal.date(byAdding: .day, value: 45, to: currentWeekSunday) ?? windowEndDate)
                    let fetchedIds = Set(fetched.compactMap(\.id))
                    let preserved = appointments.filter { appt in
                        guard appt.date >= keepStart && appt.date <= keepEnd else { return false }
                        if appt.date >= startStr && appt.date <= endStr { return false }
                        if let id = appt.id, fetchedIds.contains(id) { return false }
                        return true
                    }
                    appointments = preserved + fetched
                }
            } else {
                appointments = try await api.getAppointments(date: selectedDateString, salonId: salonId)
            }
            lastLoadedSalonId = salonId
            hasLoadedOnce = true
            // Update widget schedule with upcoming appointments
            updateWidgetSchedule(with: appointments)
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
        isLoading = false
    }
    
    private func updateWidgetSchedule(with appointments: [Appointment]) {
        let now = Date()
        
        let upcoming = appointments
            .filter { $0.status != .completed && $0.status != .cancelled && $0.status != .expired }
            .compactMap { apt -> Date? in
                let dateString = "\(apt.date) \(apt.startTime)"
                return DateFormatting.isoDateTimeMinutesFormatter.date(from: dateString)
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
    
    func createAppointment(request: CreateAppointmentRequest) async -> Bool {
        do {
            let created = try await api.createAppointment(request)
            let client = try? await api.getClient(id: request.clientId)
            var appointmentWithClient = created
            appointmentWithClient.client = client
            
            appointments.append(appointmentWithClient)
            appointments.sort { $0.startTime < $1.startTime }
            
            // Sync
            CalendarManager.shared.syncAppointment(appointmentWithClient)
            
            return true
        } catch {
            errorMessage = error.localizedDescription
            showError = true
            return false
        }
    }
    
    func updateAppointment(id: UUID, request: UpdateAppointmentRequest) async -> Bool {
        await updateAppointmentReturning(id: id, request: request) != nil
    }
    
    func updateAppointmentReturning(id: UUID, request: UpdateAppointmentRequest) async -> Appointment? {
        do {
            let updated = try await api.updateAppointment(id: id, request)
            var resolved = updated
            if let index = appointments.firstIndex(where: { $0.id == id }) {
                if resolved.client == nil && resolved.clientId == appointments[index].clientId {
                    resolved.client = appointments[index].client
                }
                if resolved.salon == nil && resolved.salonId == appointments[index].salonId {
                    resolved.salon = appointments[index].salon
                }
                appointments[index] = resolved
                appointments.sort {
                    if $0.date != $1.date { return $0.date < $1.date }
                    return $0.startTime < $1.startTime
                }
            }
            updateWidgetSchedule(with: appointments)
            CalendarManager.shared.syncAppointment(resolved)
            return resolved
        } catch {
            errorMessage = error.localizedDescription
            showError = true
            return nil
        }
    }
    
    func deleteAppointment(id: UUID) async -> Bool {
        do {
            try await api.deleteAppointment(id: id)
            appointments.removeAll { $0.id == id }
            
            // Sync
            CalendarManager.shared.deleteEvent(for: id)
            
            return true
        } catch {
            errorMessage = error.localizedDescription
            showError = true
            return false
        }
    }
    
    func cancelAppointment(id: UUID) async -> Bool {
        guard let index = appointments.firstIndex(where: { $0.id == id }) else { return false }
        let current = appointments[index]
        let serviceIds = current.services?.compactMap { $0.id } ?? current.serviceIds ?? []
        
        let request = UpdateAppointmentRequest(
            date: current.date,
            startTime: current.startTime,
            clientId: current.clientId,
            salonId: current.salonId,
            staffMemberId: current.staffMemberId ?? current.staffMember?.id,
            serviceIds: serviceIds,
            notes: current.notes,
            promotionId: current.promotionId,
            status: .cancelled
        )
        
        return await updateAppointment(id: id, request: request)
    }
    
    func confirmAppointment(id: UUID) async -> Bool {
        guard let index = appointments.firstIndex(where: { $0.id == id }) else { return false }
        let current = appointments[index]
        let serviceIds = current.services?.compactMap { $0.id } ?? current.serviceIds ?? []
        
        let request = UpdateAppointmentRequest(
            date: current.date,
            startTime: current.startTime,
            clientId: current.clientId,
            salonId: current.salonId,
            staffMemberId: current.staffMemberId ?? current.staffMember?.id,
            serviceIds: serviceIds,
            notes: current.notes,
            promotionId: current.promotionId,
            status: .scheduled
        )
        
        return await updateAppointment(id: id, request: request)
    }
    
    func completeAppointment(id: UUID) async -> Bool {
        guard let index = appointments.firstIndex(where: { $0.id == id }) else { return false }
        let current = appointments[index]
        let serviceIds = current.services?.compactMap { $0.id } ?? current.serviceIds ?? []
        
        let request = UpdateAppointmentRequest(
            date: current.date,
            startTime: current.startTime,
            clientId: current.clientId,
            salonId: current.salonId,
            staffMemberId: current.staffMemberId ?? current.staffMember?.id,
            serviceIds: serviceIds,
            notes: current.notes,
            promotionId: current.promotionId,
            status: .completed
        )
        
        return await updateAppointment(id: id, request: request)
    }
    
    func checkoutAppointment(id: UUID, request: CheckoutAppointmentRequest) async -> Appointment? {
        do {
            let updated = try await api.checkoutAppointment(id: id, request)
            if let index = appointments.firstIndex(where: { $0.id == id }) {
                var enriched = updated
                if enriched.client == nil { enriched.client = appointments[index].client }
                if enriched.salon == nil { enriched.salon = appointments[index].salon }
                if enriched.staffMember == nil { enriched.staffMember = appointments[index].staffMember }
                appointments[index] = enriched
                CalendarManager.shared.syncAppointment(enriched)
                updateWidgetSchedule(with: appointments)
                return enriched
            } else {
                updateWidgetSchedule(with: appointments)
                return updated
            }
        } catch {
            errorMessage = error.localizedDescription
            showError = true
            return nil
        }
    }
}

class CalendarManager: ObservableObject {
    static let shared = CalendarManager()
    
    private let eventStore = EKEventStore()
    
    @Published var predefinedCalendars: [EKCalendar] = []
    
    // Sync settings
    @AppStorage("isCalendarSyncEnabled") var isSyncEnabled: Bool = false
    @AppStorage("selectedCalendarId") var selectedCalendarId: String = ""
    
    private init() {}
    
    func requestAccess() async -> Bool {
        do {
            let granted: Bool
            if #available(iOS 17.0, macOS 14.0, *) {
                granted = try await eventStore.requestFullAccessToEvents()
            } else {
                granted = try await eventStore.requestAccess(to: .event)
            }
            if granted {
                fetchCalendars()
            }
            return granted
        } catch {
            print("Error requesting calendar access: \(error)")
            return false
        }
    }
    
    @MainActor
    func fetchCalendars() {
        let calendars = eventStore.calendars(for: .event)
        // Filter for writable calendars
        self.predefinedCalendars = calendars.filter { $0.allowsContentModifications }
        
        // If a calendar was selected but no longer exists, reset
        if !selectedCalendarId.isEmpty && !self.predefinedCalendars.contains(where: { $0.calendarIdentifier == selectedCalendarId }) {
            selectedCalendarId = ""
        }
        
        // Auto-select first if none selected
        if selectedCalendarId.isEmpty, let first = self.predefinedCalendars.first {
            selectedCalendarId = first.calendarIdentifier
        }
    }
    
    // MARK: - Event Management
    
    func syncAppointment(_ appointment: Appointment) {
        guard isSyncEnabled, !selectedCalendarId.isEmpty else { return }
        
        guard let calendar = eventStore.calendar(withIdentifier: selectedCalendarId) else { return }
        
        guard let appointmentId = appointment.id else { return }
        // Check if event already exists locally (mapped)
        let eventIdKey = "appt_event_\(appointmentId.uuidString)"
        let existingEventId = UserDefaults.standard.string(forKey: eventIdKey)
        
        let event: EKEvent
        if let existingEventId, let existing = eventStore.event(withIdentifier: existingEventId) {
            event = existing
        } else {
            event = EKEvent(eventStore: eventStore)
        }
        
        // Update event details
        let clientName = "\(appointment.client?.firstName ?? "Cliente") \(appointment.client?.lastName ?? "")".trimmingCharacters(in: .whitespaces)
        event.title = "Appuntamento: \(clientName)"
        
        // Build description
        var description = ""
        var totalDuration = 0
        var totalPriceCents = 0
        
        if let services = appointment.services {
            description += "Servizi:\n"
            for service in services {
                description += "- \(service.name) (\(service.formattedPrice))\n"
                totalDuration += service.duration
                totalPriceCents += service.price
            }
            description += "\n"
        }
        
        description += "Totale: \(CurrencyFormatting.euros(fromCents: totalPriceCents))\n"
        
        if let notes = appointment.notes, !notes.isEmpty {
            description += "\nNote:\n\(notes)"
        }
        
        event.notes = description
        event.calendar = calendar
        
        // Parse date
        if let startDate = DateFormatting.isoDateTimeMinutesFormatter.date(from: "\(appointment.date) \(appointment.startTime)") {
            event.startDate = startDate
            
            // Default to 60 min if 0/undefined
            if totalDuration == 0 { totalDuration = 60 }
            
            event.endDate = startDate.addingTimeInterval(TimeInterval(totalDuration * 60))
        } else {
            return // Invalid date
        }
        
        do {
            try eventStore.save(event, span: .thisEvent)
            UserDefaults.standard.set(event.eventIdentifier, forKey: eventIdKey)
        } catch {
            print("Failed to save event: \(error)")
        }
    }
    
    func deleteEvent(for appointmentId: UUID) {
        let eventIdKey = "appt_event_\(appointmentId.uuidString)"
        guard let existingEventId = UserDefaults.standard.string(forKey: eventIdKey) else { return }
        
        if let event = eventStore.event(withIdentifier: existingEventId) {
            do {
                try eventStore.remove(event, span: .thisEvent)
            } catch {
                print("Failed to delete event: \(error)")
            }
        }
        UserDefaults.standard.removeObject(forKey: eventIdKey)
    }
}
