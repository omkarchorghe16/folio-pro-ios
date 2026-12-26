import Foundation
import Observation

/// A model an admin can choose for Claude.
public struct ClaudeModelOption: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let note: String

    public init(id: String, label: String, note: String) {
        self.id = id
        self.label = label
        self.note = note
    }
}

/// The admin's control of Claude (`GET` and `PUT /api/ai/providers/claude`). `configured` says an API key is set; the key is never sent.
public struct ClaudeSettings: Codable, Equatable, Sendable {
    public var enabled: Bool
    public let configured: Bool
    public var model: String
    public let models: [ClaudeModelOption]

    public init(enabled: Bool, configured: Bool, model: String, models: [ClaudeModelOption]) {
        self.enabled = enabled
        self.configured = configured
        self.model = model
        self.models = models
    }
}

public protocol AIProvidersServicing: Sendable {
    /// Admin only.
    func claudeSettings() async throws -> ClaudeSettings
    /// Admin only: switches Claude on or off and chooses its model.
    func updateClaude(enabled: Bool, model: String) async throws -> ClaudeSettings
}

public struct AIProvidersService: AIProvidersServicing {
    private struct Update: Encodable, Sendable {
        let enabled: Bool
        let model: String
    }

    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func claudeSettings() async throws -> ClaudeSettings {
        try await client.get(ClaudeSettings.self, path: "/api/ai/providers/claude")
    }

    public func updateClaude(enabled: Bool, model: String) async throws -> ClaudeSettings {
        try await client.put(ClaudeSettings.self, path: "/api/ai/providers/claude", body: Update(enabled: enabled, model: model))
    }
}

public final class DemoAIProvidersService: AIProvidersServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var stored = ClaudeSettings(
        enabled: true, configured: true, model: "claude-sonnet-5-5",
        models: [
            ClaudeModelOption(id: "claude-sonnet-5-5", label: "Sonnet 5.5", note: "Best quality for analyses"),
            ClaudeModelOption(id: "claude-haiku-5-5", label: "Haiku 5.5", note: "Faster and cheaper, a little less thorough"),
        ])

    public init() {}

    public func claudeSettings() async throws -> ClaudeSettings { lock.withLock { stored } }

    public func updateClaude(enabled: Bool, model: String) async throws -> ClaudeSettings {
        lock.withLock {
            stored.enabled = enabled
            stored.model = model
            return stored
        }
    }
}

/// The admin's Claude switch and model choice. Each change is saved at once; a refused save puts the old values back.
@MainActor @Observable
public final class ClaudeSettingsViewModel {
    public private(set) var settings: ClaudeSettings?
    public private(set) var isSaving = false
    public private(set) var error: String?
    public private(set) var message: String?
    private let service: any AIProvidersServicing

    public init(service: any AIProvidersServicing) {
        self.service = service
    }

    public func load() async {
        error = nil
        do {
            settings = try await service.claudeSettings()
        } catch {
            self.error = "The Claude settings could not be loaded. " + Self.reason(error)
        }
    }

    public func save(enabled: Bool, model: String) async {
        guard !isSaving else { return }
        isSaving = true
        error = nil
        message = nil
        defer { isSaving = false }
        do {
            settings = try await service.updateClaude(enabled: enabled, model: model)
            message = "Saved."
        } catch {
            self.error = "The Claude settings could not be saved. " + Self.reason(error)
        }
    }

    private static func reason(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}
