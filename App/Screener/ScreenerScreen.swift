import FolioKit
import SwiftUI

/// The stock screener: pick a market and the fundamentals you care about, then ask AI for stocks that fit. Saved screens
/// of the same filters show first and cost nothing; a new one uses the provider's quota.
struct ScreenerScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeScreenerService() {
            ScreenerContent(service: service, store: environment.settings.useDemoData ? nil : UserDefaultsScreenerFilterStore()).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct ScreenerContent: View {
    @State private var model: ScreenerViewModel
    @State private var opened: StockRef?
    @State private var saving: SaveRequest?
    /// The filters take most of the screen, so they fold away once a screen is shown.
    @State private var filtersOpen = true
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any ScreenerServicing, store: (any ScreenerFilterStoring)?) {
        _model = State(initialValue: ScreenerViewModel(service: service, store: store))
    }

    var body: some View {
        List {
            filtersSection
            findSection
            resultSections
        }
        .themedScroll()
        .background(Theme.background)
        .navigationTitle("Stock screener")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.markets(for: "stocks", of: ResearchMarket.self),
                      selection: Binding(get: { model.filters.market }, set: { market in Task { await model.setMarket(market) } }), title: \.title)
        .saveToWatchlistPopup($saving)
        .navigationDestination(item: $opened) { StockScreen(stock: $0) }
        .task {
            await model.load()
            if model.shown != nil { filtersOpen = false }
        }
        .onChange(of: model.isScreening) { _, screening in
            if !screening && model.shown != nil { filtersOpen = false }
        }
        .refreshable { await model.refreshSaved() }
    }

    // MARK: Filters

    private var filtersSection: some View {
        Section {
            Button {
                withAnimation { filtersOpen.toggle() }
            } label: {
                HStack {
                    Text(model.filters.chosenCount == 0 ? "Filters: any listed company" : "Filters: \(model.filters.chosenCount) chosen")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: filtersOpen ? "chevron.up" : "chevron.down").foregroundStyle(Theme.muted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(filtersOpen ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows or hides the filters")
            .compactRow()
            if filtersOpen {
                filterRows
            }
        }
    }

    @ViewBuilder private var filterRows: some View {
        choice("Sector", selection: Binding(get: { model.filters.sector }, set: { name in Task { await model.setSector(name) } }),
               options: model.sectors.map(\.name), anyText: "Any sector")
        if !model.filters.sector.isEmpty {
            choice("Industry", selection: Binding(get: { model.filters.industry }, set: { name in Task { await model.setIndustry(name) } }),
                   options: model.industries.map(\.name), anyText: "Any industry")
        }
        ForEach(ScreenerFilters.choices) { item in
            choice(item.title, selection: Binding(get: { model.filters.value(of: item.field) },
                                                  set: { value in Task { await model.setChoice(value, for: item.field) } }),
                   options: item.options, anyText: "Any")
        }
        TextField("Other wishes, such as cash rich", text: Binding(get: { model.filters.idea }, set: { model.setIdea($0) }))
            .textInputAutocapitalization(.sentences)
            .accessibilityLabel("Other wishes")
            .compactRow()
        if model.filters.chosenCount > 0 {
            Button("Clear filters", role: .destructive) { Task { await model.clearFilters() } }
                .compactRow()
        }
    }

    private func choice(_ title: String, selection: Binding<String>, options: [String], anyText: String) -> some View {
        Picker(title, selection: selection) {
            Text(anyText).tag("")
            ForEach(options, id: \.self) { Text($0).tag($0) }
        }
        .pickerStyle(.menu)
        .compactRow()
    }

    // MARK: Asking

    private var findSection: some View {
        Section {
            if model.isScreening {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView("Asking the AI…")
                    Text("This can take up to two minutes. You can leave the screen on.").font(.caption).foregroundStyle(Theme.muted)
                }
            } else {
                Button {
                    Task { await model.screen() }
                } label: {
                    Label("Find stocks", systemImage: "sparkles")
                        .labelStyle(.titleAndIcon) // a list's own label style keeps room for an icon column
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
            }
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
        } footer: {
            Text("AI-generated lists and figures can be wrong. Check them before you act.")
        }
        .compactRow()
    }

    // MARK: Results

    @ViewBuilder private var resultSections: some View {
        if let shown = model.shown {
            Section {
                Text(caption(shown)).font(.caption).foregroundStyle(Theme.muted)
                if !shown.summary.isEmpty { ExpandableText(text: shown.summary) }
            }
            .compactRow()

            Section("Stocks that fit (\(shown.stocks.count))") {
                if shown.stocks.isEmpty {
                    Text("This screen found no stocks.").foregroundStyle(Theme.muted)
                }
                ForEach(shown.stocks) { stock in
                    row(stock, market: shown.market)
                }
                .compactRow()
            }
            if !shown.notes.isEmpty {
                Section("Notes") { ExpandableText(text: shown.notes) }.compactRow()
            }
        } else if !model.isLoadingSaved && !model.isScreening {
            Section {
                Text("No saved screen for these filters. Use Find stocks to ask for one.").foregroundStyle(Theme.muted)
            }
            .compactRow()
        }
    }

    private func caption(_ result: ScreenerResult) -> String {
        let when = result.generatedAt.map { " · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? ""
        return "\(result.providerName)\(when)"
    }

    @ViewBuilder private func row(_ stock: ScreenerStock, market: ResearchMarket) -> some View {
        let reference = stock.reference(market: market)
        let place = [stock.symbol, stock.place].filter { !$0.isEmpty }.joined(separator: " · ")
        let text = VStack(alignment: .leading, spacing: 1) {
            Text(stock.name.isEmpty ? stock.symbol : stock.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(place).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
            if !stock.figures.isEmpty { Text(stock.figures).font(.caption).lineLimit(1) }
            if !stock.reason.isEmpty { Text(stock.reason).font(.caption).foregroundStyle(Theme.muted).lineLimit(2) }
        }
        if let reference {
            HStack {
                Button { opened = reference } label: {
                    HStack {
                        text
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens \(reference.symbol)")
                AddToWatchlistButton(stock: reference) { saving = SaveRequest(stock: reference) }
            }
        } else {
            text
        }
    }
}

#Preview {
    NavigationStack { ScreenerScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}
