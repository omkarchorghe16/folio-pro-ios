import Testing
@testable import FolioKit

struct SectorOrderingTests {
    private func sector(_ id: Int) -> ResearchSector { ResearchSector(id: id, name: "S\(id)") }

    @Test func favoritesComeFirstEachInTheSavedOrder() {
        let sectors = [1, 2, 3, 4, 5].map(sector)
        let arranged = SectorOrdering.arrange(sectors, favorites: [2, 5], order: [5, 4, 3, 2, 1])
        #expect(arranged.map(\.id) == [5, 2, 4, 3, 1])
    }

    @Test func sectorsTheOrderDoesNotNameFollowInTheGivenOrder() {
        let sectors = [9, 1, 8, 2].map(sector)
        let arranged = SectorOrdering.arrange(sectors, favorites: [], order: [2, 1])
        #expect(arranged.map(\.id) == [2, 1, 9, 8])
    }

    @Test func noOrderKeepsTheGivenOrder() {
        let sectors = [3, 1, 2].map(sector)
        #expect(SectorOrdering.arrange(sectors, favorites: [], order: []).map(\.id) == [3, 1, 2])
    }

    @Test func aRepeatedIdInTheOrderUsesItsFirstPlace() {
        let sectors = [1, 2].map(sector)
        #expect(SectorOrdering.arrange(sectors, favorites: [], order: [2, 1, 2]).map(\.id) == [2, 1])
    }
}

struct ResearchSectorTests {
    @Test func providersAreLabelledForPeople() {
        let sector = ResearchSector(id: 1, name: "A", savedProviders: ["GEMINI", "GROQ", "CLAUDE"])
        #expect(sector.providerLabels == ["Gemini", "Groq", "Claude"])
        #expect(sector.hasSavedAnalysis)
        #expect(!ResearchSector(id: 2, name: "B").hasSavedAnalysis)
    }
}
