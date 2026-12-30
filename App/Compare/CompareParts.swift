import FolioKit
import SwiftUI

/// A titled card of the comparison.
struct CompareCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote.weight(.semibold))
                .foregroundStyle(AnalysisTone.of(title: title).map(Theme.color(of:)) ?? Theme.text)
                .accessibilityAddTraits(.isHeader)
                .id(title)
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 4)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).stroke(Theme.border))
        }
    }
}

/// Rows with a thin line between them.
struct CompareRows: View {
    enum Style {
        /// Short values on both sides of their label, on one line.
        case beside
        /// The label above the two values, for longer values and notes.
        case below
    }

    let rows: [ComparisonRow]
    let style: Style
    let names: [String]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            if index > 0 { Rectangle().fill(Theme.border.opacity(0.6)).frame(height: 0.5) }
            Group {
                if style == .beside, !typeSize.isAccessibilitySize { beside(row) } else { below(row) }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityLabel(row.label)
            .accessibilityValue(CompareSide.allCases.map { spoken(row, $0) }.joined(separator: ", "))
        }
    }

    private func beside(_ row: ComparisonRow) -> some View {
        HStack(spacing: 8) {
            value(row, .first).frame(maxWidth: .infinity, alignment: .leading)
            Text(row.label).font(.caption).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                .containerRelativeFrame(.horizontal) { width, _ in width * 0.3 }
            value(row, .second).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(minHeight: 38)
    }

    private func below(_ row: ComparisonRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.label).font(.caption).foregroundStyle(Theme.muted)
            HStack(alignment: .top, spacing: 14) {
                ForEach(CompareSide.allCases) { side in
                    VStack(alignment: .leading, spacing: 1) {
                        value(row, side)
                        if let note = row.note(side) { Text(note).font(.caption).foregroundStyle(Theme.muted) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func value(_ row: ComparisonRow, _ side: CompareSide) -> some View {
        let isBetter = row.better == side
        return HStack(spacing: 4) {
            if isBetter { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
            Text(row.value(side)).fontWeight(isBetter ? .semibold : .medium).monospacedDigit()
        }
        .foregroundStyle(isBetter ? Theme.positive : row.value(side) == PriceFormat.missing ? Theme.muted : Theme.text)
    }

    private func spoken(_ row: ComparisonRow, _ side: CompareSide) -> String {
        let value = row.value(side) == PriceFormat.missing ? "not known" : row.value(side)
        return [names[side.rawValue], value + (row.better == side ? ", better" : ""), row.note(side)].compactMap { $0 }.joined(separator: " ")
    }
}

/// The latest figures of both sides.
struct CompareFiguresView: View {
    let first: CompareSideModel
    let second: CompareSideModel
    let groups: [ComparisonGroup]

    var body: some View {
        let sides = [first, second]
        ForEach(sides) { side in
            if let message = side.message {
                Label("\(side.item.title): \(message)", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Theme.negative).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        if sides.contains(where: { $0.message != nil }) {
            Button("Retry", systemImage: "arrow.clockwise") { for side in sides { Task { await side.load() } } }.buttonStyle(.compact)
        }
        if groups.isEmpty {
            if sides.contains(where: \.isLoadingFigures) {
                ProgressView("Loading the figures…").padding(.top, 40)
            } else if sides.allSatisfy({ $0.message == nil }) {
                ContentUnavailableView("No figures", systemImage: "tray", description: Text("Nothing is known about these two yet."))
            }
        }
        ForEach(groups) { group in
            CompareCard(title: group.title) { CompareRows(rows: group.rows, style: .beside, names: sides.map(\.item.title)) }
        }
        if !groups.isEmpty {
            Text("✓ marks the better figure, only where that is clear. P/E, size and beta are never marked.")
                .font(.caption).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
