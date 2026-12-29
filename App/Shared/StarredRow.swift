import SwiftUI

/// A row that opens on a tap, with a favorite star of its own.
struct StarredRow: View {
    let title: String
    let detail: String
    let isOn: Bool
    let open: () -> Void
    let toggle: () -> Void

    var body: some View {
        HStack {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Theme.muted).lineLimit(2) }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            StarButton(isOn: isOn, name: title, toggle: toggle)
        }
        .compactRow()
    }
}

struct StarButton: View {
    let isOn: Bool
    let name: String
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: isOn ? "star.fill" : "star")
                .foregroundStyle(isOn ? Theme.accent : Theme.muted)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Remove \(name) from favorites" : "Add \(name) to favorites")
    }
}
