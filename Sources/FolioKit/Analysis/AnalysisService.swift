import Foundation

public enum AnalysisSubject: Hashable, Sendable {
    case stock(StockRef)
    case sector(id: Int, name: String, market: ResearchMarket)

    public var title: String {
        switch self {
        case let .stock(stock): stock.name.isEmpty ? stock.symbol : stock.name
        case let .sector(_, name, _): name
        }
    }

    /// The market whose stocks the analysis names.
    public var market: WatchlistMarket {
        switch self {
        case let .stock(stock): stock.market
        case let .sector(_, _, market): market == .us ? .us : .india
        }
    }
}

public enum AIProviderChoice: String, CaseIterable, Identifiable, Sendable {
    case auto = "AUTO", gemini = "GEMINI", groq = "GROQ"

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .auto: "Gemini, then Groq"
        case .gemini: "Gemini"
        case .groq: "Groq"
        }
    }
}

public struct SavedAnalysis: Decodable, Equatable, Sendable {
    public let provider: String
    public let model: String?
    /// Nil while it is still being written.
    public let generatedAt: Date?
    public let content: JSONValue

    public var providerName: String { AIProviderChoice(rawValue: provider)?.title ?? provider }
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
        }
        return try await client.get(AnalysisState.self, path: path(subject), query: query)
    }

    public func generate(_ subject: AnalysisSubject, choice: AIProviderChoice) async throws -> AnalysisState {
        var query = ["provider": choice.rawValue]
        var body: [String: String] = [:]
        switch subject {
        case let .stock(stock): body = ["symbol": stock.symbol, "name": stock.name]
        case let .sector(_, _, market): query["market"] = market.rawValue
        }
        return try await client.post(AnalysisState.self, path: path(subject), query: query, body: body)
    }

    private func path(_ subject: AnalysisSubject) -> String {
        switch subject {
        case let .stock(stock): "/api/stocks/\(stock.market == .us ? "us" : "india")/analysis"
        case let .sector(id, _, _): "/api/research/sectors/\(id)/analyses"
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
                "risks": .array([.object(["title": .string("Demo risk"), "level": .string("LOW")])]),
            ]))])
    }

    public func saved(_ subject: AnalysisSubject) async throws -> AnalysisState { state }
    public func generate(_ subject: AnalysisSubject, choice: AIProviderChoice) async throws -> AnalysisState { state }
}
