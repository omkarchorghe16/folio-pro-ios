import FolioKit
import SwiftUI

extension EnvironmentValues {
    /// Set by the eye button of the Portfolio tab. Amounts are visible again on every launch.
    @Entry var amountsHidden = false
}

/// Money text that is masked while amounts are hidden.
struct Amounts {
    let hidden: Bool
    static let mask = "••••"

    func price(_ value: Double?, _ currency: String) -> String {
        hidden && value != nil ? Self.mask : PriceFormat.price(value, currency: currency)
    }

    func change(_ value: Double?) -> String {
        hidden && value != nil ? Self.mask : PriceFormat.change(value)
    }
}
