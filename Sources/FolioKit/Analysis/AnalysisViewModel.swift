import Foundation
import Observation

/// The saved analyses of one stock or sector, and asking for a new one.
@MainActor @Observable
public final class AnalysisViewModel {
    public enum State: Equatable, Sendable {
        case loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .loading
    public private(set) var analyses: [SavedAnalysis] = []
    public private(set) var isWriting = false
    /// Why the last request gave nothing.
    public private(set) var message: String?
    public var provider: String?

    public let subject: AnalysisSubject
    private let service: any AnalysisServicing
    private let pollDelay: Duration
    private let pollLimit: Int

    public init(subject: AnalysisSubject, service: any AnalysisServicing,
                pollDelay: Duration = .seconds(3), pollLimit: Int = 400) {
        self.subject = subject
        self.service = service
        self.pollDelay = pollDelay
        self.pollLimit = pollLimit
    }

    public var shown: SavedAnalysis? { analyses.first { $0.provider == provider } ?? analyses.first }

    public var sections: [ReportSection] {
        guard let shown else { return [] }
        let fixed: [ReportSection] = switch subject {
        case .stock: AnalysisReport.stock(shown.content)
        case .sector: AnalysisReport.sector(shown.content)
        case .etf: AnalysisReport.etf(shown.content)
        case .etfType: AnalysisReport.etfType(shown.content)
        case .coin, .coinGroup: AnalysisReport.crypto(shown.content)
        case .fund, .fundCategory: AnalysisReport.mutualFund(shown.content)
        case .ipo: AnalysisReport.ipo(shown.content)
        }
        // Only stocks, ETFs and sectors carry the open sections and news.
        switch subject {
        case .stock, .sector, .etf: return fixed + AnalysisReport.openSections(shown.content, after: fixed)
        default: return fixed
        }
    }

    public func load() async {
        if analyses.isEmpty { state = .loading }
        do {
            try await follow(try await service.saved(subject))
        } catch is CancellationError {
            isWriting = false
        } catch {
            isWriting = false
            if analyses.isEmpty { state = .failed(Self.message(error)) } else { message = Self.message(error) }
        }
    }

    public func generate(_ choice: AIProviderChoice) async {
        guard !isWriting else { return }
        isWriting = true
        message = nil
        do {
            try await follow(try await service.generate(subject, choice: choice))
        } catch is CancellationError {
            isWriting = false
        } catch {
            isWriting = false
            message = Self.message(error)
        }
    }

    /// Shows the state and asks again while a provider is writing.
    private func follow(_ first: AnalysisState) async throws {
        var current = first
        for attempt in 0...pollLimit {
            analyses = current.analyses
            state = .loaded
            isWriting = !current.pending.isEmpty && attempt < pollLimit
            if let failures = current.failures, !failures.isEmpty {
                message = failures.map(\.message).joined(separator: " ")
            }
            guard isWriting else { return }
            try await Task.sleep(for: pollDelay)
            current = try await service.saved(subject)
        }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}
