import Foundation

/// What the Stocks screener needs from the backend. A fake implements it in tests and previews.
public protocol ScreenerServicing: Sendable {
    func sectors(market: ResearchMarket) async throws -> [ResearchSector]
    func industries(sectorID: Int, market: ResearchMarket) async throws -> [ResearchSector]
    /// The saved screens of these filters, one per provider; never calls an AI provider.
    func saved(_ filters: ScreenerFilters) async throws -> [ScreenerResult]
    /// Asks a provider to screen. Uses its quota and waits for the list (up to about two minutes).
    func screen(_ filters: ScreenerFilters, choice: AIProviderChoice) async throws -> ScreenerResult
}

/// AI stock screens from folio-market-feed-svc (`/api/screener`); the sector lists are its research sectors.
public struct ScreenerService: ScreenerServicing {
    /// A screen is written while the request waits, so the usual 30 seconds are too short.
    static let screenTimeout: TimeInterval = 150

    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func sectors(market: ResearchMarket) async throws -> [ResearchSector] {
        try await client.get([ResearchSector].self, path: "/api/research/sectors", query: ["market": market.rawValue])
    }

    public func industries(sectorID: Int, market: ResearchMarket) async throws -> [ResearchSector] {
        try await client.get([ResearchSector].self, path: "/api/research/sectors/\(sectorID)/industries",
                             query: ["market": market.rawValue])
    }

    public func saved(_ filters: ScreenerFilters) async throws -> [ScreenerResult] {
        // POST because the filters are many; it only reads, so it never uses quota.
        try await client.post([ScreenerResult].self, path: "/api/screener/saved", body: filters)
    }

    public func screen(_ filters: ScreenerFilters, choice: AIProviderChoice) async throws -> ScreenerResult {
        try await client.post(ScreenerResult.self, path: "/api/screener", query: ["provider": choice.rawValue], body: filters,
                              timeout: Self.screenTimeout)
    }
}

/// Made-up screens for the demo data switch.
public struct DemoScreenerService: ScreenerServicing {
    public init() {}

    public func sectors(market: ResearchMarket) async throws -> [ResearchSector] {
        [ResearchSector(id: 1, name: "Technology"), ResearchSector(id: 2, name: "Energy")]
    }

    public func industries(sectorID: Int, market: ResearchMarket) async throws -> [ResearchSector] {
        [ResearchSector(id: 10, name: "Software"), ResearchSector(id: 11, name: "Hardware")]
    }

    private func result(_ filters: ScreenerFilters, provider: String) -> ScreenerResult {
        ScreenerResult(
            market: filters.market, provider: provider, model: "demo", generatedAt: Date(timeIntervalSince1970: 1_790_000_000),
            summary: "Made-up companies for demos.",
            stocks: [
                ScreenerStock(symbol: "NASDAQ:AAA", name: "Alpha Corp", sector: "Technology", industry: "Software",
                              marketCap: "Large cap", peRatio: 18.4, roePercent: 22, debtToEquity: 0.3, dividendYield: 1.2,
                              reason: "Steady growth with little debt."),
                ScreenerStock(symbol: "BBB", name: "Beta Ltd", sector: "Energy", marketCap: "Mid cap", peRatio: 11,
                              reason: "Cheap against its earnings."),
            ],
            notes: "Demo data, not advice.")
    }

    public func saved(_ filters: ScreenerFilters) async throws -> [ScreenerResult] { [result(filters, provider: "GEMINI")] }

    public func screen(_ filters: ScreenerFilters, choice: AIProviderChoice) async throws -> ScreenerResult {
        result(filters, provider: choice == .groq ? "GROQ" : choice == .claude ? "CLAUDE" : "GEMINI")
    }
}
