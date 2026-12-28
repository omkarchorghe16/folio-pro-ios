import Foundation
import Observation

/// Something that went wrong with the services. `endedAt` is nil while it goes on; `unread` says it began after this admin last looked.
public struct AdminAlert: Decodable, Equatable, Identifiable, Sendable {
    public let kind: String
    public let severity: String
    public let subject: String?
    public let title: String
    public let advice: String?
    public let startedAt: Date
    public let endedAt: Date?
    public let unread: Bool

    public var id: String { "\(kind) \(subject ?? "") \(startedAt.timeIntervalSince1970)" }
    public var isCritical: Bool { severity == "critical" }
}

/// The alerts of the last seven days. `available` is false when the checks themselves cannot be read.
public struct AdminAlerts: Decodable, Equatable, Sendable {
    public struct Backup: Decodable, Equatable, Sendable {
        public let finishedAt: Date
        public let sizeBytes: Double
    }

    public let checkedAt: Date?
    public let available: Bool
    public let unread: Int
    public let lastBackup: Backup?
    public let alerts: [AdminAlert]
}

/// One scheduled job with its switch. The last run is nil until it ran by its schedule.
public struct ScheduledJob: Decodable, Equatable, Identifiable, Sendable {
    public let job: String
    public let title: String
    public let schedule: String
    public let description: String
    public let enabled: Bool
    public let lastRunAt: Date?
    public let lastRunOk: Bool?
    public var id: String { job }
}

/// An AI provider with the admin's switch. `configured` says it has an API key.
public struct AIProviderSwitch: Decodable, Equatable, Identifiable, Sendable {
    public let provider: String
    public let name: String
    public let paid: Bool
    public let enabled: Bool
    public let configured: Bool
    public var id: String { provider }
}

/// Requests sent to the AI providers. A provider's own limit is missing until it reports one.
public struct AIUsage: Decodable, Equatable, Sendable {
    public struct Provider: Decodable, Equatable, Identifiable, Sendable {
        public let provider: String
        public let appRequests: Int
        public let appLimit: Int?
        public let models: [Model]
        public var id: String { provider }
    }

    public struct Model: Decodable, Equatable, Identifiable, Sendable {
        public let model: String
        public let requests: Int
        public let refused: Int?
        public let dailyLimit: Int?
        public let remaining: Int?
        public let limitReachedAt: Date?
        public var id: String { model }

        /// "12 today, 988 of 1,000 left".
        public var summary: String {
            var parts = ["\(requests.formatted()) today"]
            if let remaining, let dailyLimit { parts.append("\(remaining.formatted()) of \(dailyLimit.formatted()) left") }
            if let refused, refused > 0 { parts.append("\(refused.formatted()) refused") }
            return parts.joined(separator: ", ")
        }
    }

    public let resetsAt: Date?
    public let providers: [Provider]
}

public protocol AdminOperationsServicing: Sendable {
    func alerts() async throws -> AdminAlerts
    func markAlertsSeen() async throws
    func jobs() async throws -> [ScheduledJob]
    /// Answers every job as it now stands.
    func setJob(_ job: String, enabled: Bool) async throws -> [ScheduledJob]
    func usage() async throws -> AIUsage
    func switches() async throws -> [AIProviderSwitch]
    func setProvider(_ provider: String, enabled: Bool) async throws
}

/// Admin only: alerts from folio-accounts-api, the job and AI provider switches and the AI usage from folio-market-feed-svc.
public struct AdminOperationsService: AdminOperationsServicing {
    private struct Switch: Encodable, Sendable { let enabled: Bool }
    private struct Nothing: Encodable, Sendable {}

    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func alerts() async throws -> AdminAlerts {
        try await client.get(AdminAlerts.self, path: "/api/v1/admin/alerts")
    }

    public func markAlertsSeen() async throws {
        try await client.post(path: "/api/v1/admin/alerts/seen", body: Nothing())
    }

    public func jobs() async throws -> [ScheduledJob] {
        try await client.get([ScheduledJob].self, path: "/api/jobs")
    }

    public func setJob(_ job: String, enabled: Bool) async throws -> [ScheduledJob] {
        try await client.put([ScheduledJob].self, path: "/api/jobs/\(job)", body: Switch(enabled: enabled))
    }

    public func usage() async throws -> AIUsage {
        try await client.get(AIUsage.self, path: "/api/ai/providers/usage")
    }

