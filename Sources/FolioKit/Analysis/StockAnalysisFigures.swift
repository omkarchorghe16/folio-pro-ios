import Foundation

/// The fundamentals and the order book of a stock analysis; older analyses have neither.
extension AnalysisReport.Builder {
    mutating func fundamentals(_ content: JSONValue) {
        for group in content["groups"].list {
            var facts: [ReportFact] = []
            var notes: [String] = []
            if let rating = group["rating"].word { facts.append(ReportFact(label: nil, value: rating)) }
            for metric in group["metrics"].list {
                guard let label = metric["label"].text, let value = metric["value"].text else { continue }
                if value.count <= 34 {
                    facts.append(ReportFact(label: label, value: value))
                } else {
                    notes.append("\(label): \(value)")
                }
                if let note = metric["note"].text { notes.append("\(label): \(note)") }
            }
            line(group["name"].text, notes.isEmpty ? nil : notes.joined(separator: "\n\n"), facts: facts)
        }
        line(nil, content["assessment"].text)
        if let asOf = content["asOf"].text { line(nil, "As of \(asOf).") }
        section("Fundamentals")
    }

    /// Amounts are US$ billion for a US stock and ₹ crore for an Indian one.
    mutating func orderBook(_ book: JSONValue, market: WatchlistMarket) {
        func money(_ value: JSONValue) -> String? {
            guard let amount = value.number else { return nil }
            let locale = Locale(identifier: market == .india ? "en_IN" : "en_US")
            let text = amount.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
            return market == .india ? "₹\(text) Cr" : "US$\(text) billion"
        }
        if let amount = money(book["amount"]) {
            line(amount, nil, facts: [
                book["asOf"].text.map { ReportFact(label: "As of", value: $0) },
                book["yearsOfRevenue"].text.map { ReportFact(label: "Years of revenue", value: $0) },
                book["percentOfMarketValue"].text.map { ReportFact(label: "Of the market value", value: "\($0)%") },
            ].compactMap { $0 })
        }
        for point in book["history"].list {
            if let period = point["period"].text, let amount = money(point["amount"]) {
                line(period, nil, facts: [ReportFact(label: nil, value: amount)])
            }
        }
        chart(ReportChart.columns(book["history"].list.compactMap { point in
            guard let period = point["period"].text, let value = point["amount"].number, let amount = money(point["amount"]) else { return nil }
            return ChartPoint(label: period, value: value, display: amount)
        }))
        line(nil, book["note"].text)
        section("Order book")
    }
}
