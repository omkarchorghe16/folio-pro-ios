import FolioKit
import SwiftUI

extension CompareSide {
    /// The same colour marks a side in the heading and beside its texts; green and red stay for good and bad.
    var color: Color { Theme.series(rawValue) }
}

/// One half of the pinned heading: the name, price and day change, or a button to choose. A tap on a chosen one opens a menu.
struct CompareSlot: View {
    let side: CompareSide
    let noun: String
    let model: CompareSideModel?
    let choose: () -> Void
    let remove: () -> Void
    let openStock: (StockRef) -> Void
    let openAnalysis: (AnalysisSubject) -> Void

    var body: some View {
        if let model {
            Menu {
                Button("Change \(noun)", systemImage: "magnifyingglass", action: choose)
                if let stock = model.item.stock {
                    Button("Price and figures", systemImage: "chart.line.uptrend.xyaxis") { openStock(stock) }
                }
                Button("Full AI analysis", systemImage: "sparkles") { openAnalysis(model.item.subject) }
                Button("Remove", systemImage: "xmark", role: .destructive, action: remove)
            } label: {
                card { chosen(model) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel([model.item.title, model.item.detail, model.price, model.dayChange.map { PriceFormat.percent($0) }]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint("Change, open or remove")
            .task(id: ObjectIdentifier(model)) { await model.load() }
        } else {
            Button(action: choose) {
                card {
                    Label("Add \(noun)", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.link)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add the \(side == .first ? "first" : "second") \(noun)")
        }
    }

    private func chosen(_ model: CompareSideModel) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(side.color).frame(width: 8, height: 8)
                Text(model.item.title).font(.subheadline.weight(.semibold)).lineLimit(model.item.stock == nil ? 2 : 1)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 6) {
                if let price = model.price {
                    Text(price).foregroundStyle(Theme.text)
                    if let change = model.dayChange {
                        Text(PriceFormat.percent(change)).foregroundStyle(change < 0 ? Theme.negative : Theme.positive)
                    }
                } else {
                    Text(model.item.detail).foregroundStyle(Theme.muted)
                }
            }
            .font(.caption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func card(@ViewBuilder _ label: () -> some View) -> some View {
        label()
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity, alignment: .leading)
            .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).stroke(Theme.border))
            .contentShape(Rectangle())
            // The pinned heading must not fill the screen; its full text is on the stock page.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Finds one item for a side.
struct ComparePicker: View {
    @State private var model: CompareSearchModel
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss
    private let title: String
    private let choose: (CompareItem) -> Void

    init(model: @autoclosure @escaping () -> CompareSearchModel, title: String, choose: @escaping (CompareItem) -> Void) {
        _model = State(wrappedValue: model())
        self.title = title
        self.choose = choose
    }

    private var prompt: String {
        switch model.kind {
        case .stocks: "Ticker or company"
        case .etfs: "Ticker or ETF name"
        case .funds: "Fund name"
        case .crypto: "Coin"
        }
    }

    var body: some View {
        PopupFrame(title, message: "Only \(model.kind.allowed(in: model.market)), so both sides are alike.") {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted).accessibilityHidden(true)
                    TextField(prompt, text: $model.query)
                        .focused($isTyping).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search)
                    if model.isSearching { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { isTyping = true }
                List {
                    ForEach(model.matches) { item in
                        Button { choose(item); dismissPopup(dismiss) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title).font(.subheadline.weight(.semibold))
                                if !item.detail.isEmpty { Text(item.detail).font(.caption).foregroundStyle(Theme.muted) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .compactRow(background: .clear)
                    }
                    if let note = model.note { Text(note).font(.footnote).foregroundStyle(Theme.muted).compactRow(background: .clear) }
                }
                .listStyle(.plain)
                .popupScroll()
            }
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
        }
        .onAppear { isTyping = true }
        .task(id: model.query) {
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { await model.search() }
        }
    }
}
