import SwiftUI

/// The order of a list, as a small menu button. A figure that is missing puts its row at the end.
struct SortMenu<Order: Hashable & Identifiable>: View {
    @Binding var selection: Order
    let choices: [Order]
    let title: (Order) -> String

    var body: some View {
        Menu {
            Picker("Sort", selection: $selection) { ForEach(choices) { Text(title($0)).tag($0) } }
        } label: {
            Image(systemName: "line.3.horizontal.decrease").foregroundStyle(Theme.link)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Sort")
        .accessibilityValue(title(selection))
    }
}
