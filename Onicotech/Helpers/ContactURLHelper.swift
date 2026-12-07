import Foundation

/// Safe, crash-free builders for phone, email, and WhatsApp URLs.
enum ContactURLHelper {
    /// Returns only decimal digits from a phone string.
    static func digitsOnly(from phone: String) -> String {
        phone.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
    }
    
    /// Builds a safe `tel:` URL stripping spaces and invalid characters while preserving an optional leading `+`.
    static func telURL(from phone: String) -> URL? {
        let trimmed = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasLeadingPlus = trimmed.hasPrefix("+")
        let digits = digitsOnly(from: trimmed)
        guard !digits.isEmpty else { return nil }
        let normalized = hasLeadingPlus ? "+\(digits)" : digits
        var components = URLComponents()
        components.scheme = "tel"
        components.path = normalized
        return components.url
    }
    
    /// Builds a safe `mailto:` URL using `URLComponents`.
    static func mailtoURL(from email: String) -> URL? {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains("@") else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = trimmed
        return components.url
    }
    
    /// Builds a safe WhatsApp send URL using `URLComponents` + `URLQueryItem` (prevents URL injection and nil crashes).
    static func whatsappURL(phone: String? = nil, message: String? = nil) -> URL? {
        var components = URLComponents(string: "https://api.whatsapp.com/send")
        var queryItems: [URLQueryItem] = []
        
        if let phone, !phone.isEmpty {
            let digits = digitsOnly(from: phone)
            if !digits.isEmpty {
                let normalizedPhone = digits.count <= 10 ? "39\(digits)" : digits
                queryItems.append(URLQueryItem(name: "phone", value: normalizedPhone))
            }
        }
        
        if let message, !message.isEmpty {
            queryItems.append(URLQueryItem(name: "text", value: message))
        }
        
        if !queryItems.isEmpty {
            components?.queryItems = queryItems
        }
        
        return components?.url
    }
    
    /// Standard recall WhatsApp message URL for a client recall item.
    static func recallWhatsAppURL(for item: ClientRecall) -> URL? {
        guard let phone = item.client.phone, !phone.isEmpty else { return nil }
        let servicesStr = item.lastServices.isEmpty ? "" : " (\(item.lastServices.joined(separator: ", ")))"
        let weeksStr = item.weeksSinceLastAppointment > 1 ? "\(item.weeksSinceLastAppointment) settimane" : "3 settimane"
        let msg = "Ciao \(item.client.firstName)! ✨ Sono passate circa \(weeksStr) dal tuo ultimo trattamento unghie\(servicesStr).\nLe tue unghie sono pronte per il refill? Se vuoi fissare il tuo prossimo appuntamento prima che l'agenda si riempia, scrivimi pure qui quando ti farebbe comodo! 💅"
        return whatsappURL(phone: phone, message: msg)
    }
}
