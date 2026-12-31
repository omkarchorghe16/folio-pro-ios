import FolioKit
import SwiftUI

/// The stocks and ETFs of one market by sector and by company size; both use the same amounts.
struct AllocationSections: View {
    let rows: [HoldingRow]
    let insights: HoldingInsightsModel
    let currency: String
    @State private var basis: AllocationBasis = .currentValue
    @Environment(\.amountsHidden) private var amountsHidden

    var body: some View {
        sectors
        sizes
    }

    private var emptyText: some View {
        Text("No holding has a \(basis == .invested ? "quantity" : "price and quantity") yet.")
            .font(.footnote).foregroundStyle(Theme.muted).compactRow()
    }

    @ViewBuilder private func leftOutText(_ symbols: [String]) -> some View {
        if !symbols.isEmpty { Text("Left out, without the needed figures: \(symbols.joined(separator: ", ")).") }
    }

    private func amountRow(_ symbol: String, _ amount: Double) -> some View {
        HStack {
            Text(symbol).foregroundStyle(Theme.muted)
            Spacer()
            Text(Amounts(hidden: amountsHidden).price(amount, currency)).monospacedDigit()
        }
        .font(.footnote)
    }

    @ViewBuilder private var sectors: some View {
        let allocation = SectorAllocation(rows: rows, basis: basis)
        Section {
            if allocation.slices.isEmpty { emptyText }
            ForEach(allocation.slices) { slice in
                DisclosureGroup {
                    ForEach(slice.holdings) { amountRow($0.symbol, $0.amount) }
                } label: {
                    AllocationBar(name: slice.name, percent: slice.share)
                }
                .compactRow()
            }
        } header: {
            HStack {
                CompactHeader(title: "By sector")
                AllocationBasisMenu(basis: $basis)
            }
        } footer: {
            leftOutText(allocation.leftOut)
        }
    }

    @ViewBuilder private var sizes: some View {
        let allocation = insights.sizes(rows, basis: basis)
        Section {
            if insights.isLoading && insights.facts.isEmpty {
                ProgressView("Loading company sizes…").compactRow()
            } else if allocation.total == 0 {
                emptyText
            } else {
                ForEach(allocation.slices) { slice in
                    DisclosureGroup {
                        if slice.holdings.isEmpty { Text("Nothing in this size.").font(.footnote).foregroundStyle(Theme.muted) }
                        ForEach(slice.holdings) { holding in
                            amountRow(holding.symbol, holding.amount)
                            if holding.needsPick { sizePicker(holding.symbol) }
                        }
                    } label: {
                        AllocationBar(name: slice.name, percent: slice.share)
                    }
                    .compactRow()
                }
            }
        } header: {
            CompactHeader(title: "By company size", detail: basis.rawValue)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let error = insights.error { Text(error).foregroundStyle(Theme.negative) }
                if allocation.unknownShare > 0, !insights.isLoading {
                    Text("Open Size not set and pick the size that fits best. It is kept on this phone.")
                }
                Text(SizeGroup.limitsText(insights.market))
            }
        }
    }

    private func sizePicker(_ symbol: String) -> some View {
        Picker("Size of \(symbol)", selection: Binding(get: { insights.plan.picks[symbol] }, set: { insights.pick($0, for: symbol) })) {
            Text("Size not set").tag(SizeGroup?.none)
            ForEach(SizeGroup.allCases) { Text($0.name).tag(SizeGroup?.some($0)) }
        }
        .font(.footnote)
    }
}

/// Switches a split between what the holdings are worth and what was put in; it sits in a section's heading.
struct AllocationBasisMenu: View {
    @Binding var basis: AllocationBasis

    var body: some View {
        Menu {
            Picker("Basis", selection: $basis) { ForEach(AllocationBasis.allCases) { Text($0.rawValue).tag($0) } }
        } label: {
            HStack(spacing: 3) {
                Text(basis.rawValue)
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }
            .font(.caption).textCase(nil).frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Allocation by \(basis.rawValue)")
    }
}
