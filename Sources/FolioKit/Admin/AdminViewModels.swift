import Foundation
import Observation

/// The Admin screen: the actions with their latest results, and the prompts grouped as on the web.
@MainActor @Observable
public final class AdminViewModel {
    public private(set) var prompts: [PromptSummary] = []
    public private(set) var promptError: String?
    public private(set) var results: [String: AdminResult] = [:]
    public private(set) var running: Set<String> = []

    public let service: any AdminServicing

    public init(service: any AdminServicing) {
        self.service = service
    }

    private static let groups: [(String, [String])] = [
        ("Stocks", ["stock-analysis", "sector-analysis", "ipo-analysis"]),
        ("ETFs", ["etf-analysis", "etf-type-analysis"]),
        ("Mutual funds", ["mf-category-analysis", "mf-fund-analysis"]),
        ("Crypto", ["crypto-analysis"]),
    ]

    public var promptGroups: [(title: String, prompts: [PromptSummary])] {
        let known = Set(Self.groups.flatMap(\.1))
        let named = Self.groups.map { title, keys in
            (title: title, prompts: keys.compactMap { key in prompts.first { $0.key == key } })
        }
        return (named + [(title: "Other", prompts: prompts.filter { !known.contains($0.key) })]).filter { !$0.prompts.isEmpty }
    }

    public func loadPrompts() async {
        promptError = nil
        do {
            prompts = try await service.prompts()
        } catch is CancellationError {
            return
        } catch {
            promptError = "The AI prompts could not be loaded. " + Self.message(error)
        }
    }

    /// The caller has confirmed. A second tap while running does nothing.
    public func run(_ action: AdminAction) async {
        guard running.insert(action.id).inserted else { return }
        defer { running.remove(action.id) }
        results[action.id] = nil
        do {
            let text = try await service.run(action)
            results[action.id] = AdminResult(succeeded: true, text: String(text.prefix(4000)), finished: .now)
        } catch is CancellationError {
            return
        } catch {
            var text = Self.message(error)
            // A job can outlast the request; say so rather than suggest it did not run.
            if action.isJob, case APIError.network = error { text += " The job may still be running." }
            results[action.id] = AdminResult(succeeded: false, text: text, finished: .now)
        }
    }

    static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

/// One prompt being edited.
@MainActor @Observable
public final class PromptEditorViewModel {
    /// The backend's limit.
    public static let maximum = 100_000

    public var text = ""
    public private(set) var detail: PromptDetail?
    public private(set) var isBusy = false
    public private(set) var errorText: String?
    public private(set) var note: String?

    public let summary: PromptSummary
    private let service: any AdminServicing

    public init(summary: PromptSummary, service: any AdminServicing) {
        self.summary = summary
        self.service = service
    }

    public var isEdited: Bool { detail.map { text != $0.content } ?? false }
    public var canSave: Bool {
        !isBusy && isEdited && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.count <= Self.maximum
    }
    public var isTooLongForGroq: Bool { detail?.groqCharacterLimit.map { text.count > $0 } ?? false }

    public func load() async {
        await perform("The prompt could not be loaded. ", note: nil) { try await self.service.prompt(key: self.summary.key) }
    }

    public func save() async {
        guard canSave else { return }
        let content = text
        await perform("The prompt could not be saved. ", note: "Saved.") {
            try await self.service.save(key: self.summary.key, content: content)
        }
    }

    public func deleteSaved() async {
        guard !isBusy, detail?.saved == true else { return }
        await perform("The saved prompt could not be deleted. ", note: "Deleted. The text below is now in use.") {
            try await self.service.deleteSaved(key: self.summary.key)
        }
    }

    /// Shows the answer's text; a failure leaves what was typed.
    private func perform(_ failure: String, note success: String?, _ request: () async throws -> PromptDetail) async {
        isBusy = true
        defer { isBusy = false }
        errorText = nil
        note = nil
        do {
            let answer = try await request()
            detail = answer
            text = answer.content
            note = success
        } catch is CancellationError {
            return
        } catch {
            errorText = failure + AdminViewModel.message(error)
        }
    }
}
