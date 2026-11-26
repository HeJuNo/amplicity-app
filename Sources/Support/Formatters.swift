import Foundation

enum Format {
    static let locale = Locale(identifier: "de_AT")
    static let timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current

    private static let dateTimeStyle = Date.FormatStyle(
        date: .numeric,
        time: .shortened,
        locale: locale,
        timeZone: timeZone
    )

    private static let dayStyle = Date.FormatStyle(
        date: .abbreviated,
        time: .omitted,
        locale: locale,
        timeZone: timeZone
    )

    static func currency(_ value: Double, code: String = "EUR") -> String {
        value.formatted(.currency(code: code).locale(locale))
    }

    static func dateTime(_ date: Date) -> String {
        date.formatted(dateTimeStyle)
    }

    static func day(_ date: Date) -> String {
        date.formatted(dayStyle)
    }

    static func energyKWh(_ wattHours: Double) -> String {
        let kwh = wattHours / 1000
        let number = kwh.formatted(.number.precision(.fractionLength(2)).locale(locale))
        return "\(number) kWh"
    }

    static func kwh(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(2)).locale(locale))
        return "\(number) kWh"
    }

    static func duration(from start: Date, to end: Date?) -> String {
        let interval = max(0, (end ?? Date()).timeIntervalSince(start))
        let minutes = Int(interval / 60)
        let hours = minutes / 60
        let remainder = minutes % 60

        if hours == 0 { return "\(minutes) min" }
        if remainder == 0 { return "\(hours) h" }
        return "\(hours) h \(remainder) min"
    }

    static func percent(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0)).locale(locale))
        return "\(number) %"
    }
}
