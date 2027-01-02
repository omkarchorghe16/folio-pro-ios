import FolioKit
import SwiftUI

/// The AI analyses of a stock or sector: read, listen, ask for a new one, and open a stock it names.
struct AnalysisScreen: View {
    let subject: AnalysisSubject
    /// What belongs to the subject, listed while it has no analysis.
    var related: [AnalysisSubject] = []
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAnalysisService() {
            AnalysisContent(model: AnalysisViewModel(subject: subject, service: service), related: related)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct AnalysisContent: View {
    @State private var model: AnalysisViewModel
    @State private var reader = SpeechReader()
    @State private var opened: StockRef?
    @State private var openedSubject: AnalysisSubject?
    @AppStorage("folio.readingSpeed") private var speed = 1.0
    @State private var saving: SaveRequest?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppEnvironmentModel.self) private var environment

    private let related: [AnalysisSubject]

    init(model: @autoclosure @escaping () -> AnalysisViewModel, related: [AnalysisSubject]) {
        self.related = related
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
                    ToolbarItem(placement: .topBarTrailing) { AnalysisShareMenu(text: text, pdf: pdf) }
                }
                ToolbarItem(placement: .topBarTrailing) { fetchButton }
            }
            .saveToWatchlistPopup($saving)
            .task { await model.load() }
            .navigationDestination(item: $opened) { StockScreen(stock: $0) }
            .navigationDestination(item: $openedSubject) { AnalysisScreen(subject: $0) }
            .onDisappear { reader.stop() }
            .onChange(of: model.shown) { reader.stop() }
            // The voice cannot change its speed in the middle of a text.
            .onChange(of: speed) { reader.stop() }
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
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        case .loaded:
            report
        }
    }

    private var report: some View {
        ScrollViewReader { scroller in reportList.followsReading(reader, sections: model.sections, scroller: scroller, reduceMotion: reduceMotion) }
    }

    private var reportList: some View {
        List {
            Section {
                if model.isWriting { ProgressView("Writing the analysis…") }
                if let message = model.message {
                    Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                }
                if let shown = model.shown {
                    Text(caption(shown)).font(.caption).foregroundStyle(Theme.muted)
                    if let fetchBlock { Text(fetchBlock).font(.caption).foregroundStyle(Theme.muted) }
                    listenControls
                }
            }
            .compactRow()

            if model.shown == nil, !model.isWriting {
                NoAnalysisSection(subject: model.subject, related: related) {
                    Task { await model.generate() }
                } open: {
                    openedSubject = $0
                }
            }

            if let stock = subjectStock {
                Section {
                    ResearchIcons(symbol: stock.symbol, links: ResearchLinks.links(market: stock.market, symbol: stock.symbol, name: stock.name,
                                                                                   exchange: nil, isEtf: isEtf))
                        .compactRow()
                    // An ETF opens here first; its price and figures are one tap away.
                    if isEtf {
                        Button("Price and figures", systemImage: "chart.line.uptrend.xyaxis") { opened = stock }.compactRow()
                    }
                }
            }

            // Without an analysis the section above lists them.
            if case let .sector(id, name, market) = model.subject, model.shown != nil || model.isWriting {
                Section { IndustriesLink(sectorID: id, sectorName: name, market: market) }
            }

            ForEach(model.sections) { section in
                Section {
                    if let chart = section.chart {
                        ReportChartView(chart: chart, readLine: lineRead(in: chart))
                            .padding(.vertical, 6)
                            .compactRow(background: lineRead(in: chart) != nil ? Theme.reading : Theme.panel)
                            .id(ChartRowID(section: section.title))
                    }
                    ForEach(section.rows) { line in
                        let tone = section.tone(of: line)
                        row(line, tone: tone)
                            // Given to compactRow: a background set after it would not show.
                            .compactRow(background: reader.lineID == line.id ? Theme.reading : tone.map(Theme.tint(of:)) ?? Theme.panel)
                    }
                } header: {
                    AnalysisSectionHeader(section: section, reader: reader)
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    /// The name of the point being read, when the chart stands for that line.
    private func lineRead(in chart: ReportChart) -> String? {
        guard let id = reader.lineID, chart.lineIDs.contains(id) else { return nil }
        return model.sections.lazy.flatMap(\.lines).first { $0.id == id }?.title
    }

    private var pdf: AnalysisPDF {
        AnalysisPDF(title: model.subject.title, caption: model.shown.map(caption) ?? "", sections: model.sections)
    }

    /// The stock or ETF the analysis is about, which can be saved to a watchlist.
    private var subjectStock: StockRef? {
        switch model.subject {
        case let .stock(stock): stock
        case let .etf(etf, _): etf
        default: nil
        }
    }

    private var isEtf: Bool { if case .etf = model.subject { true } else { false } }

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
                    reader.play(AnalysisReport.narration(subject: model.subject.title, sections: model.sections), speed: speed)
                }
            }
            if reader.playback != .idle {
                Button("Stop", systemImage: "stop.fill") { reader.stop() }
            }
            Spacer()
            Picker("Reading speed", selection: $speed) {
                ForEach(SpeechReader.speeds, id: \.self) { Text("\($0.formatted())×").tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(minHeight: 44)
        }
        .buttonStyle(.compact)
    }

    @ViewBuilder private func row(_ line: ReportLine, tone: AnalysisTone?) -> some View {
        let text = AnalysisLineRow(line: line, tone: tone, reader: reader)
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

    private var fetchButton: some View {
        Button {
            Task { await model.generate() }
        } label: {
            Label("Fetch AI", systemImage: "sparkles")
        }
        .disabled(model.isWriting || model.state == .loading || fetchBlock != nil)
        .accessibilityHint(fetchBlock ?? "")
    }

    private var fetchBlock: String? {
        AIAnswers.fetchBlock(generatedAt: model.shown?.generatedAt, isAdmin: environment.session.isAdmin)
    }
}

private struct ChartRowID: Hashable { let section: String }

private extension View {
    /// Keeps the line being read on the screen. In a line longer than the screen, the part being read stays at the same share of it.
    func followsReading(_ reader: SpeechReader, sections: [ReportSection], scroller: ScrollViewProxy, reduceMotion: Bool) -> some View {
        func follow() {
            guard let line = reader.lineID else { return }
            // A line that its chart stands for has no row of its own.
            let chart = sections.first { $0.chart?.lineIDs.contains(line) == true }.map { ChartRowID(section: $0.title) }
            let anchor = reader.tenthsRead == 0 ? UnitPoint.center : UnitPoint(x: 0.5, y: Double(reader.tenthsRead) / 10)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                if let chart { scroller.scrollTo(chart, anchor: .center) } else { scroller.scrollTo(line, anchor: anchor) }
            }
        }
        return onChange(of: reader.lineID) { follow() }.onChange(of: reader.tenthsRead) { follow() }
    }
}

#Preview {
    NavigationStack { AnalysisScreen(subject: .stock(StockRef(market: .us, symbol: "AAA", name: "Alpha Corp"))) }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}
