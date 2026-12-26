import Foundation

/// A column the web app's watchlist table can show. The list and its order are the web app's
/// (folio-pro-ui, `features/watchlists/watchlist-columns.ts`); the choice is saved in folio-portfolio-api for the account, so a
/// column picked on the phone is picked on the web too. Keep the two lists in step when the web adds a column.
public struct WatchlistColumn: Equatable, Hashable, Sendable, Identifiable {
    public let key: String
    public let label: String
    public let group: String

    public var id: String { key }

    /// Money columns held in full currency units, shown as T / B / M.
    public var isAmount: Bool { Self.amountKeys.contains(key) }
    /// Columns holding a percentage number.
    public var isPercent: Bool { Self.percentKeys.contains(key) }

    /// The columns the row of the phone already shows, so they are not repeated as extra values.
    public static let rowKeys: Set<String> = ["symbol", "name", "price", "change", "trend", "assetType", "image", "description", "pros", "cons"]

    /// A value of this column as short text for a phone row: T / B / M (crores in India) for amounts, a percent sign for
    /// percentages, up to two decimals for other numbers, the text as it is; a dash when the feed has nothing.
    public func text(_ value: MarketValue?, market: WatchlistMarket) -> String {
        guard let value else { return PriceFormat.missing }
        guard case let .number(number) = value else { return value.text ?? PriceFormat.missing }
        if isAmount { return StockFigures.money(number, market: market) }
        let locale = Locale(identifier: market == .us ? "en_US" : "en_IN")
        let plain = number.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        return isPercent ? number.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "en_US"))) + "%" : plain
    }

    /// Columns no longer offered, and the one that shows their values: the 52-week high and low are drawn as one range bar.
    private static let replaced = ["week52High": WeekRange.columnKey, "week52Low": WeekRange.columnKey]

    /// Saved keys with each replaced column swapped for the one that took over, in the place of the first, each key once.
    public static func current(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        return keys.map { replaced[$0] ?? $0 }.filter { seen.insert($0).inserted }
    }

    /// How many extra values a phone row shows under the price.
    public static let rowExtras = 3

    public static let defaultKeys: [String] = ["symbol", "name", "assetType", "price", "change", "trend"]

    static let amountKeys: Set<String> = ["marketCap", "salesTtm", "netProfitTtm"]
    static let percentKeys: Set<String> = ["dividendYield", "roe", "roce", "roa", "promoterHolding", "revenueGrowth", "earningsGrowth", "salesGrowthQoQ", "salesGrowthYoY", "profitGrowthQoQ", "profitGrowthYoY", "salesCagr3y", "salesCagr5y", "profitCagr3y", "profitCagr5y", "roe3y", "priceCagr1y", "priceCagr3y", "priceCagr5y", "analystBuyPercent"]

    public static let all: [WatchlistColumn] = [
        WatchlistColumn(key: "symbol", label: "Symbol", group: "Overview"),
        WatchlistColumn(key: "name", label: "Asset name", group: "Overview"),
        WatchlistColumn(key: "assetType", label: "Asset type", group: "Overview"),
        WatchlistColumn(key: "priceAsOf", label: "Price last updated", group: "Last updated"),
        WatchlistColumn(key: "fundamentalsAsOf", label: "Last updated", group: "Last updated"),
        WatchlistColumn(key: "price", label: "Price", group: "Market data"),
        WatchlistColumn(key: "change", label: "Change %", group: "Market data"),
        WatchlistColumn(key: "trend", label: "Trend", group: "Technical"),
        WatchlistColumn(key: "sector", label: "Sector / industry", group: "Overview"),
        WatchlistColumn(key: "score", label: "Quality score", group: "Overview"),
        WatchlistColumn(key: "volume", label: "Volume", group: "Market data"),
        WatchlistColumn(key: "open", label: "Open", group: "Market data"),
        WatchlistColumn(key: "previousClose", label: "Previous close", group: "Market data"),
        WatchlistColumn(key: "dayHigh", label: "Day high", group: "Market data"),
        WatchlistColumn(key: "dayLow", label: "Day low", group: "Market data"),
        WatchlistColumn(key: "marketCap", label: "Market Cap", group: "Market data"),
        WatchlistColumn(key: "changeAmount", label: "Price change", group: "Market data"),
        WatchlistColumn(key: "averageVolume", label: "Average volume", group: "Market data"),
        WatchlistColumn(key: "relativeVolume", label: "Relative volume", group: "Market data"),
        WatchlistColumn(key: "peRatio", label: "P/E", group: "Fundamentals"),
        WatchlistColumn(key: "forwardPE", label: "Forward P/E", group: "Fundamentals"),
        WatchlistColumn(key: "eps", label: "EPS (TTM)", group: "Fundamentals"),
        WatchlistColumn(key: "pegRatio", label: "PEG ratio", group: "Fundamentals"),
        WatchlistColumn(key: "priceToBook", label: "Price / book", group: "Fundamentals"),
        WatchlistColumn(key: "priceToSales", label: "Price / sales", group: "Fundamentals"),
        WatchlistColumn(key: "dividendYield", label: "Dividend yield", group: "Fundamentals"),
        WatchlistColumn(key: "roe", label: "Return on equity", group: "Fundamentals"),
        WatchlistColumn(key: "roa", label: "Return on assets", group: "Fundamentals"),
        WatchlistColumn(key: "grossMargin", label: "Gross margin", group: "Fundamentals"),
        WatchlistColumn(key: "operatingMargin", label: "Operating margin", group: "Fundamentals"),
        WatchlistColumn(key: "profitMargin", label: "Profit margin", group: "Fundamentals"),
        WatchlistColumn(key: "debtToEquity", label: "Debt / equity", group: "Fundamentals"),
        WatchlistColumn(key: "revenueGrowth", label: "Revenue growth", group: "Fundamentals"),
        WatchlistColumn(key: "earningsGrowth", label: "Earnings growth", group: "Fundamentals"),
        WatchlistColumn(key: "freeCashFlow", label: "Free cash flow", group: "Fundamentals"),
        WatchlistColumn(key: "analystTarget", label: "Analyst target", group: "Fundamentals"),
        WatchlistColumn(key: "week52Range", label: "52-week range", group: "Technical"),
        WatchlistColumn(key: "movingAverage50", label: "50-day moving average", group: "Technical"),
        WatchlistColumn(key: "movingAverage200", label: "200-day moving average", group: "Technical"),
        WatchlistColumn(key: "rsi14", label: "RSI (14)", group: "Technical"),
        WatchlistColumn(key: "macd", label: "MACD", group: "Technical"),
        WatchlistColumn(key: "macdSignal", label: "MACD signal", group: "Technical"),
        WatchlistColumn(key: "beta", label: "Beta (5Y monthly)", group: "Risk"),
        WatchlistColumn(key: "shortFloat", label: "Short float", group: "Risk"),
        WatchlistColumn(key: "nextEarnings", label: "Next earnings date", group: "Events"),
        WatchlistColumn(key: "currency", label: "Currency", group: "Profile"),
        WatchlistColumn(key: "exchange", label: "Exchange", group: "Profile"),
        WatchlistColumn(key: "exchangeFullName", label: "Exchange full name", group: "Profile"),
        WatchlistColumn(key: "exchangeShortName", label: "Exchange short name", group: "Profile"),
        WatchlistColumn(key: "country", label: "Country", group: "Profile"),
        WatchlistColumn(key: "industry", label: "Industry", group: "Profile"),
        WatchlistColumn(key: "description", label: "Company description", group: "Profile"),
        WatchlistColumn(key: "updatedAt", label: "Profile updated", group: "Profile"),
        WatchlistColumn(key: "profileId", label: "Profile ID", group: "Profile"),
        WatchlistColumn(key: "cik", label: "CIK", group: "Profile"),
        WatchlistColumn(key: "isin", label: "ISIN", group: "Profile"),
        WatchlistColumn(key: "cusip", label: "CUSIP", group: "Profile"),
        WatchlistColumn(key: "website", label: "Website", group: "Profile"),
        WatchlistColumn(key: "lastDividend", label: "Last dividend", group: "Profile"),
        WatchlistColumn(key: "priceRange", label: "Price range", group: "Profile"),
        WatchlistColumn(key: "range", label: "Provider price range", group: "Profile"),
        WatchlistColumn(key: "image", label: "Company image URL", group: "Profile"),
        WatchlistColumn(key: "ceo", label: "CEO", group: "Profile"),
        WatchlistColumn(key: "fullTimeEmployees", label: "Full-time employees", group: "Profile"),
        WatchlistColumn(key: "phone", label: "Phone", group: "Profile"),
        WatchlistColumn(key: "address", label: "Address", group: "Profile"),
        WatchlistColumn(key: "city", label: "City", group: "Profile"),
        WatchlistColumn(key: "state", label: "State", group: "Profile"),
        WatchlistColumn(key: "zip", label: "ZIP / postal code", group: "Profile"),
        WatchlistColumn(key: "ipoDate", label: "IPO date", group: "Profile"),
        WatchlistColumn(key: "activelyTrading", label: "Actively trading", group: "Profile"),
        WatchlistColumn(key: "etf", label: "ETF", group: "Profile"),
        WatchlistColumn(key: "fund", label: "Fund", group: "Profile"),
        WatchlistColumn(key: "adr", label: "ADR", group: "Profile"),
        WatchlistColumn(key: "delisted", label: "Delisted", group: "Profile"),
        WatchlistColumn(key: "nseSymbol", label: "NSE symbol", group: "India market"),
        WatchlistColumn(key: "bseCode", label: "BSE code", group: "India market"),
        WatchlistColumn(key: "marketCapCategory", label: "Cap category", group: "India market"),
        WatchlistColumn(key: "macroSector", label: "Macro sector", group: "India market"),
        WatchlistColumn(key: "basicIndustry", label: "Basic industry", group: "India market"),
        WatchlistColumn(key: "fnoListed", label: "F&O listed", group: "India market"),
        WatchlistColumn(key: "faceValue", label: "Face value", group: "India market"),
        WatchlistColumn(key: "bookValue", label: "Book value / share", group: "India market"),
        WatchlistColumn(key: "sharesOutstanding", label: "Shares outstanding", group: "India market"),
        WatchlistColumn(key: "promoterHolding", label: "Promoter holding", group: "India market"),
        WatchlistColumn(key: "roce", label: "ROCE", group: "India market"),
        WatchlistColumn(key: "salesTtm", label: "Sales (TTM)", group: "India market"),
        WatchlistColumn(key: "netProfitTtm", label: "Net profit (TTM)", group: "India market"),
        WatchlistColumn(key: "peerMedianPE", label: "Peer median P/E", group: "India market"),
        WatchlistColumn(key: "priceSource", label: "Price source", group: "Market data"),
        WatchlistColumn(key: "latestQuarter", label: "Latest quarter", group: "India growth"),
        WatchlistColumn(key: "salesGrowthQoQ", label: "Sales growth QoQ", group: "India growth"),
        WatchlistColumn(key: "salesGrowthYoY", label: "Sales growth YoY", group: "India growth"),
        WatchlistColumn(key: "profitGrowthQoQ", label: "Profit growth QoQ", group: "India growth"),
        WatchlistColumn(key: "profitGrowthYoY", label: "Profit growth YoY", group: "India growth"),
        WatchlistColumn(key: "salesCagr3y", label: "Sales CAGR 3Y", group: "India growth"),
        WatchlistColumn(key: "salesCagr5y", label: "Sales CAGR 5Y", group: "India growth"),
        WatchlistColumn(key: "profitCagr3y", label: "Profit CAGR 3Y", group: "India growth"),
        WatchlistColumn(key: "profitCagr5y", label: "Profit CAGR 5Y", group: "India growth"),
        WatchlistColumn(key: "roe3y", label: "ROE 3Y avg", group: "India growth"),
        WatchlistColumn(key: "priceCagr1y", label: "Stock return 1Y", group: "India growth"),
        WatchlistColumn(key: "priceCagr3y", label: "Stock CAGR 3Y", group: "India growth"),
        WatchlistColumn(key: "priceCagr5y", label: "Stock CAGR 5Y", group: "India growth"),
        WatchlistColumn(key: "analystRatings", label: "Analyst ratings", group: "India analysts"),
        WatchlistColumn(key: "analystBuyPercent", label: "Analyst buy %", group: "India analysts"),
        WatchlistColumn(key: "analystCount", label: "Analyst count", group: "India analysts"),
        WatchlistColumn(key: "pros", label: "Pros", group: "India analysts"),
        WatchlistColumn(key: "cons", label: "Cons", group: "India analysts"),
    ]

    /// The groups in the order the column editor lists them.
    public static var groups: [String] {
        var seen = Set<String>()
        return all.map(\.group).filter { seen.insert($0).inserted }
    }

    public static func label(for key: String) -> String { all.first { $0.key == key }?.label ?? key }
}
