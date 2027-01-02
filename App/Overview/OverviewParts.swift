import FolioKit
import SwiftUI

/// The two parts of a research page: what matters now, and the whole list.
enum OverviewPart: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case all = "All"
    var id: String { rawValue }
}

/// The switch between the overview and the list, as the first row of the page.
struct OverviewPicker: View {
    @Binding var part: OverviewPart

    var body: some View {
        Picker("Part", selection: $part) { ForEach(OverviewPart.allCases) { Text($0.rawValue).tag($0) } }
            .pickerStyle(.segmented)
            .compactRow()
    }
}

/// A row of an overview: a name with one line of detail, and one figure with a colored change.
struct OverviewRow: View {
    let title: String
    var detail = ""
    var value = ""
    var change: Double?
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With very large text the figures go under the name.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        Button(action: open) {
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).oneLine()
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Theme.muted).oneLine() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty { Text(value).font(.subheadline.weight(.medium)).monospacedDigit() }
                if let change {
                    Text(PriceFormat.percent(change)).font(.footnote.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(change > 0 ? Theme.positive : change < 0 ? Theme.negative : Theme.muted)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .compactRow()
    }
}

/// The newest saved AI analyses of a page with their verdict. Nothing here asks an AI.
struct LatestAnalysesSection: View {
    let overview: OverviewModel
    /// Nil for an analysis the page cannot open; it is left out.
    let item: (LatestAnalysis) -> OverviewAnalysis?
    let open: (AnalysisSubject) -> Void

    var body: some View {
        let rows = overview.rows(item)
        Section("Latest AI analyses") {
            if let problem = overview.latestProblem { OverviewProblem(text: problem) }
            ForEach(rows) { row in
                Button { open(row.subject) } label: { LatestAnalysisLabel(row: row) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the analysis")
                    .compactRow()
            }
            if rows.isEmpty {
                if overview.isLoading {
                    ProgressView("Loading the latest analyses…").frame(maxWidth: .infinity).compactRow()
                } else if overview.latestProblem == nil {
                    Text("No analysis is saved yet. Open an item and use Fetch AI to write one.")
                        .font(.footnote).foregroundStyle(Theme.muted).compactRow()
                }
            }
        }
    }
}

private struct LatestAnalysisLabel: View {
    let row: OverviewAnalysis
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let heading = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        let ratings = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 3) {
            heading {
                Text(row.title).font(.subheadline.weight(.semibold)).oneLine().frame(maxWidth: .infinity, alignment: .leading)
                if let day = row.analysis.generatedAt {
                    Text(IpoView.formatDay(day)).font(.caption).foregroundStyle(Theme.muted)
                }
            }
            if !row.analysis.ratings.isEmpty {
                ratings {
                    ForEach(row.analysis.ratings, id: \.self) { rating in
                        Text(rating.text).font(.caption.weight(.semibold)).foregroundStyle(rating.tone.map(Theme.color(of:)) ?? Theme.muted)
                    }
                }
            }
            if let summary = row.analysis.summary, !summary.isEmpty {
                Text(summary).font(.caption).foregroundStyle(Theme.muted).lineLimit(isLarge ? 4 : 2)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct OverviewProblem: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.negative).compactRow()
    }
}

#Preview {
    List {
        OverviewPicker(part: .constant(.overview))
        OverviewRow(title: "DDD", detail: "Delta Fund", value: "$100.00", change: 1.25) {}
    }
    .themedScroll()
    .preferredColorScheme(.dark)
}
