import FolioKit
import SwiftUI

/// Where the money in the funds is: by category, company size and sector, and the companies held more than once.
struct FundSplitSections: View {
    let model: OwnFundsModel
    /// The India stocks, to find companies held both ways.
    let stocks: PortfolioViewModel?
    @State private var basis: AllocationBasis = .currentValue

    var body: some View {
        if model.isLoadingFunds {
            Section { ProgressView("Loading what your funds hold…").compactRow() }
        } else if model.positions.isEmpty {
            Section { note("You hold no mutual funds now.") }
        } else {
            let splits = model.splits(basis)
            Section {
                if splits.byCategory.isEmpty { note("No current value yet. Add the units or the date of your investments, or choose Invested.") }
                FundSliceRows(slices: splits.byCategory)
            } header: {
                HStack {
                    CompactHeader(title: "By category")
                    AllocationBasisMenu(basis: $basis)
                }
            } footer: {
                if !splits.leftOut.isEmpty { Text("Left out, without a current value: \(splits.leftOut.joined(separator: ", ")).") }
            }
            if !splits.byCategory.isEmpty {
                Section {
                    FundSliceRows(slices: splits.bySize)
                } header: {
                    CompactHeader(title: "By company size", detail: basis.rawValue)
                } footer: {
                    Text("By the fund's category, not by the companies it holds today.")
                }
                Section {
                    FundSliceRows(slices: splits.bySector)
                } header: {
                    CompactHeader(title: "By sector", detail: basis.rawValue)
                } footer: {
                    Text("From each fund's last published portfolio.")
                }
                companies
            }
        }
    }

    @ViewBuilder private var companies: some View {
        let repeated = model.repeatedCompanies(stocks: stocks?.rows ?? [], basis: basis)
        Section {
            if repeated.isEmpty { note("No company is held more than once.") }
            FundSliceRows(slices: repeated, isCompany: true)
        } header: {
            CompactHeader(title: "Companies held more than once", detail: repeated.isEmpty ? nil : "\(repeated.count)")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let stockNote { Text(stockNote) }
                Text("Through two or more funds, or a fund and your own India stock. Percent of both together. Matched by name, so a renamed "
                     + "company can be missed. What your ETFs hold is not counted.")
                if !model.fundsWithoutShares.isEmpty { Text("No shares are listed for: \(model.fundsWithoutShares.joined(separator: ", ")).") }
            }
        }
    }

    private var stockNote: String? {
        switch stocks?.state {
        case .loaded where basis == .currentValue && stocks?.isValuing == true: "The prices of your India stocks are still loading."
        case .loaded where basis == .currentValue && stocks?.priceError != nil: "Some prices of your India stocks could not be loaded."
        case .loaded: nil
        case .idle, .loading: "Your India stocks are still loading."
        case .failed, nil: "Your India stocks could not be loaded, so they are not compared."
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.muted).compactRow()
    }
}

/// The largest slices, each opening to what is in it, and a button for the rest.
private struct FundSliceRows: View {
    let slices: [FundSlice]
    var isCompany = false
    @State private var showsAll = false
    @Environment(\.amountsHidden) private var amountsHidden
    private static let limit = 6

    var body: some View {
        ForEach(showsAll ? slices : Array(slices.prefix(Self.limit))) { slice in
            DisclosureGroup {
                ForEach(slice.parts) { figures($0.name, $0.amount, $0.share).foregroundStyle(Theme.muted).padding(.vertical, 4).compactRow() }
            } label: {
                if isCompany {
                    figures(slice.name, slice.amount, slice.share, detail: "Held in \(slice.parts.count) ways").frame(minHeight: 44)
                } else {
                    AllocationBar(name: slice.name, percent: slice.share)
                }
            }
            .compactRow()
        }
        if slices.count > Self.limit {
            Button(showsAll ? "Show fewer" : "Show all \(slices.count)") { showsAll.toggle() }.buttonStyle(.compact).compactRow()
        }
    }

    private func figures(_ name: String, _ amount: Double?, _ share: Double?, detail: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                if let detail { Text(detail).font(.caption).foregroundStyle(Theme.muted) }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Amounts(hidden: amountsHidden).rupees(amount)).foregroundStyle(Theme.text)
                Text(share.map { String(format: "%.1f%%", $0) } ?? PriceFormat.missing).font(.caption).foregroundStyle(Theme.muted)
            }
            .monospacedDigit().lineLimit(1).layoutPriority(1)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }
}
