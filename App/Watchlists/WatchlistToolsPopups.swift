import FolioKit
import SwiftUI
import UniformTypeIdentifiers

/// Choose a CSV file and send it. The same popup serves watchlists (everyone) and ETF types (admin account only).
struct CsvImportPopup: View {
    @State var model: CsvImportViewModel
    var onImported: () -> Void = {}
    @State private var choosing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame(model.title, message: model.explanation) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Market: \(model.market.title)").font(.subheadline).foregroundStyle(Theme.muted)
                if model.isWorking { ProgressView("Importing…") }
                if let result = model.result { Label(result, systemImage: "checkmark.circle").foregroundStyle(Theme.positive) }
                if let error = model.error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative) }
            }
        } footer: {
            Button(model.result == nil ? "Cancel" : "Done") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button("Choose file") { choosing = true }.buttonStyle(.popupPrimary).disabled(model.isWorking)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .plainText]) { outcome in
            switch outcome {
            case let .success(url):
                Task { await read(url) }
            case let .failure(error):
                model.fail(error.localizedDescription)
            }
        }
    }

    private func read(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            await model.run(fileName: url.lastPathComponent, contents: data)
            if model.result != nil { onImported() }
        } catch {
            model.fail(error.localizedDescription)
        }
    }
}

/// Which columns the web table shows and in which order. The phone keeps the same choice for the account; the list shows the
/// chosen columns first (drag to reorder), then every other column by group.
struct ColumnChooserPopup: View {
    @State var model: ColumnChooserViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame("Watchlist columns", message: "The same choice as on the web app. Each row shows the price and change, then the first three other chosen columns; the web table shows all of them.") {
            List {
                if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panelRaised) }
                Section("Shown, in this order") {
                    ForEach(model.chosen, id: \.self) { key in
                        HStack {
                            Text(label(key))
                            Spacer()
                            Button("Hide") { model.toggle(key) }.font(.subheadline).frame(minHeight: 44)
                                .accessibilityLabel("Hide \(label(key))")
                        }
                    }
                    .onMove { model.move(from: $0, to: $1) }
                }
                .listRowBackground(Theme.panelRaised)
                ForEach(WatchlistColumn.groups, id: \.self) { group in
                    let hidden = WatchlistColumn.all.filter { $0.group == group && !model.isChosen($0.key) }
                    if !hidden.isEmpty {
                        Section(group) {
                            ForEach(hidden) { column in
                                Button { model.toggle(column.key) } label: {
                                    HStack {
                                        Text(column.label)
                                        Spacer()
                                        Image(systemName: "plus.circle").accessibilityHidden(true)
                                    }
                                    .frame(minHeight: 44).contentShape(Rectangle())
                                }
                                .tint(Theme.text)
                                .accessibilityLabel("Show \(column.label)")
                            }
                        }
                        .listRowBackground(Theme.panelRaised)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .popupScroll()
        } footer: {
            Button("Reset") { model.reset() }.buttonStyle(.popupSecondary)
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button(model.isSaving ? "Saving…" : "Save") {
                Task { if await model.save() { dismissPopup(dismiss) } }
            }
            .buttonStyle(.popupPrimary).disabled(!model.hasChanges || model.isSaving || !model.isLoaded)
        }
        .task { if !model.isLoaded { await model.load() } }
    }

    private func label(_ key: String) -> String { WatchlistColumn.all.first { $0.key == key }?.label ?? key }
}

extension CsvImportViewModel: @retroactive Identifiable {
    nonisolated public var id: ObjectIdentifier { ObjectIdentifier(self) }
}

extension ColumnChooserViewModel: @retroactive Identifiable {
    nonisolated public var id: ObjectIdentifier { ObjectIdentifier(self) }
}
