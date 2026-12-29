import FolioKit
import SwiftUI

/// The named filters of the screener: choose one, save the current ones, delete one.
struct ScreenerPresetMenu: View {
    let model: ScreenerViewModel
    /// The markets the admin left on; a set of another market is not offered.
    let markets: [ResearchMarket]
    let save: () -> Void

    var body: some View {
        let presets = model.presets.filter { markets.contains($0.filters.market) }
        Menu {
            if !presets.isEmpty {
                Section("Saved filters") {
                    ForEach(presets) { preset in
                        Button { Task { await model.apply(preset) } } label: {
                            Text(preset.name)
                            Text("\(preset.filters.market.title), \(preset.filters.chosenCount) chosen")
                            if preset.filters == model.filters { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            Button("Save these filters…", systemImage: "plus", action: save).disabled(model.filters.chosenCount == 0)
            if !presets.isEmpty {
                Menu("Delete saved filters", systemImage: "trash") {
                    ForEach(presets) { preset in Button(preset.name, role: .destructive) { model.deletePreset(preset) } }
                }
            }
        } label: {
            Label("Saved filters", systemImage: "bookmark")
        }
    }
}

/// Asks for the name.
struct ScreenerPresetPopup: View {
    let model: ScreenerViewModel
    @State private var name = ""
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var replaces: Bool { model.presets.contains { $0.id == trimmed.lowercased() } }

    var body: some View {
        PopupFrame("Save these filters", message: "They stay on this phone.") {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Name, such as Steady dividends", text: $name)
                    .focused($isTyping)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Theme.buttonBorder))
                    .accessibilityLabel("Name")
                    .onChange(of: name) { _, text in
                        if text.count > ScreenerPreset.nameLimit { name = String(text.prefix(ScreenerPreset.nameLimit)) }
                    }
                if replaces { Text("Replaces the saved filters of this name.").font(.footnote).foregroundStyle(Theme.accent) }
            }
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button(replaces ? "Replace" : "Save", action: save).buttonStyle(.popupPrimary).disabled(trimmed.isEmpty)
        }
        .onAppear { isTyping = true }
    }

    private func save() {
        if model.savePreset(named: name) { dismissPopup(dismiss) }
    }
}
