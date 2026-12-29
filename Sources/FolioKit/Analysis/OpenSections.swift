import Foundation

extension AnalysisReport {
    /// The parts a provider added beyond the fixed fields of a stock, ETF or sector analysis (the answer's `sections`),
    /// then the news found for it. The prompt decides these sections, so the app shows whatever it receives.
    /// Line numbers continue after `existing`, and a title that is already taken gets " (more)" so every section keeps
    /// its own identity in the list.
    public static func openSections(_ content: JSONValue, after existing: [ReportSection]) -> [ReportSection] {
        var nextID = (existing.flatMap(\.lines).map(\.id).max() ?? -1) + 1
        var taken = Set(existing.map(\.title))
        var result: [ReportSection] = []

        func add(_ wanted: String, _ lines: [(String?, String?, [ReportFact], [ReportFact])], chart: ReportChart.Kind? = nil, chartTitle: String? = nil) {
            let made = lines.filter { $0.0 != nil || $0.1 != nil }
            guard !made.isEmpty else { return }
            var title = wanted
            while taken.contains(title) { title += " (more)" }
            taken.insert(title)
            let shown = made.map { pair in
                defer { nextID += 1 }
                return ReportLine(id: nextID, title: pair.0, text: pair.1 ?? "", symbol: nil, facts: pair.2, cells: pair.3)
            }
            result.append(ReportSection(title: title, lines: shown, chart: chart.map { ReportChart($0, title: chartTitle, after: shown) }))
        }

        for section in content["sections"].list.prefix(40) {
            guard let title = section["title"].text else { continue }
            var lines: [(String?, String?, [ReportFact], [ReportFact])] = []
            if let text = section["text"].text { lines.append((nil, text, [], [])) }
            for bullet in section["bullets"].list.compactMap(\.text) { lines.append((nil, bullet, [], [])) }
            let columns = section["columns"].list.compactMap(\.text)
            for row in section["rows"].list {
                let cells = row["cells"].list.map { $0.text ?? "—" }
                guard let first = cells.first else { continue }
                let rest = cells.dropFirst().enumerated().map { index, cell in
                    ReportFact(label: index + 1 < columns.count ? columns[index + 1] : nil, value: cell)
                }
                // A cell with only a rating word, such as "Tailwind", is a coloured chip.
                let texts = rest.filter { $0.tone == nil }.map(\.display)
                lines.append((first, texts.isEmpty ? nil : texts.joined(separator: ReportLine.cellSeparator), rest.filter { $0.tone != nil }, rest))
            }
            let amounts = ColumnFigures.first(of: section["rows"].list.map { $0["cells"].list.map { $0.text ?? "" } })
            add(title, lines, chart: amounts.map { .bars($0.points, isChange: false) },
                chartTitle: amounts.flatMap { columns.indices.contains($0.column) ? columns[$0.column] : nil })
        }

        add("News", content["news"].list.prefix(15).compactMap { item in
            guard let headline = item["headline"].text else { return nil }
            let details = [item["publisher"].text, item["date"].text].compactMap { $0 }.joined(separator: " · ")
            return (headline, details.isEmpty ? nil : details, [], [])
        })
        return result
    }
}
