import FolioKit
import SwiftUI

/// One sector in the list: its name and the favorite star.
struct SectorRow: View {
    let sector: ResearchSector
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let open: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Theme.spacing) {
            Button(action: open) { details }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the analysis")
            Spacer(minLength: 0)
            Button(action: toggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? Theme.accent : Theme.muted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Remove \(sector.name) from favorites" : "Add \(sector.name) to favorites")
        }
        .accessibilityElement(children: .contain)
    }

    /// Only the name: the description and the saved analyses are on the sector's own page.
    private var details: some View {
        Text(sector.name)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }
}

#Preview {
    List {
        SectorRow(sector: DemoSectorsService.sectors[0], isFavorite: true) {} open: {}
        SectorRow(sector: DemoSectorsService.sectors[1], isFavorite: false) {} open: {}
    }
    .preferredColorScheme(.dark)
}
