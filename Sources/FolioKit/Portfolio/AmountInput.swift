import Foundation

/// Reading and writing typed amounts. `Decimal` keeps what was typed exact on the way to the backend.
public enum AmountInput {
    /// A number of 0 or more, or nil. Currency signs, spaces and grouping marks are ignored. `decimalSeparator` is
    /// the one the keyboard types.
    public static func parse(_ text: String, integerDigits: Int, fractionDigits: Int,
                             decimalSeparator: String = Locale.current.decimalSeparator ?? ".") -> Decimal? {
        var cleaned = text.filter { !"$₹".contains($0) && !$0.isWhitespace }
        if decimalSeparator == "," {
            cleaned = cleaned.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else {
            cleaned = cleaned.replacingOccurrences(of: ",", with: "")
        }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              parts.contains(where: { !$0.isEmpty }),
              parts[0].count <= integerDigits, parts.count == 1 || parts[1].count <= fractionDigits else { return nil }
        return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Without grouping or exponent, so that it can be parsed again.
    public static func text(_ value: Decimal, decimalSeparator: String = Locale.current.decimalSeparator ?? ".") -> String {
        "\(value)".replacingOccurrences(of: ".", with: decimalSeparator)
    }
}
