import FolioKit
import SwiftUI
import WidgetKit

@main
struct FolioWidgets: WidgetBundle {
    var body: some Widget { PortfolioWidget() }
}

/// The portfolio total and day change of each market, as the app last loaded them.
struct PortfolioWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PortfolioWidget", provider: PortfolioProvider()) { entry in
            PortfolioWidgetView(entry: entry)
                .containerBackground(Theme.background, for: .widget)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("Portfolio")
        .description("Your total and day change, as of the last time you opened the app.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PortfolioEntry: TimelineEntry {
    let date: Date
    let snapshot: PortfolioSnapshot?
}

struct PortfolioProvider: TimelineProvider {
    func placeholder(in context: Context) -> PortfolioEntry { PortfolioEntry(date: .now, snapshot: .sample(at: .now)) }

    func getSnapshot(in context: Context, completion: @escaping (PortfolioEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : PortfolioEntry(date: .now, snapshot: FilePortfolioSnapshotStore().load()))
    }

    /// The app reloads the widget when it has new figures. The second entry only turns the time into a date after midnight.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PortfolioEntry>) -> Void) {
        let snapshot = FilePortfolioSnapshotStore().load()
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        completion(Timeline(entries: [PortfolioEntry(date: .now, snapshot: snapshot), PortfolioEntry(date: midnight, snapshot: snapshot)],
                            policy: .never))
    }
}

struct PortfolioWidgetView: View {
    let entry: PortfolioEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snapshot = entry.snapshot, !snapshot.markets.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                let layout = family == .systemSmall ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.spacing))
                layout {
                    ForEach(snapshot.markets) { MarketFigures(figures: $0, hidden: snapshot.amountsHidden) }
                }
                Spacer(minLength: 0)
                if let asOf = snapshot.asOf {
                    Text("As of \(time(asOf))").font(.caption2).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "chart.pie").foregroundStyle(Theme.primary).accessibilityHidden(true)
                Text("Open Folio Pro to show your portfolio here.").font(.footnote).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func time(_ date: Date) -> String {
        Calendar.current.isDate(date, inSameDayAs: entry.date) ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }
}

private struct MarketFigures: View {
    let figures: PortfolioSnapshot.Market
    let hidden: Bool
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 1 : 4) {
            Text(figures.market.title).font(.caption2.weight(.semibold)).foregroundStyle(Theme.muted)
            Text(hidden ? "••••" : PriceFormat.price(figures.value, currency: figures.currency))
                .font(family == .systemSmall ? .headline : .title2.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .privacySensitive()
                .accessibilityLabel(hidden ? "Total hidden" : "Total \(PriceFormat.price(figures.value, currency: figures.currency))")
            if let percent = figures.dayChangePercent {
                HStack(spacing: 4) {
                    if !hidden, let change = figures.dayChange { Text(PriceFormat.change(change)).privacySensitive() }
                    Text(hidden || figures.dayChange == nil ? PriceFormat.percent(percent) : "(\(PriceFormat.percent(percent)))")
                }
                .font(family == .systemSmall ? .caption : .subheadline).monospacedDigit().foregroundStyle(percent < 0 ? Theme.negative : Theme.positive)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Day change")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview(as: .systemSmall) { PortfolioWidget() } timeline: {
    PortfolioEntry(date: .now, snapshot: .sample(at: .now))
    PortfolioEntry(date: .now, snapshot: nil)
}
