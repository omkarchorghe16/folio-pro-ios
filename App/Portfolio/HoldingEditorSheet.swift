import FolioKit
import SwiftUI

/// Adds a stock or ETF holding, or changes one.
struct HoldingEditorSheet: View {
    @State private var model: HoldingFormModel
    @Environment(\.dismiss) private var dismiss
    private let onSaved: () async -> Void

    init(model: HoldingFormModel, onSaved: @escaping () async -> Void) {
        _model = State(initialValue: model)
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                }
                if let choice = model.choice {
                    positionSections(choice)
                } else {
                    searchSection
                }
            }
            .themedScroll()
            .background(Theme.background)
            .navigationTitle(model.holding == nil ? "Add holding" : "Edit holding")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(model.choice == nil || model.isSaving)
                }
            }
        }
        .interactiveDismissDisabled(model.isSaving)
        .task { await model.loadSectors() }
    }

    private var searchSection: some View {
        Section {
            TextField("Ticker or company", text: $model.query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .task(id: model.query) {
                    try? await Task.sleep(for: .milliseconds(250))
                    if !Task.isCancelled { await model.search() }
                }
            ForEach(model.matches) { match in
                Button { model.choose(match) } label: {
                    VStack(alignment: .leading) {
                        Text(match.symbol).font(.headline)
                        Text(match.name).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
        } header: {
            Text("\(model.market.title) stock or ETF")
        } footer: {
            if let note = model.searchNote { Text(note) }
        }
        .listRowBackground(Theme.panel)
    }

    @ViewBuilder private func positionSections(_ choice: SymbolMatch) -> some View {
        Section {
            VStack(alignment: .leading) {
                Text(choice.symbol).font(.headline)
                Text(choice.name).font(.caption).foregroundStyle(Theme.muted)
            }
            if model.holding == nil {
                Button("Pick another") { model.choose(nil) }
            }
        }
        .listRowBackground(Theme.panel)
        Section("Position") {
            numberField("Quantity", text: $model.quantity, prompt: "If known")
            numberField("Average buy price", text: $model.averageCost, prompt: "Per share")
            Picker("Sector", selection: $model.sector) {
                Text("None").tag("")
                ForEach(model.sectorChoices, id: \.self) { Text($0).tag($0) }
            }
        }
        .listRowBackground(Theme.panel)
    }

    private func numberField(_ label: String, text: Binding<String>, prompt: String) -> some View {
        LabeledContent(label) {
            TextField(prompt, text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }

    private func save() async {
        guard await model.save() else { return }
        dismiss()
        await onSaved()
    }
}