    public func switches() async throws -> [AIProviderSwitch] {
        try await client.get([AIProviderSwitch].self, path: "/api/ai/providers/switches")
    }

    public func setProvider(_ provider: String, enabled: Bool) async throws {
        try await client.put(path: "/api/ai/providers/switches/\(provider)", body: Switch(enabled: enabled))
    }
}

/// Alerts, job switches or AI providers: what was read, and a change that is saved at once.
@MainActor @Observable
public final class AdminOperationsViewModel {
    public private(set) var alerts: AdminAlerts?
    public private(set) var jobs: [ScheduledJob]?
    public private(set) var usage: AIUsage?
    public private(set) var providers: [AIProviderSwitch]?
    public private(set) var isSaving = false
    public private(set) var error: String?
    private let service: any AdminOperationsServicing

    public init(service: any AdminOperationsServicing) {
        self.service = service
    }

    public func loadAlerts() async {
        await attempt("The alerts could not be loaded. ") { self.alerts = try await self.service.alerts() }
    }

    public func markAlertsSeen() async {
        await attempt("The alerts could not be marked as seen. ") {
            try await self.service.markAlertsSeen()
            self.alerts = try await self.service.alerts()
        }
    }

    public func loadJobs() async {
        await attempt("The scheduled jobs could not be loaded. ") { self.jobs = try await self.service.jobs() }
    }

    public func setJob(_ job: ScheduledJob, enabled: Bool) async {
        await save("\(job.title) was not changed. ") { self.jobs = try await self.service.setJob(job.job, enabled: enabled) }
    }

    public func loadProviders() async {
        await attempt("The AI providers could not be loaded. ") {
            self.providers = try await self.service.switches()
            self.usage = try await self.service.usage()
        }
    }

    public func setProvider(_ provider: AIProviderSwitch, enabled: Bool) async {
        await save("\(provider.name) was not changed. ") {
            try await self.service.setProvider(provider.provider, enabled: enabled)
            self.providers = try await self.service.switches()
        }
    }

    private func save(_ failure: String, _ change: () async throws -> Void) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        await attempt(failure, change)
    }

    private func attempt(_ failure: String, _ work: () async throws -> Void) async {
        error = nil
        do {
            try await work()
        } catch is CancellationError {
            return
        } catch {
            self.error = failure + AdminViewModel.message(error)
        }
    }
}

public final class DemoAdminOperationsService: AdminOperationsServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var isJobOn = false
    private var isGroqOn = true
    private var isSeen = false

    public init() {}

    public func alerts() async throws -> AdminAlerts {
        let isSeen = lock.withLock { self.isSeen }
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        return AdminAlerts(checkedAt: start, available: true, unread: isSeen ? 0 : 1,
                           lastBackup: .init(finishedAt: start, sizeBytes: 52_000_000),
                           alerts: [AdminAlert(kind: "PROVIDER", severity: "warning", subject: "demo", title: "A demo data provider keeps failing",
                                               advice: "Made-up advice.", startedAt: start, endedAt: nil, unread: !isSeen)])
    }

    public func markAlertsSeen() async throws { lock.withLock { isSeen = true } }

    public func jobs() async throws -> [ScheduledJob] {
        let isOn = lock.withLock { isJobOn }
        return [ScheduledJob(job: "DEMO_JOB", title: "Demo nightly job", schedule: "Daily 06:00", description: "A made-up job.",
                             enabled: isOn, lastRunAt: nil, lastRunOk: nil)]
    }

    public func setJob(_ job: String, enabled: Bool) async throws -> [ScheduledJob] {
        lock.withLock { isJobOn = enabled }
        return try await jobs()
    }

    public func usage() async throws -> AIUsage {
        AIUsage(resetsAt: nil, providers: [.init(provider: "GROQ", appRequests: 12, appLimit: 200, models: [
            .init(model: "demo-model", requests: 12, refused: 0, dailyLimit: 1000, remaining: 988, limitReachedAt: nil)])])
    }

    public func switches() async throws -> [AIProviderSwitch] {
        [AIProviderSwitch(provider: "GROQ", name: "Groq", paid: false, enabled: lock.withLock { isGroqOn }, configured: true)]
    }

    public func setProvider(_ provider: String, enabled: Bool) async throws { lock.withLock { isGroqOn = enabled } }
}
