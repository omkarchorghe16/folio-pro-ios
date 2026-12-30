import FolioKit
import SwiftUI

/// Two stocks, ETFs, funds or coins side by side. The two names stay at the top while the page scrolls. Figures are short, so they
/// stand left and right of their label; the texts of the AI analyses are long, so they take the whole width, one below the other.
struct CompareScreen: View {
    /// Two stocks chosen elsewhere (the screener); nil starts empty.
    var pair: StockPair?
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let services = environment.makeCompareServices() {
            CompareContent(model: CompareViewModel(pair: pair, services: services)).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct CompareContent: View {
    private enum Part: String, CaseIterable, Identifiable {
        case figures = "Figures", analysis = "AI analysis"
        var id: String { rawValue }
    }

    @State private var model: CompareViewModel
    @State private var part = Part.figures
    @State private var choosing: CompareSide?
    @State private var openedStock: StockRef?
    @State private var openedAnalysis: AnalysisSubject?
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: @autoclosure @escaping () -> CompareViewModel) {
        _model = State(wrappedValue: model())
    }

    private var kinds: [CompareKind] { CompareKind.allCases.filter { $0.pageKey.map(environment.switches.isOn) ?? true } }

    private var markets: [WatchlistMarket] {
        guard model.kind.hasMarkets else { return [] }
        return model.kind.pageKey.map { environment.switches.markets(for: $0) } ?? WatchlistMarket.allCases
    }

    private var showsAnalysis: Bool { part == .analysis || !model.kind.hasFigures }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                LazyVStack(spacing: 10, pinnedViews: .sectionHeaders) {
                    Picker("Compare", selection: Binding(get: { model.kind }, set: model.setKind)) {
                        ForEach(kinds) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    Section { content.padding(.horizontal, 16) } header: { heading }
                }
                .padding(.bottom, 24)
            }
            .themedScroll()
            .refreshable { await load() }
            .toolbar {
                if model.isComplete, showsAnalysis, !model.topics.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { topicMenu(scroller) }
                }
            }
        }
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(markets, selection: Binding(get: { model.market }, set: model.setMarket), title: \.title)
        .popup(item: $choosing) { side in
            ComparePicker(model: model.makeSearch(for: side), title: "\(side == .first ? "First" : "Second") \(model.kind.noun)") {
                model.choose($0, for: side)
            }
        }
        .navigationDestination(item: $openedStock) { StockScreen(stock: $0) }
        .navigationDestination(item: $openedAnalysis) { AnalysisScreen(subject: $0) }
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(CompareSide.allCases) { side in
                CompareSlot(side: side, noun: model.kind.noun, model: model.side(side), choose: { choosing = side },
                            remove: { model.choose(nil, for: side) }, openStock: { openedStock = $0 }, openAnalysis: { openedAnalysis = $0 })
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.background)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 0.5) }
    }

    @ViewBuilder private var content: some View {
        if let first = model.first, let second = model.second {
            VStack(spacing: 12) {
                if model.kind.hasFigures {
                    Picker("Show", selection: $part) {
                        ForEach(Part.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if showsAnalysis {
                    CompareAnalysisView(first: first, second: second, topics: model.topics)
                } else {
                    CompareFiguresView(first: first, second: second, groups: model.figures)
                }
            }
        } else {
            ContentUnavailableView("Choose two to compare", systemImage: "rectangle.split.2x1",
                                   description: Text("Only \(model.kind.allowed(in: model.market)) are compared with each other. Another type\(model.kind.hasMarkets ? " or market" : "") starts a new comparison."))
                .padding(.top, 40)
        }
    }

    /// An analysis has up to twenty topics: a way to one without a long scroll.
    private func topicMenu(_ scroller: ScrollViewProxy) -> some View {
        Menu {
            ForEach(model.topics) { topic in
                Button(topic.title) {
                    // A little below the top, so the pinned names do not cover the heading.
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { scroller.scrollTo(topic.id, anchor: UnitPoint(x: 0.5, y: 0.2)) }
                }
            }
        } label: {
            Label("Topics", systemImage: "list.bullet")
        }
    }

    private func load() async {
        async let first: Void? = model.first?.load()
        async let second: Void? = model.second?.load()
        _ = await (first, second)
    }
}

#Preview {
    NavigationStack {
        CompareScreen(pair: StockPair(first: StockRef(market: .us, symbol: "AAA", name: "Alpha Corp"),
                                      second: StockRef(market: .us, symbol: "BBB", name: "Beta Ltd")))
    }
    .environment(AppEnvironmentModel(store: DemoSettingsStore()))
    .preferredColorScheme(.dark)
}

#Preview("Empty") {
    NavigationStack { CompareScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}
