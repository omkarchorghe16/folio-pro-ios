import Foundation

/// One IPO from the US calendar or the India lists. Days are `yyyy-MM-dd`.
public struct IpoListing: Decodable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let symbol: String?
    public let name: String
    public let status: String
    public let exchange: String?
    public let industry: String?
    /// India only: regular (mainboard) or sme.
    public let issueType: String?
    /// US: the expected pricing date. India: the day bidding opens.
    public let date: String?
    public let endDate: String?
    public let priceLow: Double?
    public let priceHigh: Double?
    public let shares: Double?
    /// Full currency units.
    public let offerSize: Double?
    public let subscription: Double?

    public init(id: String, symbol: String? = nil, name: String, status: String, issueType: String? = nil,
                date: String? = nil, endDate: String? = nil, priceLow: Double? = nil, priceHigh: Double? = nil,
                offerSize: Double? = nil) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.status = status
        self.exchange = nil
        self.industry = nil
        self.issueType = issueType
        self.date = date
        self.endDate = endDate
        self.priceLow = priceLow
        self.priceHigh = priceHigh
        self.shares = nil
        self.offerSize = offerSize
        self.subscription = nil
    }
}

/// What the provider adds for one IPO. US and India fill different fields.
public struct IpoDetail: Decodable, Equatable, Sendable {
    public struct Timeline: Decodable, Equatable, Sendable {
        public let applicationStartDate, applicationEndDate, allotmentDate, refundInitiationDate, listingDate: String?
    }
    public struct Registrar: Decodable, Equatable, Sendable { public let name, website: String? }

    public var website, country: String?
    /// US: millions of dollars.
    public var marketCapitalization: Double?
    public var currentPrice, changePercentage: Double?
    public var lotSize, minimumQuantity: Int?
    public var faceValue, cutOffPrice, listingPrice: Double?
    public var listingExchange, rhpUrl, drhpUrl: String?
    public var timeline: Timeline?
    public var registrar: Registrar?

    public init() {}
}

public struct IpoStatus: Equatable, Identifiable, Sendable {
    public let status: String
    public let label: String
    public var id: String { status }
}

/// The statuses, sorting and wording of the web app's IPO page (`ipo-view.ts`).
public enum IpoView {
    public static func statuses(_ market: WatchlistMarket) -> [IpoStatus] {
        let pairs = market == .us
            ? [("expected", "Expected"), ("priced", "Priced"), ("filed", "Filed"), ("withdrawn", "Withdrawn")]
            : [("upcoming", "Upcoming"), ("open", "Open now"), ("closed", "Closed"), ("listed", "Listed")]
        return pairs.map { IpoStatus(status: $0.0, label: $0.1) }
    }

