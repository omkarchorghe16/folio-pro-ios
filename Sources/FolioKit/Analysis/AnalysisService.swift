import Foundation

public enum AnalysisSubject: Hashable, Sendable {
    case stock(StockRef)
    case sector(id: Int, name: String, market: ResearchMarket)
    case etf(StockRef, types: [String])
    case etfType(name: String, market: WatchlistMarket, symbols: [String])
    case coin(name: String, symbol: String)
    case coinGroup(name: String, symbols: [String])
    case fund(code: String, name: String)
    case fundCategory(key: String, name: String)
    case ipo(market: WatchlistMarket, id: String, name: String)

    public var title: String {
        switch self {
        case let .stock(stock): stock.name.isEmpty ? stock.symbol : stock.name
        case let .sector(_, name, _): name
        case let .etf(etf, _): etf.symbol
        case let .etfType(name, _, _): name
        case let .coin(name, _): name
        case let .coinGroup(name, _): name
        case let .fund(_, name): name
        case let .fundCategory(_, name): name
        case let .ipo(_, _, name): name
        }
    }

    /// The market whose stocks the analysis names.
    public var market: WatchlistMarket {
        switch self {
        case let .stock(stock): stock.market
        case let .sector(_, _, market): market == .us ? .us : .india
        case let .etf(etf, _): etf.market
        case let .etfType(_, market, _): market
        // Coins have no stock market; their reports open no stock.
        case .coin, .coinGroup: .us
        case .fund, .fundCategory: .india
        case let .ipo(market, _, _): market
        }
    }
}

public enum AIProviderChoice: String, CaseIterable, Identifiable, Sendable {
    case auto = "AUTO", gemini = "GEMINI", groq = "GROQ", claude = "CLAUDE"

    public var id: String { rawValue }

    /// Gemini, then Groq. For an admin with Claude on the backend asks Claude first (see `title(claudeFirst:)`).
    public var title: String { title(claudeFirst: false) }

    /// The name to show; Claude is marked paid because each request costs money.
    public func title(claudeFirst: Bool) -> String {
        switch self {
        case .auto: claudeFirst ? "Claude, then Gemini, then Groq" : "Gemini, then Groq"
        case .gemini: "Gemini"
        case .groq: "Groq"
        case .claude: "Claude (paid)"
        }
    }

    /// The plain name, as used in a saved analysis.
    public var name: String {
        switch self {
        case .auto: "Gemini, then Groq"
        case .gemini: "Gemini"
        case .groq: "Groq"
        case .claude: "Claude"
        }
    }

    public var isPaid: Bool { self == .claude }

    /// What to offer: the free choices, and Claude last when the signed-in person may use it. Claude is for admins only.
    public static func offered(claude: Bool) -> [AIProviderChoice] {
        claude ? [.auto, .gemini, .groq, .claude] : [.auto, .gemini, .groq]
    }
}

public struct SavedAnalysis: Decodable, Equatable, Sendable {
    public let provider: String
    public let model: String?
    /// Nil while it is still being written.
    public let generatedAt: Date?
    public let content: JSONValue

    public var providerName: String { AIProviderChoice(rawValue: provider)?.name ?? provider }
}

public struct AnalysisState: Decodable, Equatable, Sendable {
    public struct Failure: Decodable, Equatable, Sendable { public let provider: String; public let message: String }

    public let analyses: [SavedAnalysis]
    public let pending: [String]
    public let failures: [Failure]?

    public init(analyses: [SavedAnalysis] = [], pending: [String] = [], failures: [Failure]? = nil) {
        self.analyses = analyses
        self.pending = pending
        self.failures = failures
    }
}

public protocol AnalysisServicing: Sendable {
    /// The saved analyses; never calls an AI provider.
    func saved(_ subject: AnalysisSubject) async throws -> AnalysisState
    /// Asks a provider to write one. Uses its quota.
    func generate(_ subject: AnalysisSubject, choice: AIProviderChoice) async throws -> AnalysisState
}

