import FolioKit
import SwiftUI

/// Targets beside the real shares, what is above the person's limits, and what the holdings depend on.
struct RebalanceSections: View {
    let rows: [HoldingRow]
    let insights: HoldingInsightsModel
    let currency: String
    let editPlan: () -> Void
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        let holdings = insights.valued(rows)
        if holdings.isEmpty {
            NoValuedHoldings()
        } else {
            targets
            concentration(holdings)
            themes(HoldingTheme.groups(holdings))
        }
    }

    @ViewBuilder private var targets: some View {
        let allocation = insights.sizes(rows, basis: .currentValue)
        Section {
            ForEach(TargetRow.list(allocation, plan: insights.plan)) { row in
                BarRow(title: row.size.name, detail: share(row.share) + (row.target.map { " of " + share($0) } ?? ""), value: advice(row),
                       percent: row.share, goal: row.target)
                    .compactRow()
            }
            Button("Targets and limits", systemImage: "slider.horizontal.3", action: editPlan).buttonStyle(.compact).compactRow()
        } header: {
            CompactHeader(title: "Target vs actual", detail: "Company size")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("The amounts assume you move money between holdings, without adding any.")
                if allocation.unknownShare > 0, !insights.isLoading {
                    Text("\(share(allocation.unknownShare)) has no size yet, so the amounts are too high until you pick sizes under Allocation.")
                }
            }
        }
    }

    private func advice(_ row: TargetRow) -> String {
        guard row.target != nil else { return "No target" }
        guard let gap = row.gap else { return "On target" }
        return "\(gap > 0 ? "Add" : "Trim") \(amounts.price(abs(gap), currency))"
    }

    @ViewBuilder private func concentration(_ holdings: [ValuedHolding]) -> some View {
        let over = LimitExcess.list(holdings, plan: insights.plan)
        Section {
            HStack {
                StatColumn(label: "Largest holding", value: share(holdings[0].share))
                StatColumn(label: "Five largest", value: share(holdings.prefix(5).reduce(0) { $0 + $1.share }))
            }
            .padding(.vertical, 4)
            .compactRow()
            if over.isEmpty { Text("Nothing is above your limits.").font(.footnote).foregroundStyle(Theme.muted).compactRow() }
            ForEach(over) { item in
                BarRow(title: item.name, detail: "\(item.isSector ? "sector" : "holding"), \(share(item.share))",
                       value: "\(amounts.price(item.amount, currency)) above", percent: item.share,
                       goal: item.isSector ? insights.plan.maxSector : insights.plan.maxHolding)
                    .compactRow()
            }
        } header: {
            CompactHeader(title: "Concentration check",
                          detail: String(format: "Limits %g%% and %g%% a sector", insights.plan.maxHolding, insights.plan.maxSector))
        }
    }

    private func themes(_ themes: [HoldingGroup]) -> some View {
        let technology = HoldingTheme.technologyShare(themes)
        return Section {
            ForEach(themes) { theme in
                BarRow(title: theme.name, detail: theme.symbols.joined(separator: ", "), value: share(theme.share), percent: theme.share)
                    .compactRow()
            }
        } header: {
            CompactHeader(title: "Theme exposure", detail: technology > 0 ? "Technology together \(share(technology))" : nil)
        } footer: {
            Text("Read from the sector, the ETF types and the name of each holding, not from what an ETF holds. "
                 + "These figures describe your holdings; they are not investment advice.")
        }
    }
}

/// A percent as the portfolio pages write it.
func share(_ percent: Double) -> String { String(format: "%.1f%%", percent) }

struct NoValuedHoldings: View {
    var body: some View {
        Text("Add stocks or ETFs with a quantity under Holdings to see these.").font(.footnote).foregroundStyle(Theme.muted).compactRow()
    }
}

/// A name with a note, a value at the end, and a bar under them; `goal` marks a target or limit on the bar.
struct BarRow: View {
    let title: String
    let detail: String
    let value: String
    let percent: Double
    var goal: Double?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
            layout {
                Text(title).fontWeight(.semibold).oneLine().layoutPriority(1)
                Text(detail).font(.caption).foregroundStyle(Theme.muted).oneLine()
                if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
                Text(value).monospacedDigit().oneLine().layoutPriority(2)
            }
            .font(.footnote)
            GeometryReader { space in
                let width = space.size.width
                Capsule().fill(Theme.buttonFill)
                Capsule().fill(Theme.primary).frame(width: width * min(max(percent, 0), 100) / 100)
                if let goal {
                    Rectangle().fill(Theme.accent).frame(width: 3, height: 11).offset(x: width * min(goal, 100) / 100 - 1.5, y: -3)
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .frame(minHeight: 38)
        .accessibilityElement(children: .combine)
    }
}

/// The person's target share per company size and the most they want in one holding or sector.
struct PlanPopup: View {
    let insights: HoldingInsightsModel
    @State private var targets: [SizeGroup: String]
    @State private var maxHolding: String
    @State private var maxSector: String
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(insights: HoldingInsightsModel) {
        self.insights = insights
        _targets = State(initialValue: insights.plan.targets.mapValues(Self.text))
        _maxHolding = State(initialValue: Self.text(insights.plan.maxHolding))
        _maxSector = State(initialValue: Self.text(insights.plan.maxSector))
    }

    private static func text(_ percent: Double) -> String { AmountInput.text(Decimal(string: "\(percent)") ?? 0) }

    var body: some View {
        PopupFrame("Targets and limits, \(insights.market.title)", message: "Percent of your stocks and ETFs. They stay on this phone.") {
            Form {
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
                Section("Target share") {
                    ForEach(SizeGroup.companies) { size in
                        field("\(size.name) %", Binding(get: { targets[size] ?? "" }, set: { targets[size] = $0 }), prompt: "No target")
                    }
                }
                .listRowBackground(Theme.panelRaised)
                Section("Most in one") {
                    field("Holding %", $maxHolding, prompt: "10")
                    field("Sector %", $maxSector, prompt: "25")
                }
                .listRowBackground(Theme.panelRaised)
            }
            .popupScroll()
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button("Save") {
                error = insights.savePlan(targets: targets, maxHolding: maxHolding, maxSector: maxSector)
                if error == nil { dismissPopup(dismiss) }
            }
            .buttonStyle(.popupPrimary)
        }
    }

    private func field(_ label: String, _ text: Binding<String>, prompt: String) -> some View {
        LabeledField(label) { TextField(prompt, text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
    }
}
