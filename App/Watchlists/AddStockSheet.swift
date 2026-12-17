import FolioKit
import SwiftUI

/// Searches the market's stocks and ETFs; a tap saves one to the list.
struct AddStockSheet: View {
    @State private var model: AddStockViewModel
    @Environment(\.dismiss) private var dismiss

    init(model: AddStockViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ticker or company", text: $model.query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .task(id: model.query) {
                            try? await Task.sleep(for: .milliseconds(250))
                            if !Task.isCancelled { await model.search() }
                        }
                    ForEach(model.matches) { match in
                        row(match)
                    }
                } footer: {
                    if let note = model.note { Text(note) }
                }
                .listRowBackground(Theme.panel)
            }
            .themedScroll()
            .navigationTitle("Add to \(model.list.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .interactiveDismissDisabled(model.isSaving)
    }

    private func row(_ match: SymbolMatch) -> some View {
        let isThere = model.list.holds(match.symbol)
        return Button {
            Task { await model.add(match) }
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(match.symbol).font(.headline)
                    Text(match.name).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: isThere ? "checkmark" : "plus.circle")
                    .accessibilityLabel(isThere ? "In the list" : "Add")
            }
        }
        .disabled(isThere || model.isSaving)
    }
}
