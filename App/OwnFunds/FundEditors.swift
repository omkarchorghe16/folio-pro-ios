import FolioKit
import SwiftUI

extension View {
    /// The form of a purchase or a sale, with what it comes to always in sight above the buttons, also while the keypad is open.
    /// The keypad has no key of its own to close it, so scrolling does.
    fileprivate func fundForm(preview: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            popupScroll().contentMargins(.top, 0, for: .scrollContent).scrollDismissesKeyboard(.immediately)
            if !preview.isEmpty {
                Text(preview.trimmingCharacters(in: .whitespaces)).font(.footnote).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Records a SIP or a lump sum, or changes one.
struct FundPurchasePopup: View {
    @State private var model: FundPurchaseFormModel
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var systemDismiss
    private let onSaved: () async -> Void

    init(model: FundPurchaseFormModel, onSaved: @escaping () async -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    private func close() {
        if model.hasChanges { confirmsDiscard = true } else { dismissPopup(systemDismiss) }
    }

    var body: some View {
        PopupFrame(model.saved == nil ? "Add to portfolio" : "Change investment", message: model.plan.name) {
            Form {
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                        .listRowBackground(Theme.panelRaised)
                }
                investmentSection
                statementSection
            }
            .fundForm(preview: model.preview)
        } footer: {
            Button("Cancel") { close() }.buttonStyle(.popupSecondary)
            Button("Save") { Task { await save() } }.buttonStyle(.popupPrimary).disabled(model.isSaving)
        }
        .onTapOutsidePopup { if !model.isSaving { close() } }
        .confirmPopup("Discard your changes?", isPresented: $confirmsDiscard, confirmTitle: "Discard changes", role: .destructive) {
            dismissPopup(systemDismiss)
        }
        .task { await model.loadPast() }
        .task(id: model.query) { await model.lookUp() }
    }

    /// The amount comes right after the choice, so that it stays in sight above the keypad.
    private var investmentSection: some View {
        Section {
            Picker("Kind", selection: $model.form.type) {
                Text("One time").tag(FundInvestmentType?.some(.lumpSum))
                Text("SIP, monthly").tag(FundInvestmentType?.some(.sip))
            }
            .pickerStyle(.segmented)
            if model.isSip {
                NumberField("Monthly amount", prompt: "₹", text: $model.form.sipAmount)
                if model.hasNewSipAmount {
                    Picker("New amount counts", selection: $model.isFromNext) {
                        Text("From the next month").tag(true)
                        Text("From the start").tag(false)
                    }
                }
                dateRows("First instalment")
                Toggle("Still running", isOn: $model.form.isRunning).tint(Theme.primarySolid)
                if !model.form.isRunning { DayField("Last instalment", day: $model.form.sipEndDate) }
            } else {
                NumberField("Amount invested", prompt: "₹", text: $model.form.amount)
                dateRows("Date of purchase")
            }
            Picker("Plan", selection: $model.form.plan) {
                ForEach(FundPlan.allCases) { Text($0.title).tag($0) }
            }
        } footer: {
            if !model.savedBefore.isEmpty {
                Text("Already saved for this fund: \(model.savedBefore.joined(separator: "; ")). To change one, open the fund under your "
                     + "mutual funds.")
            }
        }
        .listRowBackground(Theme.panelRaised)
    }

    @ViewBuilder private func dateRows(_ label: String) -> some View {
        Toggle("I know the date", isOn: Binding(get: { model.form.purchaseDate != nil },
                                               set: { model.form.purchaseDate = $0 ? model.saved?.purchaseDate ?? model.today : nil }))
            .tint(Theme.primarySolid)
        if let day = model.form.purchaseDate {
            DayField(label, day: Binding(get: { day }, set: { model.form.purchaseDate = $0 }))
        }
    }

    private var statementSection: some View {
        Section {
            if model.isSip { NumberField("Invested so far", prompt: "If known", text: $model.form.amount) }
            NumberField("Units", prompt: "If known", text: $model.form.units)
            NumberField("Average price", prompt: "If known", text: Binding(get: { model.price }, set: { price in
                // A field also reports the text it shows, which nobody typed.
                if price != model.price { model.form.typedPrice = price }
            }))
            if model.isSip && !(model.form.amount.isEmpty && model.form.units.isEmpty) {
                DayField("Counted up to", day: Binding(get: { model.totalsDate }, set: { model.form.totalsDate = $0 }))
            }
        } header: {
            Text("From your statement (optional)")
        } footer: {
            Text(model.isSip ? "Left empty, they are worked out from the NAV of each month. This only records what you bought; no order is placed."
                : "Two of amount, units and price are enough. This only records what you bought; no order is placed.")
        }
        .listRowBackground(Theme.panelRaised)
    }

    private func save() async {
        guard await model.save() else { return }
        dismissPopup(systemDismiss)
        await onSaved()
    }
}

/// Records that all or some units of a fund were sold, or changes such a sale.
struct FundSalePopup: View {
    @State private var model: FundSaleFormModel
    @State private var confirmsDiscard = false
    @Environment(\.dismiss) private var systemDismiss
    private let onSaved: () async -> Void

    init(model: FundSaleFormModel, onSaved: @escaping () async -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    private func close() {
        if model.hasChanges { confirmsDiscard = true } else { dismissPopup(systemDismiss) }
    }

    var body: some View {
        PopupFrame(model.sale == nil ? "Sell units" : "Change this sale",
                   message: model.plan.name + (model.plan.plan == .regular ? " (Regular plan)" : "")) {
            Form {
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                        .listRowBackground(Theme.panelRaised)
                }
                Section {
                    Picker("How much", selection: Binding(get: { model.isAll }, set: { model.set(isAll: $0) })) {
                        Text("Everything").tag(true)
                        Text("Some units").tag(false)
                    }
                    .pickerStyle(.segmented)
                    DayField("Date of the sale", day: Binding(get: { model.saleDate }, set: { model.set(saleDate: $0) }))
                    if model.isAll {
                        LabeledContent("Units", value: FundFormat.units(model.available))
                    } else {
                        NumberField("Units", prompt: "Of \(FundFormat.units(model.available))",
                                    text: Binding(get: { model.units }, set: { model.set(units: $0) }))
                    }
                    NumberField("Amount received", prompt: "₹", text: Binding(get: { model.amount }, set: { model.set(amount: $0) }))
                } footer: {
                    Text("The amount is units × NAV. If your statement shows another one, for example after an exit load, enter that. "
                         + "This only records what you sold; no order is placed."
                         + (model.hasRunningSip ? "\n\nThis fund has a running SIP, which goes on adding units every month. If you stopped it, "
                            + "open the SIP under Investments and switch off Still running." : ""))
                }
                .listRowBackground(Theme.panelRaised)
            }
            .fundForm(preview: model.preview)
        } footer: {
            Button("Cancel") { close() }.buttonStyle(.popupSecondary)
            Button("Save sale") { Task { await save() } }.buttonStyle(.popupPrimary).disabled(model.isSaving)
        }
        .onTapOutsidePopup { if !model.isSaving { close() } }
        .confirmPopup("Discard your changes?", isPresented: $confirmsDiscard, confirmTitle: "Discard changes", role: .destructive) {
            dismissPopup(systemDismiss)
        }
        .task(id: model.saleDate) { await model.lookUpNav() }
    }

    private func save() async {
        guard await model.save() else { return }
        dismissPopup(systemDismiss)
        await onSaved()
    }
}
