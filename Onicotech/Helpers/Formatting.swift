import Foundation

/// Shared Italian date formatting helpers.
enum DateFormatting {
    private static let italianMonths = [
        "", "Gennaio", "Febbraio", "Marzo", "Aprile", "Maggio", "Giugno",
        "Luglio", "Agosto", "Settembre", "Ottobre", "Novembre", "Dicembre"
    ]
    
    static let yearMonthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    static let italianMonthYearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMMM yyyy"
        f.locale = Locale(identifier: "it_IT")
        return f
    }()
    
    static let shortMonthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM"
        f.locale = Locale(identifier: "it_IT")
        return f
    }()
    
    static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    static let isoDateTimeMinutesFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    /// Thread-safe, `Sendable` parser for backend timestamps:
    /// supports Go RFC3339Nano (fractional seconds), standard ISO8601, and `yyyy-MM-dd`.
    nonisolated static func parseFlexibleAPIDate(_ raw: String) -> Date? {
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(raw) {
            return date
        }
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(raw) {
            return date
        }
        // Fallback: "yyyy-MM-dd" (UTC midnight)
        let parts = raw.split(separator: "-")
        if parts.count == 3,
           parts[0].count == 4,
           let year = Int(parts[0]),
           let month = Int(parts[1]),
           let day = Int(parts[2]) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
            var components = DateComponents()
            components.year = year
            components.month = month
            components.day = day
            return calendar.date(from: components)
        }
        return nil
    }
    
    /// Formats "2026-02-20" or "2026-02-20T10:00:00Z" → "20 Febbraio 2026"
    static func italianDate(from dateString: String) -> String {
        let datePart = String(dateString.prefix(10))
        let components = datePart.split(separator: "-")
        guard components.count == 3,
              let day = Int(components[2]),
              let month = Int(components[1]),
              month >= 1, month <= 12 else { return dateString }
        return "\(day) \(italianMonths[month]) \(components[0])"
    }
    
    /// Formats a `Date` to Italian date string ("20 Febbraio 2026").
    static func italianDate(from date: Date) -> String {
        italianDate(from: isoDateFormatter.string(from: date))
    }
}

/// Shared Italian currency formatting helpers (`it_IT`, comma decimal, thousands separator, `€`).
enum CurrencyFormatting {
    private static let italianLocale = Locale(identifier: "it_IT")
    
    private static let currencyStyle = Decimal.FormatStyle.Currency(
        code: "EUR",
        locale: italianLocale
    ).precision(.fractionLength(2))
    
    private static let wholeCurrencyStyle = Decimal.FormatStyle.Currency(
        code: "EUR",
        locale: italianLocale
    ).precision(.fractionLength(0))
    
    /// Formats integer cents to Italian EUR string (e.g., `1250` → `"12,50 €"`).
    static func euros(fromCents cents: Int) -> String {
        let decimal = Decimal(cents) / 100
        return decimal.formatted(currencyStyle)
    }
    
    /// Formats a double euro value to Italian EUR string.
    static func euros(fromEuros euros: Double) -> String {
        CurrencyFormatting.euros(fromCents: cents(fromEuros: euros))
    }
    
    /// Formats integer cents without decimals (useful for chart axes).
    static func wholeEuros(fromCents cents: Int) -> String {
        let decimal = Decimal(cents) / 100
        return decimal.formatted(wholeCurrencyStyle)
    }
    
    /// Formats integer cents as a negative discount string (e.g., `500` → `"-5,00 €"`).
    static func negativeDiscount(fromCents cents: Int) -> String {
        let absCents = abs(cents)
        return "-\(euros(fromCents: absCents))"
    }
    
    /// Formats cents for prefilling an editable numeric TextField using Italian comma (e.g., `"35,50"`).
    static func editableInput(fromCents cents: Int) -> String {
        String(format: "%.2f", Double(cents) / 100.0)
            .replacingOccurrences(of: ".", with: ",")
    }
    
    /// Converts a euro amount to integer cents using rounding to avoid IEEE-754 truncation (e.g. 19.99 -> 1999).
    static func cents(fromEuros euros: Double) -> Int {
        Int((euros * 100.0).rounded())
    }
    
    /// Parses a user-entered currency string (supporting "," or ".") into integer cents.
    static func cents(from text: String) -> Int? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return cents(fromEuros: value)
    }
}
