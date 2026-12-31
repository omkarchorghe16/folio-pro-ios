import FolioKit
import SwiftUI

/// One fund you hold: its figures, buying more and selling, and the investments it is made of.
struct FundPositionScreen: View {
    let model: OwnFundsModel
    let id: String
    @State private var purchase: FundPurchaseFormModel?
    @State private var sale: FundSaleFormModel?
    @State private var removes: FundEntry?
    @State private var catalog: MutualFundsViewModel?
    @State private var showsFund = false
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        Group {
            if let position = model.positions.first(where: { $0.id == id }) {
                list(position)
            } else {
                ContentUnavailableView("Nothing held any more", systemImage: "tray", description: Text("What you sold is under Sold."))
            }
        }
        .background(Theme.background)
        .navigationTitle("Your fund")
        .navigationBarTitleDisplayMode(.inline)
        .popup(item: $purchase) { form in FundPurchasePopup(model: form) { await model.load() } }
        .popup(item: $sale) { form in FundSalePopup(model: form) { await model.load() } }
        .confirmPopup("Delete this investment?", message: removes.map(removeText), isPresented: Binding(
            get: { removes != nil }, set: { if !$0 { removes = nil } }), confirmTitle: "Delete", role: .destructive) {
            if let entry = removes { Task { await model.remove(entry.purchase) } }
        }
        .navigationDestination(isPresented: $showsFund) {
            if let catalog, let position = model.positions.first(where: { $0.id == id }) {
                FundScreen(model: catalog, code: position.plan.schemeCode, name: position.name)
            }
        }
    }

    private func list(_ position: FundPosition) -> some View {
        List {
            OwnFundsProblems(model: model)
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(position.name).font(.headline)
                    Text([position.fund?.category?.name, "\(position.plan.plan.title) plan"].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(Theme.muted)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) { value(position) }
                        VStack(alignment: .leading, spacing: 2) { value(position) }
                    }
                    .padding(.top, 4)
                    .accessibilityElement(children: .combine)
                }
                .padding(.vertical, 6)
                .compactRow()
                FigureGrid(figures: [
                    ("Invested", amounts.rupees(position.invested)), ("Units", amounts.units(position.units)),
                    ("Yearly return", PriceFormat.percent(position.yearlyReturn)), ("NAV", FundFormat.nav(position.plan.nav)),
                ])
                .compactRow()
                FlowLayout(spacing: 8) {
                    Button("Buy more", systemImage: "plus") { purchase = model.purchaseForm(position.plan) }
                    Button("Sell", systemImage: "arrow.up.right") { sale = model.saleForm(position.plan) }.disabled(model.isLoadingFunds)
                    if environment.switches.isOn("mutual-funds") { Button("Fund page", systemImage: "doc.text") { openFund() } }
                }
                .buttonStyle(.compact)
                // Without this, a list on iOS 27 stretches the buttons to the height of the row.
                .fixedSize(horizontal: false, vertical: true)
                .compactRow()
            } footer: {
                if let day = position.plan.navDate { Text("NAV of \(FundDay.shown(day)).") }
            }
            Section {
                ForEach(position.entries) { entry in
                    Button { purchase = model.purchaseForm(position.plan, saved: entry.purchase) } label: { row(entry) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Changes this investment")
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Delete", systemImage: "trash") { removes = entry }.tint(Theme.negative)
                        }
                        .contextMenu { Button("Delete investment", systemImage: "trash", role: .destructive) { removes = entry } }
                        .compactRow()
                }
            } header: {
                CompactHeader(title: "Investments")
            } footer: {
                Text("Tap one to change it, or swipe it to the left to delete it.")
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    @ViewBuilder private func value(_ position: FundPosition) -> some View {
        Text(amounts.rupees(position.currentValue)).font(.title2.bold()).monospacedDigit().lineLimit(1)
        Text("\(amounts.rupeesChange(position.gain.profit)) (\(PriceFormat.percent(position.gain.profitPercent)))")
            .font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).foregroundStyle(Color.gain(position.gain.profit))
    }

    private func row(_ entry: FundEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.purchase.label(today: model.today) { amounts.rupees($0) }).font(.subheadline)
                Text(["\(amounts.units(entry.units)) units", entry.isEstimated ? "from past NAVs" : nil,
                      entry.soldUnits > 0 ? "\(amounts.units(entry.soldUnits)) sold" : nil].compactMap { $0 }.joined(separator: ", "))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Text(amounts.rupees(entry.invested)).font(.subheadline.weight(.medium)).monospacedDigit()
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func removeText(_ entry: FundEntry) -> String {
        "\(entry.purchase.label(today: model.today) { amounts.rupees($0) }) will be deleted. This cannot be undone."
            + (entry.soldUnits > 0 ? " Part of it was sold. Without it, that sale has no cost or profit." : "")
            + " Did you sell it? Then choose Sell instead, so that its profit is kept."
    }

    private func openFund() {
        guard let service = environment.makeMutualFundService() else { return }
        let opened = MutualFundsViewModel(service: service)
        catalog = opened
        showsFund = true
        Task { await opened.load() }
    }
}

