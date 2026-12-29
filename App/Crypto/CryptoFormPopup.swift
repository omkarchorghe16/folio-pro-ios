import FolioKit
import SwiftUI

/// Adds a group of coins, or a coin with the groups it belongs to.
struct CryptoFormPopup: View {
    @Bindable var model: CryptoFormModel
    let onAdded: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame(model.kind == .group ? "Add a group of coins" : "Add a coin") {
            Form {
                Section {
                    if model.kind == .group {
                        TextField("Group name", text: $model.name)
                        TextField("Short description (optional)", text: $model.about)
                    } else {
                        TextField("Ticker, such as BTC", text: $model.symbol).textInputAutocapitalization(.characters)
                        TextField("Coin name (optional)", text: $model.name)
                    }
                } footer: {
                    if let error = model.error { Text(error).foregroundStyle(Theme.negative) }
                }
                .autocorrectionDisabled()
                .listRowBackground(Theme.panelRaised)
                if model.kind == .coin {
                    Section("Put it in") {
                        ForEach(model.groups) { group in
                            let isTicked = model.chosen.contains(group.id)
                            Button { model.toggle(group) } label: {
                                HStack {
                                    Image(systemName: isTicked ? "checkmark.square.fill" : "square").foregroundStyle(Theme.primary)
                                    Text(group.name)
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isTicked ? .isSelected : [])
                        }
                        if model.groups.isEmpty { Text("Add a group first.").foregroundStyle(Theme.muted) }
                    }
                    .listRowBackground(Theme.panelRaised)
                }
            }
            .popupScroll()
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button(model.isSaving ? "Adding…" : "Add") {
                Task {
                    guard await model.save() else { return }
                    dismissPopup(dismiss)
                    await onAdded()
                }
            }
            .buttonStyle(.popupPrimary).disabled(model.isSaving)
        }
        .onTapOutsidePopup { if !model.isSaving { dismissPopup(dismiss) } }
    }
}

#Preview {
    CryptoFormPopup(model: CryptoFormModel(kind: .coin, groups: [CryptoGroup(id: 1, name: "Layer 1", coinIds: [])],
                                           service: DemoCryptoCatalogService())) {}
        .preferredColorScheme(.dark)
}
