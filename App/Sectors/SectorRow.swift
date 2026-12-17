import FolioKit
import SwiftUI

/// One sector in the list: name, description, what is saved for it, and the favorite star.
struct SectorRow: View {
    let sector: ResearchSector
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(alignment: .top, spacing: Theme.spacing) {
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

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(sector.name)
                .font(.headline)
            if let description = sector.description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2)
            }
            analysisLine
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private var analysisLine: some View {
        if sector.hasSavedAnalysis {
            let providers = sector.providerLabels.joined(separator: ", ")
            let age = sector.lastGeneratedAt?.formatted(.relative(presentation: .named))
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                Text(age.map { "\(providers) · \($0)" } ?? providers)
            }
            .font(.caption)
            .foregroundStyle(Theme.primary)
        } else {
            Text("No saved analysis")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
    }
}

#Preview {
    List {
        SectorRow(sector: DemoSectorsService.sectors[0], isFavorite: true) {} open: {}
        SectorRow(sector: DemoSectorsService.sectors[1], isFavorite: false) {} open: {}
    }
    .preferredColorScheme(.dark)
}
