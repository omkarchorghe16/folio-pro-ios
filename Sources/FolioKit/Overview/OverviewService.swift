import Foundation

/// The pages with an overview, as folio-market-feed-svc names them.
public enum AnalysisArea: String, Sendable {
    case etfs = "ETFS"
    case crypto = "CRYPTO"
    case ipos = "IPOS"
    case sectors = "SECTORS"
}

/// A saved AI analysis in short, with what is needed to open it.
public struct LatestAnalysis: Decodable, Equatable, Sendable {
    public enum Kind: String, Decodable, Sendable {
        case etfType = "ETF_TYPE"
        case etf = "ETF"
        case coin = "COIN"
        case group = "GROUP"
        case ipo = "IPO"
        case sector = "SECTOR"
        case industry = "INDUSTRY"
        /// A kind a newer server knows: it is not listed.
        case other

        public init(from decoder: Decoder) throws {
            self = Kind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
        }
    }

    public let kind: Kind
    /// ETF and coin: the ticker. ETF type and group: the name. IPO: its id in the lists. Sector and industry: the id.
    public let key: String
    public let name: String?
    /// Industries only.
    public let sectorId: Int?
    public let sectorName: String?
    public let generatedAt: Date?
    /// `HIGH`, `VERY_HIGH`…; missing when the AI did not give it.
    public let attractiveness: String?
    public let riskLevel: String?
    public let summary: String?

    public init(kind: Kind, key: String, name: String? = nil, sectorId: Int? = nil, sectorName: String? = nil, generatedAt: Date? = nil,
                attractiveness: String? = nil, riskLevel: String? = nil, summary: String? = nil) {
        self.kind = kind
        self.key = key
        self.name = name
        self.sectorId = sectorId
        self.sectorName = sectorName
        self.generatedAt = generatedAt
        self.attractiveness = attractiveness
        self.riskLevel = riskLevel
        self.summary = summary
    }

    /// The verdict in words with its colour, such as "Risk: Very high".
    public var ratings: [OverviewRating] {
        let given = [("Attractiveness", attractiveness), ("Risk", riskLevel)]
        return given.compactMap { label, value in
            guard let value, !value.isEmpty else { return nil }
            let words = value.replacingOccurrences(of: "_", with: " ").lowercased()
            return OverviewRating(text: "\(label): \(words.prefix(1).uppercased())\(words.dropFirst())", tone: AnalysisTone.of(rating: words, named: label))
        }
    }
}

public struct OverviewRating: Equatable, Hashable, Sendable {
    public let text: String
    public let tone: AnalysisTone?
}

/// The last saved price of one symbol. It can be days old, so its day is shown.
public struct SavedPrice: Decodable, Equatable, Sendable {
    public let symbol: String
    public let price: Double
    /// From the previous close, in percent; missing when not known.
    public let changePercentage: Double?
    /// The trading day, `yyyy-MM-dd`.
    public let priceDate: String

    public init(symbol: String, price: Double, changePercentage: Double? = nil, priceDate: String) {
        self.symbol = symbol
        self.price = price
        self.changePercentage = changePercentage
        self.priceDate = priceDate
    }
}

/// What the overviews show from folio-market-feed-svc. Only saved data: no AI and no price provider is asked.
public protocol OverviewServicing: Sendable {
    /// The newest saved analyses of a page, newest first.
    func latestAnalyses(area: AnalysisArea, market: WatchlistMarket) async throws -> [LatestAnalysis]
    func savedPrices(market: WatchlistMarket, symbols: [String]) async throws -> [SavedPrice]
}

public struct OverviewService: OverviewServicing {
    /// More than are shown, because a page leaves out what it no longer lists.
    private static let asked = 20
    /// The service takes at most this many symbols in one call.
    private static let symbolsPerCall = 500
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func latestAnalyses(area: AnalysisArea, market: WatchlistMarket) async throws -> [LatestAnalysis] {
        try await client.get([LatestAnalysis].self, path: "/api/analyses/latest",
                             query: ["area": area.rawValue, "market": market.rawValue, "limit": String(Self.asked)])
    }

    public func savedPrices(market: WatchlistMarket, symbols: [String]) async throws -> [SavedPrice] {
        var prices: [SavedPrice] = []
        // Sorted, so that the copy kept for offline use is found again after the list was reordered.
        for part in symbols.sorted().parts(of: Self.symbolsPerCall) {
            prices += try await client.post([SavedPrice].self, path: "/api/market/\(market == .us ? "us" : "india")/saved-prices",
                                            body: Symbols(symbols: part))
        }
        return prices
    }

    private struct Symbols: Encodable, Sendable { let symbols: [String] }
}

public struct DemoOverviewService: OverviewServicing {
    public init() {}

    public func latestAnalyses(area: AnalysisArea, market: WatchlistMarket) async throws -> [LatestAnalysis] {
        func item(_ kind: LatestAnalysis.Kind, _ key: String, _ name: String? = nil, sector: (Int, String)? = nil, days: Double) -> LatestAnalysis {
            LatestAnalysis(kind: kind, key: key, name: name, sectorId: sector?.0, sectorName: sector?.1,
                           generatedAt: Date(timeIntervalSince1970: 1_790_000_000 - days * 86_400),
                           attractiveness: kind == .ipo ? nil : "HIGH", riskLevel: kind == .ipo ? nil : "MEDIUM",
                           summary: "A made-up analysis in a sentence or two, long enough to show that it is cut after the second line on a phone.")
        }
        return switch area {
        case .etfs: [item(.etf, "DDD", days: 0), item(.etfType, "Broad market", days: 1)]
        case .crypto: [item(.coin, "AAA", "Alpha Coin", days: 0), item(.group, "Layer 1", days: 1)]
        case .ipos: [item(.ipo, market == .us ? "DEMO" : "demo-foods", days: 0)]
        case .sectors: [item(.sector, "3", "Artificial Intelligence", days: 0),
                        item(.industry, "11", "Example industry", sector: (1, "Aerospace & Defence"), days: 1)]
        }
    }

    public func savedPrices(market: WatchlistMarket, symbols: [String]) async throws -> [SavedPrice] {
        let changes = ["DDD": 1.25, "EEE": -0.8, "GGG": 0.4]
        return symbols.compactMap { symbol in
            changes[symbol].map { SavedPrice(symbol: symbol, price: 100, changePercentage: $0, priceDate: "2026-12-30") }
        }
    }
}