/// AI analyses kept by folio-market-feed-svc.
public struct AnalysisService: AnalysisServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func saved(_ subject: AnalysisSubject) async throws -> AnalysisState {
        var query: [String: String] = [:]
        switch subject {
        case let .stock(stock): query["symbol"] = stock.symbol
        case let .sector(_, _, market): query["market"] = market.rawValue
        case let .etf(etf, _): query["symbol"] = etf.symbol
        case let .etfType(name, _, _): query["name"] = name
        case let .coin(name, symbol): query = ["kind": "COIN", "name": name, "symbol": symbol]
        case let .coinGroup(name, _): query = ["kind": "GROUP", "name": name]
        case let .fund(code, _): query = ["kind": "FUND", "key": code]
        case let .fundCategory(key, _): query = ["kind": "CATEGORY", "key": key]
        case .ipo: break // The IPO is named in the path.
        }
        return try await client.get(AnalysisState.self, path: path(subject), query: query)
    }

    public func generate(_ subject: AnalysisSubject, choice: AIProviderChoice) async throws -> AnalysisState {
        var query = ["provider": choice.rawValue]
        var body = Request()
        switch subject {
        case let .stock(stock): body = Request(symbol: stock.symbol, name: stock.name)
        case let .sector(_, _, market): query["market"] = market.rawValue
        case let .etf(etf, types): body = Request(symbol: etf.symbol, name: etf.name, types: types)
        case let .etfType(name, _, symbols): body = Request(name: name, symbols: symbols)
        case let .coin(name, symbol): body = Request(symbol: symbol, name: name, symbols: [], kind: "COIN")
        case let .coinGroup(name, symbols): body = Request(name: name, symbols: symbols, kind: "GROUP")
        // Mutual funds are named in the query; the body stays empty.
        case let .fund(code, _): query.merge(["kind": "FUND", "key": code]) { _, new in new }
        case let .fundCategory(key, _): query.merge(["kind": "CATEGORY", "key": key]) { _, new in new }
        case .ipo: break
        }
        return try await client.post(AnalysisState.self, path: path(subject), query: query, body: body)
    }

    /// Only the fields of the subject are sent.
    private struct Request: Encodable, Sendable {
        var symbol: String?
        var name: String?
        var types: [String]?
        var symbols: [String]?
        var kind: String?
    }

    private func path(_ subject: AnalysisSubject) -> String {
        switch subject {
        case let .stock(stock): "/api/stocks/\(stock.market == .us ? "us" : "india")/analysis"
        case let .sector(id, _, _): "/api/research/sectors/\(id)/analyses"
        case let .etf(etf, _): "/api/etfs/\(etf.market == .us ? "us" : "india")/analysis"
        case let .etfType(_, market, _): "/api/etf-types/\(market == .us ? "us" : "india")/analysis"
        case .coin, .coinGroup: "/api/crypto/analysis"
        case .fund, .fundCategory: "/api/mutual-funds/analysis"
        case let .ipo(market, id, _): "/api/ipo/\(market == .us ? "us" : "india")/\(id)/analysis"
        }
    }
}

public struct DemoAnalysisService: AnalysisServicing {
    public init() {}

    private var state: AnalysisState {
        AnalysisState(analyses: [SavedAnalysis(provider: "GEMINI", model: "demo", generatedAt: Date(timeIntervalSince1970: 1_790_000_000),
            content: .object([
                "summary": .string("A made-up analysis for demos."),
                "companies": .array([.object(["name": .string("Gamma Ltd"), "symbol": .string("NASDAQ:CCC"),
                                              "role": .string("Example company")])]),
                "peers": .array([.object(["name": .string("Gamma Ltd"), "symbol": .string("CCC")])]),
                "risks": .array([.object(["title": .string("Demo risk"), "level": .string("LOW"),
                                          "detail": .string("Made-up text that explains the risk in a sentence or two, so the layout can be checked.")])]),
                "keyMetrics": .array([.object(["label": .string("Typical margin"), "value": .string("18%"),
                                               "note": .string("An example figure, not real data.")])]),
                "industries": .array([.object(["name": .string("Example industry"), "outlook": .string("POSITIVE"),
                                               "growthPercent": .number(12),
                                               "description": .string("What this part of the sector does, in plain words.")])]),
            ]))])
    }

    public func saved(_ subject: AnalysisSubject) async throws -> AnalysisState { state }
    public func generate(_ subject: AnalysisSubject, choice: AIProviderChoice) async throws -> AnalysisState { state }
}
