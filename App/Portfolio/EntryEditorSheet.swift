import FolioKit
import SwiftUI

/// Records the current month's amounts of one market.
struct EntryEditorSheet: View {
    @State private var model: EntryFormModel
    @State private var confirmsDiscard = false
    @State private var confirmsClear = false
    @State private var deleting: EntryRow?
    @Environment(\.dismiss) private var systemDismiss
    private let onSaved: ([String]) async -> Void

    init(service: any PortfolioServicing, market: WatchlistMarket, onSaved: @escaping ([String]) async -> Void) {
        _model = State(initialValue: EntryFormModel(service: service, market: market))
        self.onSaved = onSaved
    }

    /// Cancel, or a tap beside the popup.
    private func close() {
        if model.hasChanges { confirmsDiscard = true } else { dismissPopup(systemDismiss) }
    }

    var body: some View {
        PopupFrame("Update \(model.market.title)") {
            content
        } footer: {
            Button("Cancel") { close() }
                .buttonStyle(.popupSecondary)
            Button("Save") { Task { await save() } }
                .buttonStyle(.popupPrimary).disabled(model.state != .ready || model.isSaving)
        }
        .onTapOutsidePopup { if !model.isSaving { close() } }
        .confirmPopup("Discard your unsaved changes?", isPresented: $confirmsDiscard, confirmTitle: "Discard", role: .destructive) {
            dismissPopup(systemDismiss)
        }
        .confirmPopup("Delete \(deleting?.name ?? "this type")?",
                      message: "Its amounts are removed from this month, with its sub asset types. Earlier months keep theirs.",
                      isPresented: deletingBinding, confirmTitle: "Delete", role: .destructive) {
            if let row = deleting { model.delete(row.code) }
            deleting = nil
        }
        .confirmPopup("Remove all current \(model.market.title) entries?", isPresented: $confirmsClear, confirmTitle: "Remove all",
                      role: .destructive) {
            Task { await save(confirmedClear: true) }
        }
        .task { await model.load() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView("Loading amounts…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message):
            ContentUnavailableView {
                Label("Amounts unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        case .ready:
            form
        }
    }

    private var form: some View {
        Form {
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
            if model.isSuggestion {
                Text("Filled in with your last saved amounts; update and save.").foregroundStyle(Theme.muted)
            }
            ForEach($model.rows) { $row in
                Section {
                    TextField("Name", text: $row.name)
                        .accessibilityLabel("Name of \(title(of: row))")
                    if model.isSummed(row) {
                        Text("The total of its sub asset types below.").foregroundStyle(Theme.muted)
                    }
                    amountField("Invested", text: $row.invested, row: row)
                    amountField("Value now", text: $row.value, row: row)
                } header: {
                    HStack {
                        Text(title(of: row))
                        Spacer()
                        if row.parent == nil {
                            Button("Add sub") { model.addSubAssetType(to: row.code) }
                                .font(.caption).frame(minHeight: 44)
                                .accessibilityLabel("Add a sub asset type to \(row.name)")
                        }
                        if !row.isNew {
                            Button(row.isHidden ? "Show" : "Hide") { model.toggleHidden(row.code) }
                                .font(.caption).frame(minHeight: 44)
                                .accessibilityLabel("\(row.isHidden ? "Show" : "Hide") \(row.name)")
                        }
                        Button("Delete", role: .destructive) { deleting = row }
                            .font(.caption).frame(minHeight: 44)
                            .accessibilityLabel("Delete \(row.isNew ? "new asset type" : row.name)")
                    }
                }
                .listRowBackground(Theme.panelRaised)
            }
            Button("Add asset type", systemImage: "plus") { model.addAssetType() }.listRowBackground(Theme.panelRaised)
        }
        .popupScroll()
    }

    private var deletingBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private func title(of row: EntryRow) -> String {
        let name = row.isNew ? "New asset type" : row.name
        let parent = row.parent.flatMap { code in model.rows.first { $0.code == code }?.name }
        return (parent.map { "\($0) · " } ?? "") + name + (row.isHidden ? " (hidden)" : "")
    }

    private func amountField(_ label: String, text: Binding<String>, row: EntryRow) -> some View {
        LabeledField(label) {
            TextField("—", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(title(of: row))
        }
    }

    private func save(confirmedClear: Bool = false) async {
        switch await model.save(confirmedClear: confirmedClear) {
        case let .saved(retyped):
            dismissPopup(systemDismiss)
            await onSaved(retyped)
        case .needsConfirmation:
            confirmsClear = true
        case .notSaved:
            break
        }
    }
}
