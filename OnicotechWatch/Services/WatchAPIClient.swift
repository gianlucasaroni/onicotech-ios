import Foundation

enum WatchAPIError: LocalizedError {
    case unauthenticated
    case invalidURL
    case serverError(String)
    case decodingError
    
    var errorDescription: String? {
        switch self {
        case .unauthenticated: return "Effettua il login dall'iPhone"
        case .invalidURL: return "URL non valido"
        case .serverError(let msg): return msg
        case .decodingError: return "Errore formato dati"
        }
    }
}

/// Lightweight API client for watchOS
@MainActor
final class WatchAPIClient {
    static let shared = WatchAPIClient()
    
    private let session = URLSession.shared
    
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    private struct RawListResponse: Codable {
        let data: [RawAppointment]?
    }
    
    private struct RawSingleResponse: Codable {
        let data: RawAppointment?
    }
    
    private struct RawAppointment: Codable {
        let id: UUID?
        let date: String
        let startTime: String
        let endTime: String?
        let clientId: UUID?
        let salonId: UUID?
        let staffMemberId: UUID?
        let promotionId: UUID?
        let serviceIds: [UUID]?
        let client: RawClient?
        let services: [RawService]?
        let totalPrice: Int?
        let finalPrice: Int?
        let notes: String?
        let status: String?
    }
    
    private struct RawClient: Codable {
        let id: UUID?
        let firstName: String
        let lastName: String
        let phone: String?
        let allergies: String?
    }
    
    private struct RawService: Codable {
        let id: UUID?
        let name: String
        let price: Int?
    }
    
    private struct WatchUpdateAppointmentRequest: Encodable {
        let date: String
        let startTime: String
        let clientId: UUID
        let salonId: UUID?
        let staffMemberId: UUID?
        let serviceIds: [UUID]
        let promotionId: UUID?
        let notes: String?
        let status: String
    }
    
    private func applyHeaders(to request: inout URLRequest, token: String, salonId: String?) {
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let salonId, !salonId.isEmpty {
            request.setValue(salonId, forHTTPHeaderField: "X-Salon-Id")
        }
    }
    
    func fetchTodayAppointments() async throws -> [WatchAppointment] {
        let sessionManager = WatchSessionManager.shared
        guard let token = sessionManager.authToken, !token.isEmpty else {
            throw WatchAPIError.unauthenticated
        }
        
        let todayString = Self.dateFormatter.string(from: Date())
        var urlComponents = URLComponents(string: "\(sessionManager.serverUrl)/appointments")
        
        var queryItems = [URLQueryItem(name: "date", value: todayString)]
        if let salonId = sessionManager.salonId, !salonId.isEmpty, salonId != "all" {
            queryItems.append(URLQueryItem(name: "salonId", value: salonId))
        }
        urlComponents?.queryItems = queryItems
        
        guard let url = urlComponents?.url else {
            throw WatchAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyHeaders(to: &request, token: token, salonId: sessionManager.salonId)
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WatchAPIError.serverError("Risposta server non valida")
        }
        
        if httpResponse.statusCode == 401 {
            throw WatchAPIError.unauthenticated
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            throw WatchAPIError.serverError("Errore \(httpResponse.statusCode)")
        }
        
        let decoded = try JSONDecoder().decode(RawListResponse.self, from: data)
        let list = decoded.data ?? []
        
        return list.compactMap { mapAppointment($0) }
            .sorted { $0.startTime < $1.startTime }
    }
    
    /// Persists an appointment status change to `completed` via `PUT /appointments/:id`.
    func markAppointmentCompleted(_ appointment: WatchAppointment) async throws {
        let sessionManager = WatchSessionManager.shared
        guard let token = sessionManager.authToken, !token.isEmpty else {
            throw WatchAPIError.unauthenticated
        }
        
        var target = appointment
        // If required identifiers were missing from the list response, fetch full details first.
        if target.clientId == nil || target.serviceIds.isEmpty {
            if let fetched = try await fetchAppointment(id: appointment.id, token: token, sessionManager: sessionManager) {
                target = fetched
            }
        }
        
        guard let clientId = target.clientId, !target.serviceIds.isEmpty else {
            throw WatchAPIError.serverError("Dati appuntamento incompleti per il completamento")
        }
        
        guard let url = URL(string: "\(sessionManager.serverUrl)/appointments/\(target.id.uuidString)") else {
            throw WatchAPIError.invalidURL
        }
        
        let payload = WatchUpdateAppointmentRequest(
            date: target.date,
            startTime: target.startTime,
            clientId: clientId,
            salonId: target.salonId,
            staffMemberId: target.staffMemberId,
            serviceIds: target.serviceIds,
            promotionId: target.promotionId,
            notes: target.notes,
            status: "completed"
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyHeaders(to: &request, token: token, salonId: target.salonId?.uuidString ?? sessionManager.salonId)
        request.httpBody = try JSONEncoder().encode(payload)
        
        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WatchAPIError.serverError("Risposta server non valida")
        }
        if httpResponse.statusCode == 401 {
            throw WatchAPIError.unauthenticated
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw WatchAPIError.serverError("Impossibile completare (errore \(httpResponse.statusCode))")
        }
    }
    
    private func fetchAppointment(id: UUID, token: String, sessionManager: WatchSessionManager) async throws -> WatchAppointment? {
        guard let url = URL(string: "\(sessionManager.serverUrl)/appointments/\(id.uuidString)") else {
            throw WatchAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyHeaders(to: &request, token: token, salonId: sessionManager.salonId)
        
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            return nil
        }
        let decoded = try JSONDecoder().decode(RawSingleResponse.self, from: data)
        guard let raw = decoded.data else { return nil }
        return mapAppointment(raw)
    }
    
    private func mapAppointment(_ raw: RawAppointment) -> WatchAppointment? {
        guard let id = raw.id else { return nil }
        let clientName: String
        if let c = raw.client {
            clientName = "\(c.firstName) \(c.lastName)".trimmingCharacters(in: .whitespaces)
        } else {
            clientName = "Cliente"
        }
        
        let serviceNames = raw.services?.map { $0.name }.joined(separator: ", ") ?? "Trattamento"
        let resolvedServiceIds = raw.services?.compactMap { $0.id } ?? raw.serviceIds ?? []
        let resolvedClientId = raw.clientId ?? raw.client?.id
        
        return WatchAppointment(
            id: id,
            date: raw.date,
            startTime: raw.startTime,
            endTime: raw.endTime,
            clientId: resolvedClientId,
            salonId: raw.salonId,
            staffMemberId: raw.staffMemberId,
            promotionId: raw.promotionId,
            serviceIds: resolvedServiceIds,
            clientName: clientName,
            clientPhone: raw.client?.phone,
            serviceName: serviceNames.isEmpty ? "Trattamento" : serviceNames,
            priceCents: raw.finalPrice ?? raw.totalPrice,
            notes: raw.notes,
            allergies: raw.client?.allergies,
            status: raw.status ?? "scheduled"
        )
    }
}
