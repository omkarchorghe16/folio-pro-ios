import FolioKit
import SwiftUI

/// The stocks to choose two from.
struct CompareChoice: Identifiable {
    let stocks: [StockRef]
    var id: String { stocks.map(\.id).joined(separator: ",") }
}

/// Asks which two stocks to compare; a third tick takes the place of the first.
struct ComparePopup: View {
    let choice: CompareChoice
    let compare: (StockPair) -> Void
    @State private var ticked: [StockRef] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame("Compare two stocks") {
            List(choice.stocks) { stock in
                let isTicked = ticked.contains(stock)
                Button { toggle(stock) } label: {
                    HStack {
                        Image(systemName: isTicked ? "checkmark.square.fill" : "square").foregroundStyle(Theme.primary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(stock.symbol).font(.subheadline.weight(.semibold))
                            Text(stock.name).font(.caption).foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(stock.symbol), \(stock.name), \(isTicked ? "ticked" : "not ticked")")
                .accessibilityAddTraits(isTicked ? .isSelected : [])
                .compactRow(background: Theme.panelRaised)
            }
            .popupScroll()
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button("Compare") {
                if ticked.count == 2 { compare(StockPair(first: ticked[0], second: ticked[1])) }
                dismissPopup(dismiss)
            }
            .buttonStyle(.popupPrimary).disabled(ticked.count != 2)
        }
    }

    private func toggle(_ stock: StockRef) {
        if let index = ticked.firstIndex(of: stock) {
            ticked.remove(at: index)
        } else {
            ticked = (ticked + [stock]).suffix(2)
        }
    }
}