/// One sale: what the units had cost and earned; it can be changed or undone.
struct FundSaleScreen: View {
    let model: OwnFundsModel
    let id: Int
    @State private var form: FundSaleFormModel?
    @State private var confirmsUndo = false
    @Environment(\.amountsHidden) private var amountsHidden
    @Environment(\.dismiss) private var dismiss

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        List {
            OwnFundsProblems(model: model)
            if let sold = model.sold.first(where: { $0.id == id }) {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sold.sale.fundName).font(.headline)
                        Text("Sold on \(FundDay.shown(sold.sale.saleDate)) · \(sold.sale.planType.title) plan").font(.caption).foregroundStyle(Theme.muted)
                        Text("\(amounts.rupeesChange(sold.gain.profit)) (\(PriceFormat.percent(sold.gain.profitPercent)))")
                            .font(.title2.bold()).monospacedDigit().foregroundStyle(Color.gain(sold.gain.profit)).padding(.top, 4)
                            .accessibilityLabel("Profit \(amounts.rupeesChange(sold.gain.profit)), \(PriceFormat.percent(sold.gain.profitPercent))")
                    }
                    .padding(.vertical, 6)
                    .compactRow()
                    FigureGrid(figures: [
                        ("Received", amounts.rupees(sold.sale.amount)), ("Cost", amounts.rupees(sold.cost)),
                        ("Units", amounts.units(sold.sale.units)), ("Yearly return", PriceFormat.percent(sold.yearlyReturn)),
                    ])
                    .compactRow()
                    FlowLayout(spacing: 8) {
                        Button("Edit", systemImage: "pencil") { form = model.saleForm(model.plan(of: sold.sale), sale: sold.sale) }
                            .disabled(model.isLoadingFunds)
                        Button("Undo sale", systemImage: "arrow.uturn.backward", role: .destructive) { confirmsUndo = true }
                    }
                    .buttonStyle(.compact)
                    .fixedSize(horizontal: false, vertical: true)
                    .compactRow()
                } footer: {
                    Text(note(sold))
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .navigationTitle("Sale")
        .navigationBarTitleDisplayMode(.inline)
        .popup(item: $form) { form in FundSalePopup(model: form) { await model.load() } }
        .confirmPopup("Undo this sale?", message: "The sale is deleted, and its units count as held again.", isPresented: $confirmsUndo,
                      confirmTitle: "Undo sale", role: .destructive) {
            guard let sale = model.sales.first(where: { $0.id == id }) else { return }
            Task {
                await model.undo(sale)
                if model.actionError == nil { dismiss() }
            }
        }
    }

    private func note(_ sold: SoldFund) -> String {
        if sold.cost == nil { return "The cost is not known, because some of these units were never entered as bought or have no units." }
        guard let first = sold.boughtFrom, let last = sold.boughtUntil else { return "Before tax. A purchase of these units has no date." }
        return "Before tax. These units were bought " + (first == last ? "on \(FundDay.shown(first))."
            : "between \(FundDay.shown(first)) and \(FundDay.shown(last)).")
    }
}
