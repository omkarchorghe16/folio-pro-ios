import FolioKit
import SwiftUI

/// The stock screener: pick a market and the fundamentals you care about, then ask AI for stocks that fit. Saved screens
/// of the same filters show first and cost nothing; a new one uses the provider's quota.
struct ScreenerScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeScreenerService() {
            ScreenerContent(service: service).id(environment.revision)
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
    @State private var choosingProvider = false
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any ScreenerServicing) {
        _model = State(initialValue: ScreenerViewModel(service: service))
    }

    var body: some View {
        List {
            marketSection
            filtersSection
            findSection
            resultSections
        }
        .themedScroll()
        .background(Theme.background)
        .navigationTitle("Stock screener")
        .navigationBarTitleDisplayMode(.inline)
        .saveToWatchlistPopup($saving)
        .navigationDestination(item: $opened) { StockScreen(stock: $0) }
        .task { await environment.refreshClaude() }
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

    private var marketSection: some View {
        Section {
            MarketPicker(allowed: environment.switches.markets(for: "stocks", of: ResearchMarket.self),
                         selection: Binding(get: { model.filters.market }, set: { market in Task { await model.setMarket(market) } }),
                         title: \.title, select: { market in Task { await model.setMarket(market) } }, padded: false)
            .listRowBackground(Theme.panel)
        }
    }

    private var filtersSection: some View {
        Section {
            Button {
                withAnimation { filtersOpen.toggle() }
            } label: {
                HStack {
                    Text(model.filters.chosenCount == 0 ? "Filters: any listed company" : "Filters: \(model.filters.chosenCount) chosen")
                        .font(.headline)
                    Spacer()
                    Image(systemName: filtersOpen ? "chevron.up" : "chevron.down").foregroundStyle(Theme.muted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(filtersOpen ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows or hides the filters")
            .listRowBackground(Theme.panel)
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
            .listRowBackground(Theme.panel)
        if model.filters.chosenCount > 0 {
            Button("Clear filters", role: .destructive) { Task { await model.clearFilters() } }
                .listRowBackground(Theme.panel)
        }
    }

    private func choice(_ title: String, selection: Binding<String>, options: [String], anyText: String) -> some View {
        Picker(title, selection: selection) {
            Text(anyText).tag("")
            ForEach(options, id: \.self) { Text($0).tag($0) }
        }
        .pickerStyle(.menu)
        .listRowBackground(Theme.panel)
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
                    choosingProvider = true
                } label: {
                    Label("Find stocks", systemImage: "sparkles").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .popup(isPresented: $choosingProvider, size: .small) {
                    ProviderChoicePopup { choice in Task { await model.screen(choice) } }
                }
            }
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
        } footer: {
            Text("AI-generated lists and figures can be wrong. Check them before you act.")
        }
        .listRowBackground(Theme.panel)
    }

    // MARK: Results

    @ViewBuilder private var resultSections: some View {
        if let shown = model.shown {
            Section {
                if model.results.count > 1 {
                    Picker("Written by", selection: Binding(get: { shown.provider }, set: { model.provider = $0 })) {
                        ForEach(model.results, id: \.provider) { Text($0.providerName).tag($0.provider) }
                    }
                    .pickerStyle(.segmented)
                }
                Text(caption(shown)).font(.caption).foregroundStyle(Theme.muted)
                if !shown.summary.isEmpty { Text(shown.summary) }
            }
            .listRowBackground(Theme.panel)

            Section("Stocks that fit (\(shown.stocks.count))") {
                if shown.stocks.isEmpty {
                    Text("This screen found no stocks.").foregroundStyle(Theme.muted)
                }
                ForEach(shown.stocks) { stock in
                    row(stock, market: shown.market)
                }
                .listRowBackground(Theme.panel)
            }
            if !shown.notes.isEmpty {
                Section("Notes") { Text(shown.notes) }.listRowBackground(Theme.panel)
            }
        } else if !model.isLoadingSaved && !model.isScreening {
            Section {
                Text("No saved screen for these filters. Use Find stocks to ask for one.").foregroundStyle(Theme.muted)
            }
            .listRowBackground(Theme.panel)
        }
    }

    private func caption(_ result: ScreenerResult) -> String {
        let when = result.generatedAt.map { " · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? ""
        return "\(result.providerName)\(when)"
    }

    @ViewBuilder private func row(_ stock: ScreenerStock, market: ResearchMarket) -> some View {
        let reference = stock.reference(market: market)
        let text = VStack(alignment: .leading, spacing: 4) {
            Text(stock.name.isEmpty ? stock.symbol : stock.name).font(.headline)
            Text(stock.symbol).font(.caption).foregroundStyle(Theme.muted)
            if !stock.place.isEmpty { Text(stock.place).font(.caption).foregroundStyle(Theme.muted) }
            if !stock.figures.isEmpty { Text(stock.figures).font(.subheadline) }
            if !stock.reason.isEmpty { Text(stock.reason).font(.subheadline).foregroundStyle(Theme.muted) }
        }
        if let reference {
            HStack {
                Button { opened = reference } label: {
                    HStack {
                        text
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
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

/// Asks which AI provider writes the screen; the answer starts it.
private struct ProviderChoicePopup: View {
    let onChoose: (AIProviderChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        PopupFrame("Find stocks with", message: environment.claude.isAvailable
            ? "Gemini and Groq use free quota; Claude costs money. It can take up to two minutes."
            : "Uses the provider's quota and can take up to two minutes.") {
            VStack(spacing: 8) {
                ForEach(environment.providerChoices) { choice in
                    Button {
                        onChoose(choice)
                        dismissPopup(dismiss)
                    } label: {
                        Text(choice.title(claudeFirst: environment.claude.isAvailable)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.popupPrimary)
                }
            }
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
        }
    }
}
