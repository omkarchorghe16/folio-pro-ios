import Foundation

/// The two markets the research pages cover.
public enum ResearchMarket: String, CaseIterable, Codable, Sendable, Identifiable {
    case us = "US"
    case india = "INDIA"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .us: "US"
        case .india: "India"
        }
    }

    /// The lower-case segment of the portfolio API's paths (`.../favorite-sectors/us`).
    var pathSegment: String { self == .india ? "india" : "us" }
}

/// One research sector from folio-market-feed-svc (`GET /api/research/sectors`).
public struct ResearchSector: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let description: String?
    public let builtIn: Bool
    /// Which AI providers have a saved analysis (`GEMINI`, `GROQ`).
    public let savedProviders: [String]
    /// When the newest saved analysis was written; nil without one.
    public let lastGeneratedAt: Date?

    public init(
        id: Int, name: String, description: String? = nil, builtIn: Bool = true,
        savedProviders: [String] = [], lastGeneratedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.builtIn = builtIn
        self.savedProviders = savedProviders
        self.lastGeneratedAt = lastGeneratedAt
    }

    /// The name or the description contains the text (any case); an empty text matches every sector.
    public func matches(_ query: String) -> Bool {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty || name.localizedCaseInsensitiveContains(text) || description?.localizedCaseInsensitiveContains(text) == true
    }

    public var hasSavedAnalysis: Bool { !savedProviders.isEmpty }

    /// `["Gemini", "Groq"]` for the providers with a saved analysis; an unknown provider is shown as sent.
    public var providerLabels: [String] {
        savedProviders.map { provider in
            switch provider.uppercased() {
            case "GEMINI": "Gemini"
            case "GROQ": "Groq"
            case "CLAUDE": "Claude"
            default: provider.capitalized
            }
        }
    }
}

/// One industry of a sector (`GET /api/research/sectors/{id}/industries`), with its own analyses.
public typealias ResearchIndustry = ResearchSector
