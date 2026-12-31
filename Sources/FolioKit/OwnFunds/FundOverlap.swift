import Foundation

/// Two funds that hold shares of the same companies.
public struct FundPair: Equatable, Sendable {
    public let key: String
    public let first: String
    public let second: String
    /// Percent of the two funds that is the same: the smaller of the two weights of each common company, added up.
    public let overlap: Double

    /// Every two funds with a company in common, most alike first. A fund held in both plans counts once.
    static func all(_ positions: [FundPosition]) -> [FundPair] {
        var codes: Set<String> = []
        let funds = positions.filter { codes.insert($0.plan.schemeCode).inserted }
            .map { (code: $0.plan.schemeCode, name: $0.name, companies: companies(of: $0.fund)) }
        return funds.indices.flatMap { place in
            funds[(place + 1)...].map { second in
                let first = funds[place]
                return FundPair(key: "\(first.code)-\(second.code)", first: first.name, second: second.name,
                                overlap: first.companies.sum { min($0.value, second.companies[$0.key] ?? 0) })
            }
        }
        .filter { $0.overlap > 0 }
        .ordered { $0.overlap > $1.overlap }
    }

    /// The weight of each company whose shares a fund holds. Futures and options are left out: they are often the other side of the
    /// same shares, with a negative weight.
    private static func companies(of fund: FundDetail?) -> [String: Double] {
        var companies: [String: Double] = [:]
        for holding in fund?.holdings ?? [] {
            guard let weight = holding.weightPercent, weight > 0,
                  let kind = holding.instrumentName?.trimmingCharacters(in: .whitespaces).lowercased(),
                  ["equity", "foreign - equity"].contains(kind) else { continue }
            companies[companyKey(holding.companyName), default: 0] += weight
        }
        return companies
    }

    /// Companies the fund catalog still lists under the name they had before.
    private static let renamed = [
        "zomato": "eternal", "shriram transport finance company": "shriram finance", "adani wilmar": "awl agri business",
        "adani transmission": "adani energy solutions", "ge t and d india": "ge vernova t and d india",
    ]

    /// Names are written in different ways, and there is no common code to compare.
    static func companyKey(_ name: String) -> String {
        var key = name.lowercased()
        for (pattern, text) in [("&", " and "), ("['’.]", ""), ("[^a-z0-9]+", " "), ("^ | $", ""), ("^the ", ""), (" (limited|ltd)$", ""),
                                ("\\bco\\b", "company"), ("\\bcorp\\b", "corporation")] {
            key = key.replacingOccurrences(of: pattern, with: text, options: .regularExpression)
        }
        return renamed[key] ?? key
    }
}
