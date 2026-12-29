import FolioKit
import SwiftUI

/// The short details of a point as small labelled chips that wrap onto the next line when they do not fit. A rating word, such as
/// Tailwind or Weak, and a level is green, yellow, orange or red.
struct FactChips: View {
    let facts: [ReportFact]
    /// The word being read aloud, when it is in one of the chips.
    var reading: ReadingWord?

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                let tone = fact.tone.map(Theme.color(of:))
                ReadableText(text: fact.display, reading: reading?.place == .fact(index) ? reading : nil)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tone?.opacity(0.15) ?? Theme.panelRaised, in: Capsule())
                    .overlay(Capsule().stroke(tone ?? Theme.border))
                    .foregroundStyle(tone ?? Theme.text)
            }
        }
    }
}

/// Places its children left to right and starts a new line when the row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + rowHeight), origins)
    }
}
