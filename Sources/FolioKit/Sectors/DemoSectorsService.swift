import Foundation

/// Built-in sample sectors for previews, demos and UI tests: no network.
public struct DemoSectorsService: SectorsServicing {
    public init() {}

    public func listSectors(market: ResearchMarket) async throws -> [ResearchSector] {
        Self.sectors
    }

    public func industries(market: ResearchMarket, sectorID: Int) async throws -> [ResearchIndustry] {
        [ResearchIndustry(id: 11, name: "Example industry", description: "A made-up part of the sector", savedProviders: ["GEMINI"]),
         ResearchIndustry(id: 12, name: "Second industry", description: "Another made-up part")]
    }

    public func favoriteSectorIDs(market: ResearchMarket) async throws -> Set<Int> { [1, 3] }

    public func sectorOrder(market: ResearchMarket) async throws -> [Int] { [3, 1, 2, 4] }

    public func setFavorite(market: ResearchMarket, sectorID: Int, isFavorite: Bool) async throws {}
    public func saveSectorOrder(market: ResearchMarket, ids: [Int]) async throws {}

    public static let sectors: [ResearchSector] = [
        ResearchSector(id: 1, name: "Aerospace & Defence", description: "Aircraft, defence systems and their suppliers",
                       savedProviders: ["GEMINI"], lastGeneratedAt: Date(timeIntervalSince1970: 1_764_448_535)),
        ResearchSector(id: 2, name: "Agriculture & Fertilizers", description: "Seeds, fertilisers, crop protection and farm equipment"),
        ResearchSector(id: 3, name: "Artificial Intelligence", description: "AI models, platforms and the infrastructure behind them",
                       savedProviders: ["GEMINI", "GROQ"], lastGeneratedAt: Date(timeIntervalSince1970: 1_764_000_000)),
        ResearchSector(id: 4, name: "Banks", description: "Retail, commercial and investment banking"),
    ]
}
