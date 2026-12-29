import Foundation

/// One headline, with every stock of the watchlist it was found for.
public struct NewsItem: Equatable, Identifiable, Sendable {
    public let headline: String
    public let publisher: String?
    /// "2026-12-28", or nil when the source gave no date.
    public let day: String?
    public internal(set) var stocks: [StockRef]
    public var id: String { headline }

    /// "MSFT, AAPL · Demo Times".
    public var detail: String {
        [stocks.map(\.symbol).joined(separator: ", "), publisher].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The headlines of one day, newest day first.
public struct NewsDay: Equatable, Identifiable, Sendable {
    /// Empty for headlines without a date, which come last.
    public let id: String
    public let title: String
    public let items: [NewsItem]

    static func key(of date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The days are compared as texts, so that a time zone never moves a headline to another day.
    static func days(_ items: [NewsItem], now: Date, calendar: Calendar = .current) -> [NewsDay] {
        let today = key(of: now, calendar: calendar)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now).map { key(of: $0, calendar: calendar) }
        return Dictionary(grouping: items) { $0.day ?? "" }.sorted { $0.key > $1.key }.map { day, items in
            let title = switch day {
            case "": "No date"
            case today: "Today"
            case yesterday: "Yesterday"
            default: longTitle(day, calendar: calendar)
            }
            return NewsDay(id: day, title: title, items: items)
        }
    }

    private static func longTitle(_ day: String, calendar: Calendar) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return day }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
    }
}

extension SavedAnalysis {
    func news(for stock: StockRef) -> [NewsItem] {
        content["news"].list.compactMap { item in
            guard let headline = item["headline"].text else { return nil }
            let day = item["date"].text.map { String($0.prefix(10)) }
            let isDay = day?.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil
            return NewsItem(headline: headline, publisher: item["publisher"].text, day: isDay ? day : nil, stocks: [stock])
        }
    }
}
