import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case serverError(String)
    case decodingError(String)
    case networkError(String)
    case sessionExpired
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL non valido"
        case .invalidResponse:
            return "Risposta del server non valida"
        case .serverError(let message):
            return message
        case .decodingError(let message):
            return "Errore nella lettura dei dati: \(message)"
        case .networkError(let message):
            return "Errore di rete: \(message)"
        case .sessionExpired:
            return "Sessione scaduta, effettua nuovamente il login"
        }
    }
}

// MARK: - Auth Models
struct AuthResponse: Codable {
    let token: String
    let refreshToken: String
    let user: User
}

struct RefreshResponse: Codable {
    let token: String
    let refreshToken: String
}

struct User: Codable {
    let id: UUID
    let firstName: String
    let lastName: String
    let email: String
    var role: String?
    
    var isSuperadmin: Bool {
        role == "superadmin"
    }
}

struct SwitchSalonResponse: Codable {
    let token: String
    let activeSalonId: UUID
    let role: String
    let salon: Salon?
    let membership: SalonMember?
}

// MARK: - Notifications
extension Notification.Name {
    static let sessionExpired = Notification.Name("sessionExpired")
}

// MARK: - API Client
@MainActor
final class APIClient {
    static let shared = APIClient()
    
    // MARK: - Backend URL
    nonisolated static let baseServerURL = "https://onicotech.gslab.cc/onicotech-api/api/v1"
    
    nonisolated static let baseWebURL = "https://onicotech.gslab.cc"
    
    private static let authExcludedPaths: Set<String> = [
        "/auth/login",
        "/auth/register",
        "/auth/forgot-password",
        "/auth/reset-password",
        "/auth/refresh"
    ]
    
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateStr = try container.decode(String.self)
            
