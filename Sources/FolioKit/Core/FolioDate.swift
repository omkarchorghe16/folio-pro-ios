import Foundation

/// Parses the dates the backends send: ISO 8601 with or without a zone and with up to nine fractional digits
/// (`2026-09-29T20:09:30.466715` from the portfolio API, `2026-11-29T20:35:35.994417Z` from the market feed).
/// A date without a zone is taken as UTC, as the services run in UTC.
public enum FolioDate {
    public static func parse(_ text: String) -> Date? {
        var value = text.trimmingCharacters(in: .whitespaces)
        // Keep at most three fractional digits, which every parser accepts.
        if let dot = value.firstIndex(of: ".") {
            let afterDot = value.index(after: dot)
            let digits = value[afterDot...].prefix { $0.isNumber }
            let rest = value[value.index(afterDot, offsetBy: digits.count)...]
            value = String(value[..<afterDot]) + String(digits.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0) + rest
        }
        if !hasZone(value) {
            value += "Z"
        }
        let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let date = try? withFraction.parse(value) {
            return date
        }
        return try? Date.ISO8601FormatStyle().parse(value)
    }

    private static func hasZone(_ value: String) -> Bool {
        guard let timeStart = value.firstIndex(of: "T") else { return true }
        let time = value[timeStart...]
        return time.hasSuffix("Z") || time.contains("+") || time.dropFirst().contains("-")
    }
}
