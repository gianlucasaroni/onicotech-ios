import Foundation

public struct StaffTimeOff: Codable, Identifiable, Hashable {
    public let id: UUID
    public let salonId: UUID
    public let staffMemberId: UUID
    public let staffMember: SalonMember?
    public let startDate: String // YYYY-MM-DD or ISO8601
    public let endDate: String   // YYYY-MM-DD or ISO8601
    public let startTime: String? // HH:MM
    public let endTime: String?   // HH:MM
    public let isAllDay: Bool
    public let reason: String
    public let createdAt: Date?
    public let updatedAt: Date?
    
    enum CodingKeys: String, CodingKey {
        case id
        case salonId
        case staffMemberId
        case staffMember
        case startDate
        case endDate
        case startTime
        case endTime
        case isAllDay
        case allDay
        case reason
        case createdAt
        case updatedAt
    }
    
    public init(
        id: UUID,
        salonId: UUID,
        staffMemberId: UUID,
        staffMember: SalonMember? = nil,
        startDate: String,
        endDate: String,
        startTime: String? = nil,
        endTime: String? = nil,
        isAllDay: Bool = true,
        reason: String,
        createdAt: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.salonId = salonId
        self.staffMemberId = staffMemberId
        self.staffMember = staffMember
        self.startDate = startDate
        self.endDate = endDate
        self.startTime = startTime
        self.endTime = endTime
        self.isAllDay = isAllDay
        self.reason = reason
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.salonId = try container.decode(UUID.self, forKey: .salonId)
        self.staffMemberId = try container.decode(UUID.self, forKey: .staffMemberId)
        self.staffMember = try container.decodeIfPresent(SalonMember.self, forKey: .staffMember)
        self.startDate = try container.decode(String.self, forKey: .startDate)
        self.endDate = try container.decode(String.self, forKey: .endDate)
        self.startTime = try container.decodeIfPresent(String.self, forKey: .startTime)
        self.endTime = try container.decodeIfPresent(String.self, forKey: .endTime)
        if let explicitIsAllDay = try container.decodeIfPresent(Bool.self, forKey: .isAllDay) {
            self.isAllDay = explicitIsAllDay
        } else if let backendAllDay = try container.decodeIfPresent(Bool.self, forKey: .allDay) {
            self.isAllDay = backendAllDay
        } else {
            self.isAllDay = true
        }
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? ""
        self.createdAt = try? container.decodeIfPresent(Date.self, forKey: .createdAt)
        self.updatedAt = try? container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(salonId, forKey: .salonId)
        try container.encode(staffMemberId, forKey: .staffMemberId)
        try container.encodeIfPresent(staffMember, forKey: .staffMember)
        try container.encode(startDate, forKey: .startDate)
        try container.encode(endDate, forKey: .endDate)
        try container.encodeIfPresent(startTime, forKey: .startTime)
        try container.encodeIfPresent(endTime, forKey: .endTime)
        try container.encode(isAllDay, forKey: .isAllDay)
        try container.encode(isAllDay, forKey: .allDay)
        try container.encode(reason, forKey: .reason)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
    }
}
