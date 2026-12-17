import FolioKit
import SwiftUI

/// Records the current month's amounts of one market.
struct EntryEditorSheet: View {
    @State private var model: EntryFormModel
    @State private var confirmsDiscard = false
    @State private var confirmsClear = false
    @Environment(\.dismiss) private var dismiss
    private let onSaved: ([String]) async -> Void

    init(service: any PortfolioServicing, market: WatchlistMarket, onSaved: @escaping ([String]) async -> Void) {
        _model = State(initialValue: EntryFormModel(service: service, market: market))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            content
                .background(Theme.background)
                .navigationTitle("Update \(model.market.title)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { if model.hasChanges { confirmsDiscard = true } else { dismiss() } }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }.disabled(model.state != .ready || model.isSaving)
                    }
                }
                .confirmationDialog("Discard your unsaved changes?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                    Button("Discard", role: .destructive) { dismiss() }
                }
                .confirmationDialog("Remove all current \(model.market.title) entries?", isPresented: $confirmsClear,
                                    titleVisibility: .visible) {
                    Button("Remove all", role: .destructive) { Task { await save(confirmedClear: true) } }
                }
        }
        .interactiveDismissDisabled(model.hasChanges || model.isSaving)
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
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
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
                    if row.isNew {
                        TextField("Name", text: $row.name)
                    }
                    if model.isSummed(row) {
                        Text("The total of its sub asset types below.").foregroundStyle(Theme.muted)
                    }
                    amountField("Invested", text: $row.invested, row: row)
                    amountField("Value now", text: $row.value, row: row)
                } header: {
                    HStack {
                        Text(title(of: row))
                        Spacer()
                        if !row.isNew {
                            Button(row.isHidden ? "Show" : "Hide") { model.toggleHidden(row.code) }
                                .font(.caption).frame(minHeight: 44)
                                .accessibilityLabel("\(row.isHidden ? "Show" : "Hide") \(row.name)")
                        }
                    }
                }
                .listRowBackground(Theme.panel)
            }
            Button("Add asset type", systemImage: "plus") { model.addAssetType() }.listRowBackground(Theme.panel)
        }
        .themedScroll()
    }

    private func title(of row: EntryRow) -> String {
        let name = row.isNew ? "New asset type" : row.name
        let parent = row.parent.flatMap { code in model.rows.first { $0.code == code }?.name }
        return (parent.map { "\($0) · " } ?? "") + name + (row.isHidden ? " (hidden)" : "")
    }

    private func amountField(_ label: String, text: Binding<String>, row: EntryRow) -> some View {
        LabeledContent(label) {
            TextField("—", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(title(of: row))
        }
    }

    private func save(confirmedClear: Bool = false) async {
        switch await model.save(confirmedClear: confirmedClear) {
        case let .saved(retyped):
            dismiss()
            await onSaved(retyped)
        case .needsConfirmation:
            confirmsClear = true
        case .notSaved:
            break
        }
    }
}
