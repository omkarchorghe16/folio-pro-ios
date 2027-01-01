import FolioKit
import SwiftUI

/// The two AI analyses topic by topic: figures in two columns, and texts one below the other at full width.
struct CompareAnalysisView: View {
    let first: CompareSideModel
    let second: CompareSideModel
    let topics: [CompareTopic]

    var body: some View {
        CompareCard(title: "Saved analyses") {
            CompareStatusRow(side: .first, model: first)
            Rectangle().fill(Theme.border.opacity(0.6)).frame(height: 0.5)
            CompareStatusRow(side: .second, model: second)
        }
        ForEach(topics) { topic in
            CompareCard(title: topic.title) {
                CompareRows(rows: topic.rows, style: .below, names: [first.item.title, second.item.title])
                if topic.hasTexts {
                    if !topic.rows.isEmpty { Rectangle().fill(Theme.border.opacity(0.6)).frame(height: 0.5) }
                    // Not for a side without an analysis: the card at the top says so once.
                    if first.analysis.shown != nil { CompareTexts(side: .first, name: first.item.title, topic: topic) }
                    if second.analysis.shown != nil { CompareTexts(side: .second, name: second.item.title, topic: topic) }
                }
            }
        }
        if !topics.isEmpty {
            Text("AI-generated estimates, can be wrong. Not investment advice.")
                .font(.caption).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Who wrote the analysis of a side and when, and the button that asks for a new one.
private struct CompareStatusRow: View {
    let side: CompareSide
    let model: CompareSideModel
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                CompareName(side: side, name: model.item.title)
                Text(status).font(.caption).foregroundStyle(Theme.muted)
                if let fetchBlock { Text(fetchBlock).font(.caption).foregroundStyle(Theme.muted) }
                if let message { Text(message).font(.caption).foregroundStyle(Theme.negative) }
            }
            Spacer(minLength: 0)
            if model.analysis.isWriting {
                ProgressView().controlSize(.small)
            } else {
                Button("Fetch AI", systemImage: "sparkles") { Task { await model.analysis.generate() } }
                    .buttonStyle(.compact)
                    .disabled(model.analysis.state == .loading || fetchBlock != nil)
                    .accessibilityLabel("Fetch AI for \(model.item.title)")
            }
        }
        .padding(.vertical, 4)
    }

    private var fetchBlock: String? {
        AIAnswers.fetchBlock(generatedAt: model.analysis.shown?.generatedAt, isAdmin: environment.session.isAdmin)
    }

    private var message: String? {
        if case let .failed(text) = model.analysis.state { text } else { model.analysis.message }
    }

    private var status: String {
        if model.analysis.isWriting { return "Writing the analysis…" }
        if let shown = model.analysis.shown {
            return shown.providerName + (shown.generatedAt.map { " · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "")
        }
        return model.analysis.state == .loading ? "Loading…" : "Not analysed yet"
    }
}

private struct CompareName: View {
    let side: CompareSide
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(side.color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(name).font(.footnote.weight(.semibold)).lineLimit(2)
        }
    }
}

/// What one side says about a topic: the first findings, and the rest after a tap.
private struct CompareTexts: View {
    let side: CompareSide
    let name: String
    let topic: CompareTopic
    @State private var isOpen = false
    private static let few = 3

    private struct Item: Identifiable {
        let id: Int
        let heading: String?
        let line: ReportLine
    }

    private var items: [Item] {
        topic.texts(side).flatMap { text in
            text.lines.enumerated().map { ($0.offset == 0 ? text.title : nil, $0.element) }
        }
        .enumerated().map { Item(id: $0.offset, heading: $0.element.0, line: $0.element.1) }
    }

    var body: some View {
        let items = items
        VStack(alignment: .leading, spacing: 8) {
            CompareName(side: side, name: name)
            if items.isEmpty { Text("Nothing on this.").font(.footnote).foregroundStyle(Theme.muted) }
            ForEach(isOpen ? items[...] : items.prefix(Self.few)) { item in
                if let heading = item.heading { Text(heading).font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted) }
                finding(item.line)
            }
            if items.count > Self.few {
                Button(isOpen ? "Show fewer" : "Show all \(items.count)") { withAnimation { isOpen.toggle() } }
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.link).buttonStyle(.plain)
                    .frame(minHeight: 44).contentShape(Rectangle())
                    .accessibilityLabel(isOpen ? "Show fewer of \(name)" : "Show all \(items.count) of \(name)")
            }
        }
        .padding(.vertical, 10)
    }

    private func finding(_ line: ReportLine) -> some View {
        let tone = line.title.flatMap(AnalysisTone.of(title:)) ?? AnalysisTone.of(title: topic.title) ?? line.facts.lazy.compactMap(\.tone).first
        return VStack(alignment: .leading, spacing: 4) {
            if let title = line.title { Text(title).font(.footnote.weight(.semibold)) }
            if !line.facts.isEmpty { FactChips(facts: line.facts) }
            if !line.text.isEmpty { ExpandableText(text: line.text).foregroundStyle(line.title == nil ? Theme.text : Theme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 10)
        // The colour of the finding; grey when it is neither good nor bad.
        .overlay(alignment: .leading) { Capsule().fill(tone.map(Theme.color(of:)) ?? Theme.border).frame(width: 3) }
    }
}
