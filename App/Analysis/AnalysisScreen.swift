import FolioKit
import SwiftUI

/// The AI analyses of a stock or sector: read, listen, ask for a new one, and open a stock it names.
struct AnalysisScreen: View {
    let subject: AnalysisSubject
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAnalysisService() {
            AnalysisContent(model: AnalysisViewModel(subject: subject, service: service))
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct AnalysisContent: View {
    @State private var model: AnalysisViewModel
    @State private var reader = SpeechReader()
    @State private var opened: StockRef?
    @State private var saving: SaveRequest?
    @Environment(AppEnvironmentModel.self) private var environment

    init(model: @autoclosure @escaping () -> AnalysisViewModel) {
        _model = State(wrappedValue: model())
    }

    var body: some View {
        content
            .background(Theme.background)
            .navigationTitle(model.subject.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let stock = subjectStock {
                    ToolbarItem(placement: .topBarTrailing) {
                        AddToWatchlistButton(stock: stock) { saving = SaveRequest(stock: stock) }
                    }
                }
                if let text = model.shareText {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: text, subject: Text(model.subject.title)) {
                            Label("Share this analysis", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { generateMenu }
            }
            .saveToWatchlistPopup($saving)
            .task { await environment.refreshClaude() }
            .task { await model.load() }
            .navigationDestination(item: $opened) { StockScreen(stock: $0) }
            .onDisappear { reader.stop() }
            .onChange(of: model.shown) { reader.stop() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView("Loading the analysis…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message):
            ContentUnavailableView {
                Label("Analysis unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
            }
        case .loaded:
            report
        }
    }

    private var report: some View {
        List {
            Section {
                if model.isWriting { ProgressView("Writing the analysis…") }
                if let message = model.message {
                    Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                }
                if let shown = model.shown {
                    if model.analyses.count > 1 {
                        Picker("Written by", selection: Binding(get: { shown.provider }, set: { model.provider = $0 })) {
                            ForEach(model.analyses, id: \.provider) { Text($0.providerName).tag($0.provider) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Text(caption(shown)).font(.caption).foregroundStyle(Theme.muted)
                    listenControls
                } else if !model.isWriting {
                    Text("No saved analysis yet. Use Generate to ask for one.").foregroundStyle(Theme.muted)
                }
            }
            .listRowBackground(Theme.panel)

            // An ETF opens here first; its price and figures are one tap away.
            if case let .etf(etf, _) = model.subject {
                Section {
                    Button("Price and figures", systemImage: "chart.line.uptrend.xyaxis") { opened = etf }
                        .listRowBackground(Theme.panel)
                }
            }

            ForEach(model.sections) { section in
                Section {
                    ForEach(section.lines) { line in
                        row(line).listRowBackground(reader.lineID == line.id ? Theme.primary.opacity(0.25) : Theme.panel)
                    }
                } header: {
                    Text(section.title).font(.headline).textCase(nil).foregroundStyle(Theme.text)
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    /// The stock or ETF the analysis is about, which can be saved to a watchlist.
    private var subjectStock: StockRef? {
        switch model.subject {
        case let .stock(stock): stock
        case let .etf(etf, _): etf
        default: nil
        }
    }

    private func caption(_ analysis: SavedAnalysis) -> String {
        let when = analysis.generatedAt.map { " · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? ""
        return "\(analysis.providerName)\(when). AI-generated estimates, can be wrong."
    }

    private var listenControls: some View {
        HStack {
            if reader.playback == .playing {
                Button("Pause", systemImage: "pause.fill") { reader.pause() }
            } else {
                Button(reader.playback == .paused ? "Resume" : "Listen", systemImage: "speaker.wave.2.fill") {
                    reader.play(AnalysisReport.narration(subject: model.subject.title, sections: model.sections))
                }
            }
            if reader.playback != .idle {
                Button("Stop", systemImage: "stop.fill") { reader.stop() }
            }
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder private func row(_ line: ReportLine) -> some View {
        let text = VStack(alignment: .leading, spacing: 8) {
            if let title = line.title { Text(title).font(.headline) }
            if !line.facts.isEmpty { FactChips(facts: line.facts) }
            if !line.text.isEmpty {
                ForEach(Array(line.text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph).font(.body).foregroundStyle(line.title == nil ? Theme.text : Theme.muted.opacity(0.95))
                }
            }
        }
        .padding(.vertical, 4)
        if let symbol = line.symbol {
            let stock = StockRef(market: model.subject.market, symbol: symbol, name: line.title ?? symbol)
            HStack {
                Button { opened = stock } label: {
                    HStack {
                        text
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens \(symbol)")
                AddToWatchlistButton(stock: stock) { saving = SaveRequest(stock: stock) }
            }
        } else {
            text
        }
    }

    private var generateMenu: some View {
        Menu {
            Section(environment.claude.isAvailable ? "Claude costs money for every analysis" : "Uses the provider's quota") {
                ForEach(environment.providerChoices) { choice in
                    Button(choice.title(claudeFirst: environment.claude.isAvailable)) { Task { await model.generate(choice) } }
                }
            }
        } label: {
            Label("Generate", systemImage: "sparkles")
        }
        .disabled(model.isWriting)
    }
}

#Preview {
    NavigationStack { AnalysisScreen(subject: .stock(StockRef(market: .us, symbol: "AAA", name: "Alpha Corp"))) }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}
