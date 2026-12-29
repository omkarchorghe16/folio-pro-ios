import FolioKit
import SwiftUI

// The building blocks of a phone-sized page: low rows, a colored badge for the one figure that matters, figures side by side,
// and small buttons. Every control keeps a tap area of 44 points, also when it looks smaller.

extension View {
    /// A list row on the panel color with little space above and below its content.
    func compactRow(background: Color = Theme.panel) -> some View {
        listRowBackground(background).listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
    }
}

/// The heading of a section: small and muted, so the figures stand out.
struct CompactHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            if let detail { Text(detail).font(.caption).foregroundStyle(Theme.muted) }
        }
        .textCase(nil)
    }
}

/// The figure at the end of a stock's row: dark text on green, red or grey. A tap shows the next figure in every row.
struct FigureBadge: View {
    let figure: RowFigure
    let next: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var width: CGFloat = 76

    var body: some View {
        Button(action: next) {
            Text(figure.text)
                .font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(isColored ? Theme.background : Theme.text)
                .padding(.horizontal, 6)
                .frame(width: min(width, 150))
                .padding(.vertical, 5)
                .background(fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(figure.label), \(figure.text)")
        .accessibilityHint("Shows the next figure in every row")
    }

    private var isColored: Bool { figure.direction == .up || figure.direction == .down }

    private var fill: Color {
        switch figure.direction {
        case .up: Theme.positive
        case .down: Theme.negative
        default: Theme.buttonFill
        }
    }
}

/// Symbol and name, one or two figures, and the badge: the same row for a watchlist, a holding and an ETF.
struct CompactStockRow<Middle: View>: View {
    let symbol: String
    let detail: String
    var isFavorite = false
    let value: String
    var isLoading = false
    let figure: RowFigure?
    let open: () -> Void
    let nextFigure: () -> Void
    @ViewBuilder var middle: Middle
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With very large text the figures go under the name.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button(action: open) {
                layout {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(symbol).font(.subheadline.weight(.semibold)).lineLimit(1)
                            if isFavorite {
                                Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.accent).accessibilityLabel("Favorite")
                            }
                        }
                        if !detail.isEmpty {
                            Text(detail).font(.caption).foregroundStyle(Theme.muted).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    middle
                    if isLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(value).font(.subheadline.weight(.medium)).monospacedDigit().lineLimit(1).layoutPriority(1)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the details")
            if let figure { FigureBadge(figure: figure, next: nextFigure) }
        }
    }
}

extension CompactStockRow where Middle == EmptyView {
    init(symbol: String, detail: String, isFavorite: Bool = false, value: String, isLoading: Bool = false, figure: RowFigure?,
         open: @escaping () -> Void, nextFigure: @escaping () -> Void) {
        self.init(symbol: symbol, detail: detail, isFavorite: isFavorite, value: value, isLoading: isLoading, figure: figure,
                  open: open, nextFigure: nextFigure) { EmptyView() }
    }
}

/// Labels and values side by side in two columns (one with very large text), each on one line.
struct FigureGrid: View {
    let figures: [(label: String, value: String)]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 20), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(figures, id: \.label) { figure in
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Text(figure.label).foregroundStyle(Theme.muted)
                        Spacer(minLength: 4)
                        Text(figure.value).fontWeight(.medium).monospacedDigit().layoutPriority(1)
                    }
                    .font(.footnote).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.75)
                    .padding(.vertical, 6)
                    Rectangle().fill(Theme.border.opacity(0.6)).frame(height: 0.5)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
    }
}

extension View {
    /// One line at the usual text sizes; as many as it needs with very large text, where a cut text says too little.
    func oneLine() -> some View { modifier(OneLine()) }
}

private struct OneLine: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View { content.lineLimit(typeSize.isAccessibilitySize ? nil : 1) }
}

/// A caption over a value, for the few figures under a total.
struct StatColumn: View {
    let label: String
    let value: String
    var color = Theme.text

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).foregroundStyle(Theme.muted)
            Text(value).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(color)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A small grey button (blue text, red when it deletes) that still has a tap area of 44 points.
struct CompactButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(CompactLabelStyle())
            .font(.footnote.weight(.semibold)).lineLimit(1)
            .foregroundStyle(configuration.role == .destructive ? Theme.negative : Theme.link)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Theme.buttonFill, in: Capsule())
            .opacity(configuration.isPressed || !isEnabled ? 0.5 : 1)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// Icon and text close together (a list's own style keeps room for a column of icons).
private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

extension ButtonStyle where Self == CompactButtonStyle {
    static var compact: CompactButtonStyle { CompactButtonStyle() }
}

/// A long text cut to a few lines, with a button for the rest.
struct ExpandableText: View {
    let text: String
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text).font(.footnote).lineLimit(isOpen ? nil : 4).padding(.top, 6)
            if text.count > 180 {
                Button(isOpen ? "Show less" : "Show more") { withAnimation { isOpen.toggle() } }
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.link).buttonStyle(.plain)
                    .frame(minHeight: 44)
            }
        }
        .padding(.bottom, text.count > 180 ? 0 : 6)
    }
}
