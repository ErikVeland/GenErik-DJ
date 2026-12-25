import Foundation

/// Limit the greeting to local Gregorian dates. Settings read this value only
/// when the page is shown, without a timer or performance-state observation.
enum HolidaySeason: Equatable, Sendable {
    case christmas
    case newYear

    static func current(on date: Date = Date(), timeZone: TimeZone = .autoupdatingCurrent) -> Self? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day else { return nil }
        switch (month, day) {
        case (12, 24...26): return .christmas
        case (12, 31), (1, 1): return .newYear
        default: return nil
        }
    }

    var greeting: String {
        switch self {
        case .christmas: "Happy holidays"
        case .newYear: "Happy New Year"
        }
    }

    var symbol: String {
        switch self {
        case .christmas: "snowflake"
        case .newYear: "sparkles"
        }
    }
}
