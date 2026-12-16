import Foundation

/// Text for prices and changes. A missing value is shown as an em dash.
public enum PriceFormat {
    public static let missing = "—"

    public static func price(_ value: Double?, currency: String) -> String {
        guard let value else { return missing }
        return value.formatted(.currency(code: currency).locale(locale(for: currency)))
    }

    /// `+1.25` / `-0.80`.
    public static func change(_ value: Double?) -> String {
        guard let value else { return missing }
        return value.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
    }

    /// `+1.20%` / `-0.80%`; the value is already a percent.
    public static func percent(_ value: Double?) -> String {
        guard let value else { return missing }
        return value.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false))) + "%"
    }

    private static func locale(for currency: String) -> Locale {
        Locale(identifier: currency == "INR" ? "en_IN" : "en_US")
    }
}
