import Foundation

public struct PromptSummary: Decodable, Equatable, Identifiable, Sendable {
    public let key: String
    public let title: String
    public let description: String?
    /// A prompt saved from a UI replaces the text file.
    public let saved: Bool
    public let updatedAt: Date?
    public var id: String { key }

    public init(key: String, title: String, description: String? = nil, saved: Bool = false, updatedAt: Date? = nil) {
        self.key = key
        self.title = title
        self.description = description
        self.saved = saved
        self.updatedAt = updatedAt
    }
}

public struct PromptDetail: Decodable, Equatable, Sendable {
    public let key: String
    public let saved: Bool
    public let content: String
    /// IN_SYNC, DIFFERENT or UNAVAILABLE.
    public let fileStatus: String?
    public let fileName: String?
    public let placeholders: [String]?
    public let groqCharacterLimit: Int?

    public init(key: String, saved: Bool, content: String, fileStatus: String? = nil, fileName: String? = nil,
                placeholders: [String]? = nil, groqCharacterLimit: Int? = nil) {
        self.key = key
        self.saved = saved
        self.content = content
        self.fileStatus = fileStatus
        self.fileName = fileName
        self.placeholders = placeholders
        self.groqCharacterLimit = groqCharacterLimit
    }
}

public protocol AdminServicing: Sendable {
    /// The answer as text.
    func run(_ action: AdminAction) async throws -> String
    func prompts() async throws -> [PromptSummary]
    func prompt(key: String) async throws -> PromptDetail
    func save(key: String, content: String) async throws -> PromptDetail
    /// Removes the saved prompt and answers the text then in use.
    func deleteSaved(key: String) async throws -> PromptDetail
}

public struct AdminService: AdminServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func run(_ action: AdminAction) async throws -> String {
        let data = try await client.run(method: action.method, path: action.path, query: action.query)
        guard !data.isEmpty else { return "(empty response)" }
        if let object = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) {
            return String(decoding: pretty, as: UTF8.self)
        }
        return String(decoding: data, as: UTF8.self)
    }

    public func prompts() async throws -> [PromptSummary] {
        try await client.get([PromptSummary].self, path: "/api/prompts")
    }

    public func prompt(key: String) async throws -> PromptDetail {
        try await client.getFresh(PromptDetail.self, path: "/api/prompts/\(key)")
    }

    public func save(key: String, content: String) async throws -> PromptDetail {
        try await client.put(PromptDetail.self, path: "/api/prompts/\(key)", body: ["content": content])
    }

    public func deleteSaved(key: String) async throws -> PromptDetail {
        try await client.delete(PromptDetail.self, path: "/api/prompts/\(key)")
    }
}

public struct DemoAdminService: AdminServicing {
    public init() {}

    public func run(_ action: AdminAction) async throws -> String { "Demo data: nothing was run." }
    public func prompts() async throws -> [PromptSummary] {
        [PromptSummary(key: "stock-analysis", title: "Stock analysis", description: "Demo prompt")]
    }
    public func prompt(key: String) async throws -> PromptDetail {
        PromptDetail(key: key, saved: false, content: "Describe {symbol}.", placeholders: ["{symbol}"], groqCharacterLimit: 1000)
    }
    public func save(key: String, content: String) async throws -> PromptDetail {
        PromptDetail(key: key, saved: true, content: content)
    }
    public func deleteSaved(key: String) async throws -> PromptDetail { try await prompt(key: key) }
}