            if let date = DateFormatting.parseFlexibleAPIDate(dateStr) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Formato data non supportato: \(dateStr)"
            )
        }
        return decoder
    }()
    
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    
    private func isAuthExcludedPath(_ path: String) -> Bool {
        let cleanPath = path.split(separator: "?").first.map(String.init) ?? path
        return Self.authExcludedPaths.contains(cleanPath)
    }
    
    /// Applies Authorization and X-Salon-Id headers (including `X-Salon-Id: all` for All Salons mode).
    /// Returns the access token attached to the request, if any.
    @discardableResult
    private func applyCommonHeaders(
        to request: inout URLRequest,
        includeContentTypeJSON: Bool = true
    ) -> String? {
        if includeContentTypeJSON {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        
        let token = TokenStorage.accessToken
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        if let salonId = UserDefaults.standard.string(forKey: "selectedSalonId"), !salonId.isEmpty {
            request.setValue(salonId, forHTTPHeaderField: "X-Salon-Id")
        }
        
        return token
    }
    
    // MARK: - Auth
    func login(email: String, password: String) async throws -> AuthResponse {
        let body = ["email": email, "password": password]
        return try await request(path: "/auth/login", method: "POST", body: body)
    }
    
    func register(firstName: String, lastName: String, email: String, password: String) async throws -> AuthResponse {
        let body = [
            "firstName": firstName,
            "lastName": lastName,
            "email": email,
            "password": password
        ]
        return try await request(path: "/auth/register", method: "POST", body: body)
    }
    
    func getProfile() async throws -> User {
        let response: APIResponse<User> = try await request(path: "/me")
        guard let user = response.data else { throw APIError.invalidResponse }
        return user
    }
    
    func forgotPassword(email: String) async throws -> String {
        let body = ["email": email]
        let response: APIResponse<[String: String]> = try await request(path: "/auth/forgot-password", method: "POST", body: body)
        return response.data?["message"]
            ?? response.message
            ?? "Se l'indirizzo email inserito è registrato, riceverai a breve un link per reimpostare la tua password."
    }
    
    func getUserSalons() async throws -> [SalonMember] {
        let response: APIResponse<[SalonMember]> = try await request(path: "/user/salons")
        return response.data ?? []
    }
    
    func switchSalon(salonId: UUID) async throws -> SwitchSalonResponse {
        let body = ["salonId": salonId.uuidString]
        let response: APIResponse<SwitchSalonResponse> = try await request(
            path: "/auth/switch-salon",
            method: "POST",
            body: body
        )
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    // MARK: - Token Refresh
    
    private var refreshTask: Task<Void, Error>?
    
    /// Exchanges a specific refresh token for a fresh token pair (used by biometric unlock).
    func refreshSession(using refreshToken: String) async throws -> RefreshResponse {
        guard let url = URL(string: "\(APIClient.baseServerURL)/auth/refresh") else {
            throw APIError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        var body: [String: Any] = [
            "refreshToken": refreshToken
        ]
        if let salonId = UserDefaults.standard.string(forKey: "selectedSalonId"),
           !salonId.isEmpty, salonId != "all" {
            body["activeSalonId"] = salonId
            urlRequest.setValue(salonId, forHTTPHeaderField: "X-Salon-Id")
        }
        
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: urlRequest)
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            throw APIError.sessionExpired
        }
        
        return try decoder.decode(RefreshResponse.self, from: data)
    }
    
    func refreshAccessToken(failedToken: String? = nil) async throws {
        // Avoid stale-wave double refresh: if another request already rotated the token, reuse it.
        if let failedToken,
           let currentToken = TokenStorage.accessToken,
           !currentToken.isEmpty,
           currentToken != failedToken {
            return
        }
        
        if let existing = refreshTask {
            try await existing.value
            return
        }
        
        let task = Task { () throws in
            defer { self.refreshTask = nil }
            
            guard let refreshToken = TokenStorage.refreshToken, !refreshToken.isEmpty else {
                TokenStorage.clearTokens()
                NotificationCenter.default.post(name: .sessionExpired, object: nil)
                throw APIError.sessionExpired
            }
            
            guard let url = URL(string: "\(APIClient.baseServerURL)/auth/refresh") else {
                throw APIError.invalidURL
            }
            
            var urlRequest = URLRequest(url: url)
            urlRequest.httpMethod = "POST"
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            
            var body: [String: Any] = [
                "refreshToken": refreshToken
            ]
            if let salonId = UserDefaults.standard.string(forKey: "selectedSalonId"),
               !salonId.isEmpty, salonId != "all" {
                body["activeSalonId"] = salonId
                urlRequest.setValue(salonId, forHTTPHeaderField: "X-Salon-Id")
            }
            
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
            
            let (data, response): (Data, URLResponse)
            do {
                (data, response) = try await URLSession.shared.data(for: urlRequest)
            } catch {
                // Network error during refresh must NOT log out the user
                throw APIError.networkError(error.localizedDescription)
            }
            
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                // Refresh rejected — clear tokens and notify
                TokenStorage.clearTokens()
                NotificationCenter.default.post(name: .sessionExpired, object: nil)
                throw APIError.sessionExpired
            }
            
            let refreshResponse = try decoder.decode(RefreshResponse.self, from: data)
            TokenStorage.saveTokens(accessToken: refreshResponse.token, refreshToken: refreshResponse.refreshToken)
            if UserDefaults.standard.bool(forKey: StorageKeys.isBiometricsEnabled) {
                KeychainHelper.shared.saveBiometricProtectedString(
                    key: StorageKeys.biometricSessionToken,
                    value: refreshResponse.refreshToken
                )
            }
            WatchConnectivityManager.shared.syncState(token: refreshResponse.token)
        }
        
        self.refreshTask = task
        try await task.value
    }
    
    // MARK: - Generic Request
    
    private func request<T: Codable>(
        path: String,
        method: String = "GET",
        body: (any Encodable)? = nil,
        queryItems: [URLQueryItem]? = nil
    ) async throws -> T {
        let result: T = try await performRequest(path: path, method: method, body: body, queryItems: queryItems)
        return result
    }
    
    private func performRequest<T: Codable>(
        path: String,
        method: String = "GET",
        body: (any Encodable)? = nil,
        queryItems: [URLQueryItem]? = nil,
        isRetry: Bool = false
    ) async throws -> T {
        guard var urlComponents = URLComponents(string: "\(APIClient.baseServerURL)\(path)") else {
            throw APIError.invalidURL
        }
        
        if let queryItems, !queryItems.isEmpty {
            urlComponents.queryItems = queryItems
        }
        
        guard let url = urlComponents.url else {
            throw APIError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        let sentToken = applyCommonHeaders(to: &urlRequest, includeContentTypeJSON: true)
        
        if let body {
            urlRequest.httpBody = try encoder.encode(body)
        }
        
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: urlRequest)
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        // Handle 401: try to refresh token and retry once (except for public/auth endpoints)
        if httpResponse.statusCode == 401 && !isRetry && !isAuthExcludedPath(path) {
            try await refreshAccessToken(failedToken: sentToken)
            return try await performRequest(path: path, method: method, body: body, queryItems: queryItems, isRetry: true)
        }
        
        if httpResponse.statusCode == 204 {
            return try decoder.decode(T.self, from: Data("{}".utf8))
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? decoder.decode(APIResponse<String>.self, from: data),
               let message = errorResponse.errorMessage {
                throw APIError.serverError(message)
            }
            throw APIError.serverError("Errore del server (codice \(httpResponse.statusCode))")
        }
        
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }
    
    // MARK: - No-response request (for DELETE)
    
    private func requestNoContent(
        path: String,
        method: String,
        isRetry: Bool = false
    ) async throws {
        guard let url = URL(string: "\(APIClient.baseServerURL)\(path)") else {
            throw APIError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        let sentToken = applyCommonHeaders(to: &urlRequest, includeContentTypeJSON: false)
        
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: urlRequest)
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        // Handle 401: try to refresh token and retry once
        if httpResponse.statusCode == 401 && !isRetry && !isAuthExcludedPath(path) {
            try await refreshAccessToken(failedToken: sentToken)
            try await requestNoContent(path: path, method: method, isRetry: true)
            return
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? decoder.decode(APIResponse<String>.self, from: data),
               let message = errorResponse.errorMessage {
                throw APIError.serverError(message)
            }
            throw APIError.serverError("Errore del server (codice \(httpResponse.statusCode))")
        }
    }
    
    // MARK: - Multipart Upload Helper (with X-Salon-Id & 401 Refresh/Retry)
    
    private func performMultipartUpload<T: Codable>(
        path: String,
        multipartData: Data,
        boundary: String,
        isRetry: Bool = false
    ) async throws -> T {
        guard let url = URL(string: "\(APIClient.baseServerURL)\(path)") else {
            throw APIError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let sentToken = applyCommonHeaders(to: &urlRequest, includeContentTypeJSON: false)
        urlRequest.httpBody = multipartData
        
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: urlRequest)
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        
        if httpResponse.statusCode == 401 && !isRetry {
            try await refreshAccessToken(failedToken: sentToken)
            return try await performMultipartUpload(
                path: path,
                multipartData: multipartData,
                boundary: boundary,
                isRetry: true
            )
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorResponse = try? decoder.decode(APIResponse<String>.self, from: data),
               let message = errorResponse.errorMessage {
                throw APIError.serverError(message)
            }
            throw APIError.serverError("Upload fallito (codice \(httpResponse.statusCode))")
        }
        
        do {
            let apiResponse = try decoder.decode(APIResponse<T>.self, from: data)
            guard let value = apiResponse.data else { throw APIError.invalidResponse }
            return value
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }
    
    // MARK: - Clients
    
    func getClients() async throws -> [Client] {
        let response: APIResponse<[Client]> = try await request(path: "/clients")
        return response.data ?? []
    }
    
    func getClient(id: UUID) async throws -> Client {
        let response: APIResponse<Client> = try await request(path: "/clients/\(id)")
        guard let client = response.data else { throw APIError.invalidResponse }
        return client
    }
    
    func createClient(_ client: Client) async throws -> Client {
        let response: APIResponse<Client> = try await request(path: "/clients", method: "POST", body: client)
        guard let created = response.data else { throw APIError.invalidResponse }
        return created
    }
    
    func updateClient(id: UUID, _ client: Client) async throws -> Client {
        let response: APIResponse<Client> = try await request(path: "/clients/\(id)", method: "PUT", body: client)
        guard let updated = response.data else { throw APIError.invalidResponse }
        return updated
    }
    
    func deleteClient(id: UUID) async throws {
        try await requestNoContent(path: "/clients/\(id)", method: "DELETE")
    }
    
    func getClientAppointments(clientId: UUID) async throws -> [Appointment] {
        let response: APIResponse<[Appointment]> = try await request(path: "/clients/\(clientId)/appointments")
        return response.data ?? []
    }
    
    func getLastAppointmentForClient(clientId: UUID) async throws -> LastAppointmentPrefill? {
        let response: APIResponse<LastAppointmentPrefill> = try await request(path: "/clients/\(clientId)/last-appointment")
        return response.data
    }
    
    func getRecallClients(days: Int = 21, salonId: UUID? = nil) async throws -> [ClientRecall] {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "days", value: "\(days)")
        ]
        if let salonId = salonId {
            queryItems.append(URLQueryItem(name: "salonId", value: salonId.uuidString))
        }
        let response: APIResponse<[ClientRecall]> = try await request(path: "/clients/recall", queryItems: queryItems)
        return response.data ?? []
    }
    
    // MARK: - Services
    
    func getServices() async throws -> [Service] {
        let response: APIResponse<[Service]> = try await request(path: "/services")
        return response.data ?? []
    }
    
    func createService(_ service: Service) async throws -> Service {
        let response: APIResponse<Service> = try await request(path: "/services", method: "POST", body: service)
        guard let created = response.data else { throw APIError.invalidResponse }
        return created
    }
    
    func updateService(id: UUID, _ service: Service) async throws -> Service {
        let response: APIResponse<Service> = try await request(path: "/services/\(id)", method: "PUT", body: service)
        guard let updated = response.data else { throw APIError.invalidResponse }
        return updated
    }
    
    func deleteService(id: UUID) async throws {
        try await requestNoContent(path: "/services/\(id)", method: "DELETE")
    }

    // MARK: - Salons / Sedi
    
    func getSalons() async throws -> [Salon] {
        let response: APIResponse<[Salon]> = try await request(path: "/salons")
        return response.data ?? []
    }
    
    func getSalon(id: UUID) async throws -> Salon {
        let response: APIResponse<Salon> = try await request(path: "/salons/\(id)")
        guard let salon = response.data else { throw APIError.invalidResponse }
        return salon
    }
    
    func createSalon(_ request: CreateSalonRequest) async throws -> Salon {
        let response: APIResponse<Salon> = try await self.request(path: "/salons", method: "POST", body: request)
        guard let created = response.data else { throw APIError.invalidResponse }
        return created
    }
    
    func updateSalon(id: UUID, _ request: UpdateSalonRequest) async throws -> Salon {
        let response: APIResponse<Salon> = try await self.request(path: "/salons/\(id)", method: "PUT", body: request)
        guard let updated = response.data else { throw APIError.invalidResponse }
        return updated
    }
    
    func deleteSalon(id: UUID) async throws {
        try await requestNoContent(path: "/salons/\(id)", method: "DELETE")
    }
    
    func setDefaultSalon(id: UUID) async throws {
        let _: APIResponse<[String: String]> = try await request(path: "/salons/\(id)/default", method: "POST")
    }
    
    func checkSlugAvailability(slug: String, excludeId: UUID? = nil) async throws -> (available: Bool, cleanSlug: String) {
        var queryItems = [URLQueryItem(name: "slug", value: slug)]
        if let excludeId {
            queryItems.append(URLQueryItem(name: "excludeId", value: excludeId.uuidString))
        }
        let response: APIResponse<SlugCheckResult> = try await request(path: "/salons/check-slug", queryItems: queryItems)
        guard let data = response.data else { throw APIError.invalidResponse }
        return (data.available, data.slug)
    }
    
    func getSalonServices(salonId: UUID) async throws -> [SalonServiceItem] {
        let response: APIResponse<[SalonServiceItem]> = try await request(path: "/salons/\(salonId)/services")
        return response.data ?? []
    }
    
    func updateSalonServices(salonId: UUID, _ request: UpdateSalonServicesRequest) async throws {
        let _: APIResponse<[String: String]> = try await self.request(path: "/salons/\(salonId)/services", method: "PUT", body: request)
    }
    
    func getSalonHours(salonId: UUID) async throws -> [BusinessHourItem] {
        let response: APIResponse<[BusinessHourItem]> = try await request(path: "/salons/\(salonId)/hours")
        return response.data ?? []
    }
    
    func updateSalonHours(salonId: UUID, _ request: UpdateBusinessHoursRequest) async throws -> [BusinessHourItem] {
        let response: APIResponse<[BusinessHourItem]> = try await self.request(path: "/salons/\(salonId)/hours", method: "PUT", body: request)
        return response.data ?? []
    }

    // MARK: - Promotions
    
    func getPromotions(salonId: UUID? = nil) async throws -> [Promotion] {
        var queryItems: [URLQueryItem]? = nil
        if let salonId {
            queryItems = [URLQueryItem(name: "salonId", value: salonId.uuidString)]
        }
        let response: APIResponse<[Promotion]> = try await request(path: "/promotions", queryItems: queryItems)
        return response.data ?? []
    }
    
    func getActivePromotions(salonId: UUID? = nil) async throws -> [Promotion] {
        var queryItems: [URLQueryItem]? = nil
        if let salonId {
            queryItems = [URLQueryItem(name: "salonId", value: salonId.uuidString)]
        }
        let response: APIResponse<[Promotion]> = try await request(path: "/promotions/active", queryItems: queryItems)
        return response.data ?? []
    }
    
    func createPromotion(_ promotion: Promotion) async throws -> Promotion {
        let response: APIResponse<Promotion> = try await request(path: "/promotions", method: "POST", body: promotion)
        guard let created = response.data else { throw APIError.invalidResponse }
        return created
    }
    
    func updatePromotion(id: UUID, _ promotion: Promotion) async throws -> Promotion {
        let response: APIResponse<Promotion> = try await request(path: "/promotions/\(id)", method: "PUT", body: promotion)
        guard let updated = response.data else { throw APIError.invalidResponse }
        return updated
    }
    
    func deletePromotion(id: UUID) async throws {
        try await requestNoContent(path: "/promotions/\(id)", method: "DELETE")
    }
    
    // MARK: - Appointments
    
    func getAppointments(date: String? = nil, startDate: String? = nil, endDate: String? = nil, salonId: UUID? = nil) async throws -> [Appointment] {
        var queryItems: [URLQueryItem] = []
        if let startDate, let endDate {
            queryItems.append(URLQueryItem(name: "startDate", value: startDate))
            queryItems.append(URLQueryItem(name: "endDate", value: endDate))
        } else if let date {
            queryItems.append(URLQueryItem(name: "date", value: date))
        }
        if let salonId {
            queryItems.append(URLQueryItem(name: "salonId", value: salonId.uuidString))
        }
        let items = queryItems.isEmpty ? nil : queryItems
        let response: APIResponse<[Appointment]> = try await request(path: "/appointments", queryItems: items)
        return response.data ?? []
    }
    
    func getAppointment(id: UUID) async throws -> Appointment {
        let response: APIResponse<Appointment> = try await request(path: "/appointments/\(id)")
        guard let appointment = response.data else { throw APIError.invalidResponse }
        return appointment
    }
    
    func createAppointment(_ request: CreateAppointmentRequest) async throws -> Appointment {
        let response: APIResponse<Appointment> = try await self.request(path: "/appointments", method: "POST", body: request)
        guard let created = response.data else { throw APIError.invalidResponse }
        return created
    }
    
    func updateAppointment(id: UUID, _ request: UpdateAppointmentRequest) async throws -> Appointment {
        let response: APIResponse<Appointment> = try await self.request(path: "/appointments/\(id)", method: "PUT", body: request)
        guard let updated = response.data else { throw APIError.invalidResponse }
        return updated
    }
    
    func deleteAppointment(id: UUID) async throws {
        try await requestNoContent(path: "/appointments/\(id)", method: "DELETE")
    }
    
    func checkoutAppointment(id: UUID, _ request: CheckoutAppointmentRequest) async throws -> Appointment {
        let response: APIResponse<Appointment> = try await self.request(
            path: "/appointments/\(id)/checkout",
            method: "POST",
            body: request
        )
        guard let updated = response.data else { throw APIError.invalidResponse }
        return updated
    }
    
    // MARK: - Dashboard
    
    func getDashboard(salonId: UUID? = nil) async throws -> DashboardData {
        var queryItems: [URLQueryItem]? = nil
        if let salonId {
            queryItems = [URLQueryItem(name: "salonId", value: salonId.uuidString)]
        }
        let response: APIResponse<DashboardData> = try await request(path: "/dashboard", queryItems: queryItems)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func getAdvancedStats(salonId: UUID? = nil) async throws -> AdvancedStats {
        var queryItems: [URLQueryItem]? = nil
        if let salonId {
            queryItems = [URLQueryItem(name: "salonId", value: salonId.uuidString)]
        }
        let response: APIResponse<AdvancedStats> = try await request(path: "/dashboard/stats", queryItems: queryItems)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func getNextFreeSlot(salonId: UUID? = nil) async throws -> NextFreeSlot? {
        var queryItems: [URLQueryItem]? = nil
        if let salonId {
            queryItems = [URLQueryItem(name: "salonId", value: salonId.uuidString)]
        }
        let response: APIResponse<NextFreeSlot> = try await request(path: "/dashboard/next-free-slot", queryItems: queryItems)
        return response.data
    }
    
    // MARK: - System
    
    func invalidateCache() async throws {
        try await requestNoContent(path: "/cache/invalidate", method: "POST")
    }
    
    // MARK: - Photos
    
    func uploadPhoto(appointmentId: UUID, image: Data, type: String) async throws -> Photo {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        
        // appointmentId field
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"appointmentId\"\r\n\r\n".utf8))
        body.append(Data("\(appointmentId.uuidString)\r\n".utf8))
        
        // type field
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"type\"\r\n\r\n".utf8))
        body.append(Data("\(type)\r\n".utf8))
        
        // image file
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"image\"; filename=\"photo.jpg\"\r\n".utf8))
        body.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        body.append(image)
        body.append(Data("\r\n".utf8))
        body.append(Data("--\(boundary)--\r\n".utf8))
        
        return try await performMultipartUpload(
            path: "/appointments/\(appointmentId.uuidString)/photos",
            multipartData: body,
            boundary: boundary
        )
    }
    
    func deletePhoto(id: UUID) async throws {
        try await requestNoContent(path: "/photos/\(id)", method: "DELETE")
    }
    
    func getAppointmentPhotos(appointmentId: UUID) async throws -> [Photo] {
        let response: APIResponse<[Photo]> = try await request(path: "/appointments/\(appointmentId.uuidString)/photos")
        return response.data ?? []
    }
    
    func getClientPhotos(clientId: UUID) async throws -> [Photo] {
        let response: APIResponse<[Photo]> = try await request(path: "/clients/\(clientId.uuidString)/photos")
        return response.data ?? []
    }
    
    func getClientNailPhotos(clientId: UUID) async throws -> [Photo] {
        return try await getClientPhotos(clientId: clientId)
    }
    
    // MARK: - Expenses
    
    func getExpenses(month: String? = nil, category: String? = nil, salonId: UUID? = nil) async throws -> [Expense] {
        var queryItems: [URLQueryItem] = []
        if let month, !month.isEmpty {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        if let category, !category.isEmpty {
            queryItems.append(URLQueryItem(name: "category", value: category))
        }
        if let salonId {
            queryItems.append(URLQueryItem(name: "salonId", value: salonId.uuidString))
        }
        let response: APIResponse<[Expense]> = try await request(
            path: "/expenses",
            queryItems: queryItems.isEmpty ? nil : queryItems
        )
        return response.data ?? []
    }
    
    func createExpense(_ expense: Expense) async throws -> Expense {
        let response: APIResponse<Expense> = try await request(path: "/expenses", method: "POST", body: expense)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func updateExpense(id: UUID, _ expense: Expense) async throws -> Expense {
        let response: APIResponse<Expense> = try await request(path: "/expenses/\(id)", method: "PUT", body: expense)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func deleteExpense(id: UUID) async throws {
        try await requestNoContent(path: "/expenses/\(id)", method: "DELETE")
    }
    
    func uploadExpensePhoto(expenseId: UUID, image: Data) async throws -> ExpensePhoto {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        
        // image file
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"image\"; filename=\"receipt.jpg\"\r\n".utf8))
        body.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        body.append(image)
        body.append(Data("\r\n".utf8))
        body.append(Data("--\(boundary)--\r\n".utf8))
        
        return try await performMultipartUpload(
            path: "/expenses/\(expenseId.uuidString)/photos",
            multipartData: body,
            boundary: boundary
        )
    }
    
    func deleteExpensePhoto(id: UUID) async throws {
        try await requestNoContent(path: "/expense-photos/\(id)", method: "DELETE")
    }
    
    // MARK: - Products & Stock (P4)
    func getProducts(salonId: UUID? = nil, search: String? = nil, category: String? = nil, lowStock: Bool? = nil) async throws -> [Product] {
        var queryItems: [URLQueryItem] = []
        if let salonId {
            queryItems.append(URLQueryItem(name: "salonId", value: salonId.uuidString))
        }
        
        if lowStock == true {
            let response: APIResponse<[Product]> = try await request(
                path: "/products/alerts",
                queryItems: queryItems.isEmpty ? nil : queryItems
            )
            return response.data ?? []
        }
        
        if let search, !search.isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: search))
        }
        if let category, !category.isEmpty {
            queryItems.append(URLQueryItem(name: "category", value: category))
        }
        
        let response: APIResponse<[Product]> = try await request(
            path: "/products",
            queryItems: queryItems.isEmpty ? nil : queryItems
        )
        return response.data ?? []
    }
    
    func getProduct(id: UUID) async throws -> Product {
        let response: APIResponse<Product> = try await request(path: "/products/\(id)")
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func createProduct(_ req: CreateProductRequest) async throws -> Product {
        let response: APIResponse<Product> = try await request(path: "/products", method: "POST", body: req)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func updateProduct(id: UUID, _ req: UpdateProductRequest) async throws -> Product {
        let response: APIResponse<Product> = try await request(path: "/products/\(id)", method: "PUT", body: req)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func deleteProduct(id: UUID) async throws {
        try await requestNoContent(path: "/products/\(id)", method: "DELETE")
    }
    
    func adjustStock(productId: UUID, salonId: UUID, delta: Int? = nil, quantity: Int? = nil) async throws -> Product {
        let req = AdjustStockRequest(salonId: salonId, delta: delta, quantity: quantity)
        let response: APIResponse<Product> = try await request(path: "/products/\(productId)/stock", method: "PUT", body: req)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    // MARK: - Product Sales (P4)
    func getProductSales(
        salonId: UUID? = nil,
        appointmentId: UUID? = nil,
        date: String? = nil,
        month: String? = nil
    ) async throws -> [ProductSale] {
        var queryItems: [URLQueryItem] = []
        if let salonId {
            queryItems.append(URLQueryItem(name: "salonId", value: salonId.uuidString))
        }
        if let appointmentId {
            queryItems.append(URLQueryItem(name: "appointmentId", value: appointmentId.uuidString))
        }
        if let date, !date.isEmpty {
            queryItems.append(URLQueryItem(name: "date", value: date))
        }
        if let month, !month.isEmpty {
            queryItems.append(URLQueryItem(name: "month", value: month))
        }
        
        let response: APIResponse<[ProductSale]> = try await request(
            path: "/product-sales",
            queryItems: queryItems.isEmpty ? nil : queryItems
        )
        return response.data ?? []
    }
    
    func createProductSale(_ req: CreateProductSaleRequest) async throws -> ProductSale {
        let response: APIResponse<ProductSale> = try await request(path: "/product-sales", method: "POST", body: req)
        guard let data = response.data else { throw APIError.invalidResponse }
        return data
    }
    
    func deleteProductSale(id: UUID) async throws {
        try await requestNoContent(path: "/product-sales/\(id)", method: "DELETE")
    }
    
    // MARK: - Salon Staff
    func getSalonStaff(salonId: UUID) async throws -> [SalonMember] {
        let response: APIResponse<[SalonMember]> = try await request(path: "/salons/\(salonId.uuidString)/staff")
        return response.data ?? []
    }
    
    func resetCalendarToken(salonId: UUID, memberId: UUID) async throws -> SalonMember {
        let response: APIResponse<SalonMember> = try await request(
            path: "/salons/\(salonId.uuidString)/staff/\(memberId.uuidString)/calendar-token/reset",
            method: "POST"
        )
        guard let data = response.data else {
            throw APIError.serverError("Impossibile reimpostare il token del calendario")
        }
        return data
    }
}
