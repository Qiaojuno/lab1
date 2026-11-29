import Foundation

/// Calendar days as "yyyy-MM-dd" strings. Today's key uses the phone's time zone;
/// arithmetic on keys is done in UTC so it never drifts across DST changes.
enum DayKey {
    static func today(_ now: Date = .now) -> String {
        formatter(.current).string(from: now)
    }

    static func adding(_ days: Int, to key: String) -> String {
        guard let date = date(key),
              let moved = utcCalendar.date(byAdding: .day, value: days, to: date) else { return key }
        return formatter(utc).string(from: moved)
    }

    /// Whole days from `a` to `b` (positive if b is later). nil if either key is malformed.
    static func daysBetween(_ a: String, _ b: String) -> Int? {
        guard let da = date(a), let db = date(b) else { return nil }
        return utcCalendar.dateComponents([.day], from: da, to: db).day
    }

    /// ISO week, e.g. "2026-W48".
    static func week(_ key: String) -> String {
        guard let date = date(key) else { return key }
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = utc
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(c.yearForWeekOfYear ?? 0)-W\(c.weekOfYear ?? 0)"
    }

    static func isValid(_ key: String) -> Bool { date(key) != nil }

    // MARK: - Private

    private static let utc = TimeZone(identifier: "UTC") ?? .current

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        return cal
    }

    private static func date(_ key: String) -> Date? {
        guard key.count == 10 else { return nil }
        return formatter(utc).date(from: key)
    }

    private static func formatter(_ zone: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd"
        return f
    }
}
