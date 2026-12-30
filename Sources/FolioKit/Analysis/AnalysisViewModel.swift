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

    public var shown: SavedAnalysis? { AIAnswers.latest(analyses, generatedAt: \.generatedAt) }

    public var sections: [ReportSection] {
        guard let parts else { return [] }
        return AnalysisReport.arrange(parts.fixed, open: parts.open, by: order)
    }

    /// The shown analysis before it is put in order; nil without one.
    var parts: AnalysisParts? {
        guard let shown else { return nil }
        let fixed: [ReportSection] = switch subject {
        case .stock: AnalysisReport.stock(shown.content, market: subject.market)
        case .sector, .industry: AnalysisReport.sector(shown.content)
        case .etf: AnalysisReport.etf(shown.content)
        case .etfType: AnalysisReport.etfType(shown.content)
        case .coin, .coinGroup: AnalysisReport.crypto(shown.content)
        case .fund, .fundCategory: AnalysisReport.mutualFund(shown.content)
        case .ipo: AnalysisReport.ipo(shown.content)
        }
        return AnalysisParts(fixed: fixed, open: hasOpenParts ? AnalysisReport.openSections(shown.content, after: fixed) : [])
    }

    /// Only stocks, ETFs and sectors carry the open sections and news.
    private var hasOpenParts: Bool {
        switch subject {
        case .stock, .sector, .industry, .etf: true
        default: false
        }
    }

    /// The reading order of this kind of analysis.
    var order: [AnalysisReport.Place] {
        switch subject {
        case .stock: AnalysisReport.stockOrder
        case .sector, .industry: AnalysisReport.sectorOrder
        case .etf: AnalysisReport.etfOrder
        case .etfType: AnalysisReport.etfTypeOrder
        case .coin, .coinGroup: AnalysisReport.cryptoOrder
        case .fund, .fundCategory: AnalysisReport.mutualFundOrder
        case .ipo: AnalysisReport.ipoOrder
        }
    }

    /// The shown analysis as plain text for the share sheet: the title, who wrote it and when, then each section with its points,
    /// and the reminder that it is AI text and no advice. Nil when there is nothing to share.
    public var shareText: String? {
        guard let shown, !sections.isEmpty else { return nil }
        var lines = [subject.title, "Written by \(shown.providerName)" + (shown.generatedAt.map { " on " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "")]
        for section in sections {
            lines.append("")
            lines.append(section.title.uppercased())
            for line in section.lines {
                let facts = line.facts.map(\.display).joined(separator: ", ")
                let head = [line.title, facts.isEmpty ? nil : "(\(facts))"].compactMap { $0 }.joined(separator: " ")
                let body = [head.isEmpty ? nil : head, line.text.isEmpty ? nil : line.text].compactMap { $0 }.joined(separator: ": ")
                if !body.isEmpty { lines.append("- " + body) }
            }
        }
        lines.append("")
        lines.append("AI-generated from the model's training data, not live market data. Not investment advice.")
        return lines.joined(separator: "\n")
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

    public func generate() async {
        guard !isWriting else { return }
        isWriting = true
        message = nil
        do {
            try await follow(try await service.generate(subject))
        } catch is CancellationError {
            isWriting = false
        } catch {
            isWriting = false
            message = AIAnswers.withoutProviderNames(Self.message(error))
        }
    }

    /// Shows the state and asks again while a provider is writing.
    private func follow(_ first: AnalysisState) async throws {
        var current = first
        for attempt in 0...pollLimit {
            analyses = current.analyses
            state = .loaded
            isWriting = !current.pending.isEmpty && attempt < pollLimit
            // While the next provider is writing, the first one's failure is no news yet.
            if !isWriting, let failures = current.failures, !failures.isEmpty {
                message = AIAnswers.failureMessage(failures.map(\.message), hasSaved: !analyses.isEmpty)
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
