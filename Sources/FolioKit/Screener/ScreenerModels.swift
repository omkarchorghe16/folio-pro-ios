import Foundation

/// The filters of the stock screener; an empty text means "any". Each text is sent to the AI as data, not as instructions.
public struct ScreenerFilters: Codable, Equatable, Sendable {
    public var market: ResearchMarket
    public var sector = ""
    public var industry = ""
    public var marketCap = ""
    public var peRatio = ""
    public var roe = ""
    public var debtToEquity = ""
    public var dividendYield = ""
    public var revenueGrowth = ""
    public var profitMargin = ""
    /// Free words, such as "cash rich, steady dividends".
    public var idea = ""

    public static let ideaLimit = 150

    public init(market: ResearchMarket = .us) {
        self.market = market
    }

    /// How many filters are chosen (the market is not one).
    public var chosenCount: Int {
        [sector, industry, marketCap, peRatio, roe, debtToEquity, dividendYield, revenueGrowth, profitMargin, idea]
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
    }

    /// Clears every choice and keeps the market.
    mutating func clear() {
        self = ScreenerFilters(market: market)
    }

    /// What the backend accepts in the search box: letters, digits, spaces and `/ & ( ) + . , ' % < > = : ; -`, at most 150.
    public static func cleanIdea(_ text: String) -> String {
        let allowed = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " /&()+.,'%<>=:;-"))
        let kept = String(String.UnicodeScalarView(text.unicodeScalars.filter { allowed.contains($0) }))
        return String(kept.prefix(ideaLimit))
    }

    /// The backend takes at most 60 characters of a choice.
    static func cleanChoice(_ text: String) -> String {
        String(text.prefix(60))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        market = try c.decode(ResearchMarket.self, forKey: .market)
        func text(_ key: Key) throws -> String { try c.decodeIfPresent(String.self, forKey: key) ?? "" }
        sector = try text(.sector)
        industry = try text(.industry)
        marketCap = try text(.marketCap)
        peRatio = try text(.peRatio)
        roe = try text(.roe)
        debtToEquity = try text(.debtToEquity)
        dividendYield = try text(.dividendYield)
        revenueGrowth = try text(.revenueGrowth)
        profitMargin = try text(.profitMargin)
        idea = try text(.idea)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(market.rawValue, forKey: .market)
        try container.encode(Self.cleanChoice(sector), forKey: .sector)
        try container.encode(Self.cleanChoice(industry), forKey: .industry)
        try container.encode(marketCap, forKey: .marketCap)
        try container.encode(peRatio, forKey: .peRatio)
        try container.encode(roe, forKey: .roe)
        try container.encode(debtToEquity, forKey: .debtToEquity)
        try container.encode(dividendYield, forKey: .dividendYield)
        try container.encode(revenueGrowth, forKey: .revenueGrowth)
        try container.encode(profitMargin, forKey: .profitMargin)
        try container.encode(Self.cleanIdea(idea), forKey: .idea)
    }

    private enum Key: String, CodingKey {
        case market, sector, industry, marketCap, peRatio, roe, debtToEquity, dividendYield, revenueGrowth, profitMargin, idea
    }
}

/// One drop-down of the screener. The text of a choice is what the AI is told, so it stays plain.
public struct ScreenerChoice: Identifiable, Equatable, Sendable {
    public enum Field: String, Sendable {
        case marketCap, peRatio, roe, debtToEquity, dividendYield, revenueGrowth, profitMargin
    }

    public let field: Field
    public let title: String
    public let options: [String]
    public var id: String { field.rawValue }
}

extension ScreenerFilters {
    /// The same choices as the web app's screener.
    public static let choices: [ScreenerChoice] = [
        ScreenerChoice(field: .marketCap, title: "Market cap", options: ["Large cap", "Mid cap", "Small cap", "Micro cap"]),
        ScreenerChoice(field: .peRatio, title: "P/E ratio", options: ["Under 10", "Under 15", "Under 25", "25 to 40", "Above 40"]),
        ScreenerChoice(field: .roe, title: "ROE", options: ["Above 10%", "Above 15%", "Above 20%", "Above 25%"]),
        ScreenerChoice(field: .debtToEquity, title: "Debt to equity",
                       options: ["Under 0.1 (almost debt free)", "Under 0.5", "Under 1", "Under 2"]),
        ScreenerChoice(field: .dividendYield, title: "Dividend yield", options: ["Any dividend", "Above 1%", "Above 2%", "Above 4%"]),
        ScreenerChoice(field: .revenueGrowth, title: "Revenue growth (yearly)", options: ["Above 5%", "Above 10%", "Above 20%", "Above 30%"]),
        ScreenerChoice(field: .profitMargin, title: "Net profit margin", options: ["Above 5%", "Above 10%", "Above 20%", "Above 30%"]),
    ]

    public func value(of field: ScreenerChoice.Field) -> String {
        switch field {
        case .marketCap: marketCap
        case .peRatio: peRatio
        case .roe: roe
        case .debtToEquity: debtToEquity
        case .dividendYield: dividendYield
        case .revenueGrowth: revenueGrowth
        case .profitMargin: profitMargin
        }
    }

