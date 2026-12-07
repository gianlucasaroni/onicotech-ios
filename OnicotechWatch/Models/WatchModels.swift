import Foundation

/// Lightweight appointment model optimized for Apple Watch display and memory constraints.
struct WatchAppointment: Identifiable, Codable, Hashable {
    let id: UUID
    let date: String           // "YYYY-MM-DD"
    let startTime: String      // "HH:MM"
    let endTime: String?       // "HH:MM"
    let clientId: UUID?
    let salonId: UUID?
    let staffMemberId: UUID?
    let promotionId: UUID?
    let serviceIds: [UUID]
    let clientName: String
    let clientPhone: String?
    let serviceName: String
    let priceCents: Int?
    let notes: String?
    let allergies: String?
    var status: String         // "scheduled", "pending", "completed", "cancelled"
    
    init(
        id: UUID,
        date: String,
        startTime: String,
        endTime: String?,
        clientId: UUID? = nil,
        salonId: UUID? = nil,
        staffMemberId: UUID? = nil,
        promotionId: UUID? = nil,
        serviceIds: [UUID] = [],
        clientName: String,
        clientPhone: String?,
        serviceName: String,
        priceCents: Int?,
        notes: String?,
        allergies: String?,
        status: String
    ) {
        self.id = id
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.clientId = clientId
        self.salonId = salonId
        self.staffMemberId = staffMemberId
        self.promotionId = promotionId
        self.serviceIds = serviceIds
        self.clientName = clientName
        self.clientPhone = clientPhone
        self.serviceName = serviceName
        self.priceCents = priceCents
        self.notes = notes
        self.allergies = allergies
        self.status = status
    }
    
    var isCompleted: Bool {
        status == "completed"
    }
    
    var isCancelled: Bool {
        status == "cancelled"
    }
    
    var isPending: Bool {
        status == "pending"
    }
    
    var hasAllergies: Bool {
        if let allergies, !allergies.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }
    
    var timeRangeFormatted: String {
        if let endTime, !endTime.isEmpty {
            return "\(startTime) - \(endTime)"
        }
        return startTime
    }
}
