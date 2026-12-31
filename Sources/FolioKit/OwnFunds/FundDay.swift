import Foundation

/// Days as yyyy-MM-dd texts: they compare in order and never shift with the time zone.
public enum FundDay {
    private static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    /// The day on this phone.
    public static func text(_ date: Date = Date(), zone: TimeZone = .current) -> String {
        let parts = calendar(zone).dateComponents([.year, .month, .day], from: date)
        return text(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    /// Noon of that day on this phone, for a date picker.
    public static func date(_ text: String, zone: TimeZone = .current) -> Date? {
        guard let (year, month, day) = parts(text) else { return nil }
        return calendar(zone).date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    /// `5 Jan 2026`.
    public static func shown(_ text: String?) -> String {
        guard let text, let date = date(text) else { return PriceFormat.missing }
        return date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "en_GB")))
    }

    static func days(from first: String, to last: String) -> Double? {
        guard let start = date(first, zone: .gmt), let end = date(last, zone: .gmt) else { return nil }
        return (end.timeIntervalSince(start) / 86_400).rounded()
    }

    /// The same day one year later.
    static func yearAfter(_ text: String) -> String {
        guard let year = Int(text.prefix(4)) else { return text }
        return String(format: "%04d", year + 1) + text.dropFirst(4)
    }

    /// The same day of every month up to `last`; a shorter month has its last day.
    static func monthly(from first: String, until last: String) -> [String] {
        guard let (year, month, day) = parts(first) else { return [] }
        var days: [String] = []
        // Twelve hundred months are more than any SIP; a mistyped year cannot run for ever.
        for passed in 0..<1200 {
            let months = month - 1 + passed
            let (shownYear, shownMonth) = (year + months / 12, months % 12 + 1)
            let next = text(year: shownYear, month: shownMonth, day: min(day, length(ofMonth: shownMonth, year: shownYear)))
            if next > last { break }
            days.append(next)
        }
        return days
    }

    private static func length(ofMonth month: Int, year: Int) -> Int {
        switch month {
        case 2: year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    private static func parts(_ text: String) -> (Int, Int, Int)? {
        let numbers = text.split(separator: "-").compactMap { Int($0) }
        return numbers.count == 3 ? (numbers[0], numbers[1], numbers[2]) : nil
    }

    private static func text(year: Int, month: Int, day: Int) -> String { String(format: "%04d-%02d-%02d", year, month, day) }
}

/// Figures of mutual funds. Totals are whole rupees: on a phone the paise only take room.
public enum FundFormat {
    private static let india = Locale(identifier: "en_IN")

    public static func money(_ value: Double?) -> String {
        guard let value else { return PriceFormat.missing }
        return (value.rounded() < 0 ? "-" : "") + "₹" + abs(value).formatted(.number.precision(.fractionLength(0)).locale(india))
    }

    /// `+₹200` / `-₹200`.
    public static func signedMoney(_ value: Double?) -> String {
        guard let value else { return PriceFormat.missing }
        return (value.rounded() > 0 ? "+" : "") + money(value)
    }

    /// A price per unit, which has up to four decimals.
    public static func nav(_ value: Double?) -> String {
        guard let value else { return PriceFormat.missing }
        return "₹" + value.formatted(.number.precision(.fractionLength(2...4)).locale(india))
    }

    public static func units(_ value: Double?) -> String {
        guard let value else { return PriceFormat.missing }
        return value.formatted(.number.precision(.fractionLength(0...3)).locale(india))
    }

    static func share(_ value: Double) -> String { String(format: "%.1f%%", value) }
}

extension Sequence {
    func sum(_ value: (Element) -> Double) -> Double { reduce(0) { $0 + value($1) } }

    /// Equal ones keep their order.
    func ordered(_ before: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { before($0.element, $1.element) || (!before($1.element, $0.element) && $0.offset < $1.offset) }.map(\.element)
    }
}