    public mutating func set(_ value: String, for field: ScreenerChoice.Field) {
        switch field {
        case .marketCap: marketCap = value
        case .peRatio: peRatio = value
        case .roe: roe = value
        case .debtToEquity: debtToEquity = value
        case .dividendYield: dividendYield = value
        case .revenueGrowth: revenueGrowth = value
        case .profitMargin: profitMargin = value
        }
    }
}

/// One company of a screen. A figure the AI did not know is nil.
public struct ScreenerStock: Decodable, Equatable, Identifiable, Sendable {
    public let symbol: String
    public let name: String
    public let sector: String
    public let industry: String
    public let marketCap: String
    public let peRatio: Double?
    public let roePercent: Double?
    public let debtToEquity: Double?
    public let dividendYield: Double?
    public let reason: String

    public var id: String { symbol }

    public init(symbol: String, name: String, sector: String = "", industry: String = "", marketCap: String = "",
                peRatio: Double? = nil, roePercent: Double? = nil, debtToEquity: Double? = nil,
                dividendYield: Double? = nil, reason: String = "") {
        self.symbol = symbol
        self.name = name
        self.sector = sector
        self.industry = industry
        self.marketCap = marketCap
        self.peRatio = peRatio
        self.roePercent = roePercent
        self.debtToEquity = debtToEquity
        self.dividendYield = dividendYield
        self.reason = reason
    }

    /// A provider may leave a text out; a missing one reads as empty rather than losing the whole list.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        symbol = try values.decodeIfPresent(String.self, forKey: .symbol) ?? ""
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        sector = try values.decodeIfPresent(String.self, forKey: .sector) ?? ""
        industry = try values.decodeIfPresent(String.self, forKey: .industry) ?? ""
        marketCap = try values.decodeIfPresent(String.self, forKey: .marketCap) ?? ""
        peRatio = try values.decodeIfPresent(Double.self, forKey: .peRatio)
        roePercent = try values.decodeIfPresent(Double.self, forKey: .roePercent)
        debtToEquity = try values.decodeIfPresent(Double.self, forKey: .debtToEquity)
        dividendYield = try values.decodeIfPresent(Double.self, forKey: .dividendYield)
        reason = try values.decodeIfPresent(String.self, forKey: .reason) ?? ""
    }

    private enum Key: String, CodingKey {
        case symbol, name, sector, industry, marketCap, peRatio, roePercent, debtToEquity, dividendYield, reason
    }

    /// The figures that exist, such as "P/E 18.4 · ROE 22%". Empty when the AI gave none.
    public var figures: String {
        var parts: [String] = []
        if !marketCap.isEmpty { parts.append(marketCap) }
        if let peRatio { parts.append("P/E \(Self.number(peRatio))") }
        if let roePercent { parts.append("ROE \(Self.number(roePercent))%") }
        if let debtToEquity { parts.append("Debt/equity \(Self.number(debtToEquity))") }
        if let dividendYield { parts.append("Yield \(Self.number(dividendYield))%") }
        return parts.joined(separator: " · ")
    }

    /// Where the company sits, such as "Technology · Software".
    public var place: String {
        [sector, industry].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))
    }

    /// The stock to open or save: the plain ticker of the screen's market.
    public func reference(market: ResearchMarket) -> StockRef? {
        guard let ticker = AnalysisReport.ticker(symbol) else { return nil }
        return StockRef(market: market == .us ? .us : .india, symbol: ticker, name: name.isEmpty ? ticker : name)
    }
}

/// A screen written by one provider.
public struct ScreenerResult: Decodable, Equatable, Identifiable, Sendable {
    public let market: ResearchMarket
    public let provider: String
    public let model: String?
    /// Nil when the backend did not say.
    public let generatedAt: Date?
    public let summary: String
    public let stocks: [ScreenerStock]
    public let notes: String

    public var id: String { provider }
    public var providerName: String { AIAnswers.providerName(provider) }

    public init(market: ResearchMarket, provider: String, model: String? = nil, generatedAt: Date? = nil,
                summary: String = "", stocks: [ScreenerStock] = [], notes: String = "") {
        self.market = market
        self.provider = provider
        self.model = model
        self.generatedAt = generatedAt
        self.summary = summary
        self.stocks = stocks
        self.notes = notes
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        market = try values.decode(ResearchMarket.self, forKey: .market)
        provider = try values.decode(String.self, forKey: .provider)
        model = try values.decodeIfPresent(String.self, forKey: .model)
        generatedAt = try values.decodeIfPresent(Date.self, forKey: .generatedAt)
        let content = try values.nestedContainer(keyedBy: ContentKey.self, forKey: .content)
        summary = try content.decodeIfPresent(String.self, forKey: .summary) ?? ""
        stocks = try content.decodeIfPresent([ScreenerStock].self, forKey: .stocks) ?? []
        notes = try content.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    private enum Key: String, CodingKey { case market, provider, model, generatedAt, content }
    private enum ContentKey: String, CodingKey { case summary, stocks, notes }
}