    static func day(_ text: String?) -> Date? {
        guard let text else { return nil }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    public static func formatDay(_ text: String?) -> String {
        day(text).map(formatDay) ?? PriceFormat.missing
    }

    /// `30 Dec 2026`.
    public static func formatDay(_ day: Date) -> String {
        day.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "en_GB")))
    }

    /// A plain sentence about where the IPO stands on `today`.
    public static func timing(_ ipo: IpoListing, today: Date = .now) -> String {
        func days(_ text: String?) -> Int? {
            day(text).flatMap { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: today), to: $0).day }
        }
        func ahead(_ count: Int) -> String { count == 1 ? "tomorrow" : "in \(count) days" }
        func ago(_ count: Int) -> String { count == 1 ? "yesterday" : "\(count) days ago" }
        let start = days(ipo.date)
        let end = days(ipo.endDate)
        switch ipo.status {
        case "expected":
            guard let start else { return "Date to be announced" }
            return start > 0 ? "Pricing expected \(ahead(start))" : start == 0 ? "Pricing expected today"
                : "Pricing was expected \(ago(-start)); not priced yet"
        case "priced":
            guard let start else { return "Priced" }
            return start > 0 ? "Prices \(ahead(start))" : start == 0 ? "Priced today" : "Priced \(ago(-start))"
        case "filed": return "Filed with the SEC"
        case "withdrawn": return "Withdrawn"
        case "upcoming":
            guard let start else { return "Dates to be announced" }
            return start > 0 ? "Bidding opens \(ahead(start))" : start == 0 ? "Bidding opens today" : "Bidding should have opened"
        case "open":
            guard let end else { return "Bidding is open" }
            return end > 0 ? "Bidding closes \(ahead(end))" : end == 0 ? "Bidding closes today" : "Bidding is open"
        case "closed": return end.map { "Bidding closed \(ago(-$0))" } ?? "Bidding closed"
        case "listed": return "Listed"
        default: return ipo.status
        }
    }

    /// Upcoming and open ones soonest first, the others newest first; then the user's saved order wins.
    public static func arranged(_ items: [IpoListing], status: String, order: [String]) -> [IpoListing] {
        let soonest = ["expected", "upcoming", "open"].contains(status)
        let byDay = items.enumerated().sorted { first, second in
            let a = day(first.element.date), b = day(second.element.date)
            if let a, let b, a != b { return soonest ? a < b : a > b }
            if (a == nil) != (b == nil) { return a != nil }
            return first.offset < second.offset
        }.map(\.element)
        let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return byDay.enumerated().sorted {
            (place[$0.element.id] ?? order.count, $0.offset) < (place[$1.element.id] ?? order.count, $1.offset)
        }.map(\.element)
    }

    public static func price(_ value: Double?, market: WatchlistMarket) -> String {
        PriceFormat.price(value, currency: market == .us ? "USD" : "INR")
    }

    public static func priceRange(_ ipo: IpoListing, market: WatchlistMarket) -> String {
        guard let low = ipo.priceLow ?? ipo.priceHigh, let high = ipo.priceHigh ?? ipo.priceLow else { return PriceFormat.missing }
        return low == high ? price(low, market: market) : "\(price(low, market: market)) – \(price(high, market: market))"
    }

    public static func size(_ amount: Double?, market: WatchlistMarket) -> String {
        amount.map { StockFigures.money($0, market: market) } ?? PriceFormat.missing
    }

    /// The facts of the detail screen; unknown ones are left out.
    public static func facts(_ ipo: IpoListing, detail: IpoDetail?, market: WatchlistMarket) -> [StockFigure] {
        func shown(_ text: String) -> String? { text == PriceFormat.missing ? nil : text }
        let quantity = detail?.minimumQuantity ?? detail?.lotSize
        let top = detail?.cutOffPrice ?? ipo.priceHigh
        // What one lot costs at the top of the band.
        let minimum = market == .india ? quantity.flatMap { count in top.map { $0 * Double(count) } } : nil
        let gain = detail?.currentPrice.flatMap { now in
            top.flatMap { $0 > 0 && market == .india ? (now - $0) / $0 * 100 : nil }
        }
        let rows: [(String, String?)] = [
            ("Symbol", ipo.symbol), ("Exchange", detail?.listingExchange ?? ipo.exchange), ("Industry", ipo.industry),
            ("Issue", ipo.issueType.map { $0 == "sme" ? "SME" : "Mainboard" }),
            (market == .us ? "Pricing date" : "Bidding opens", shown(formatDay(ipo.date))),
            ("Bidding closes", shown(formatDay(ipo.endDate))),
            ("Price", shown(priceRange(ipo, market: market))), ("Offer size", shown(size(ipo.offerSize, market: market))),
            ("Shares offered", ipo.shares.map { $0.formatted(.number.precision(.fractionLength(0))) }),
            ("Subscribed", ipo.subscription.map { String(format: "%.2f times", $0) }),
            ("Lot size", detail?.lotSize.map(String.init)),
            ("Minimum investment", minimum.map { price($0, market: market) }),
            ("Face value", detail?.faceValue.map { price($0, market: market) }),
            ("Allotment", shown(formatDay(detail?.timeline?.allotmentDate))),
            ("Listing", shown(formatDay(detail?.timeline?.listingDate))),
            ("Listing price", detail?.listingPrice.map { price($0, market: market) }),
            ("Price now", detail?.currentPrice.map { price($0, market: market) }),
            ("Since issue price", gain.map { PriceFormat.percent($0) }),
            ("Today", market == .us ? detail?.changePercentage.map { PriceFormat.percent($0) } : nil),
            ("Market value", detail?.marketCapitalization.map { StockFigures.money($0 * 1e6, market: .us) }),
            ("Country", detail?.country), ("Registrar", detail?.registrar?.name),
        ]
        return rows.compactMap { label, value in value.flatMap { $0.isEmpty ? nil : StockFigure(label: label, value: $0) } }
    }

    public static func links(_ detail: IpoDetail?) -> [ResearchLink] {
        [("Company website", detail?.website), ("Prospectus (RHP)", detail?.rhpUrl), ("Draft prospectus (DRHP)", detail?.drhpUrl),
         ("Registrar, allotment status", detail?.registrar?.website)].compactMap { name, address in
            // Only web pages are opened.
            address.flatMap(URL.init(string:)).flatMap { url in
                ["http", "https"].contains(url.scheme?.lowercased()) ? ResearchLink(name: name, url: url) : nil
            }
        }
    }
}
