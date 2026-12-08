import Foundation

/// Payment methods supported by `POST /api/v1/appointments/:id/checkout`.
enum WatchPaymentMethod: String, CaseIterable, Identifiable, Sendable {
    case cash = "cash"
    case card = "card"
    case satispay = "satispay"
    case transfer = "transfer"
    
    var id: String { rawValue }
    
    var shortLabel: String {
        switch self {
        case .cash: return "Contanti"
        case .card: return "Carta"
        case .satispay: return "Satispay"
        case .transfer: return "Bonifico"
        }
    }
    
    var iconName: String {
        switch self {
        case .cash: return "banknote"
        case .card: return "creditcard"
        case .satispay: return "iphone"
        case .transfer: return "building.columns"
        }
    }
    
    static func displayLabel(for raw: String?) -> String? {
        guard let raw = raw?.lowercased(), !raw.isEmpty else { return nil }
        switch raw {
        case "cash": return "Contanti"
        case "card", "pos": return "Carta"
        case "satispay": return "Satispay"
        case "transfer": return "Bonifico"
        default: return raw.capitalized
        }
    }
}

enum WatchCurrencyFormatter {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "EUR"
        f.locale = Locale(identifier: "it_IT")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()
    
    static func euros(fromCents cents: Int) -> String {
        let amount = NSDecimalNumber(value: cents).dividing(by: NSDecimalNumber(value: 100))
        return formatter.string(from: amount) ?? String(format: "%.2f €", Double(cents) / 100.0)
    }
    
    static func euros(fromDouble euros: Double) -> String {
        let cents = Int((euros * 100.0).rounded())
        return Self.euros(fromCents: cents)
    }
}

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
    var priceCents: Int?
    let notes: String?
    let allergies: String?
    var status: String         // "scheduled", "pending", "completed", "cancelled"
    var paymentMethod: String?
    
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
        status: String,
        paymentMethod: String? = nil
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
        self.paymentMethod = paymentMethod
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
    
    var formattedPrice: String? {
        guard let priceCents else { return nil }
        return WatchCurrencyFormatter.euros(fromCents: priceCents)
    }
    
    var paymentMethodDisplay: String? {
        WatchPaymentMethod.displayLabel(for: paymentMethod)
    }
}
