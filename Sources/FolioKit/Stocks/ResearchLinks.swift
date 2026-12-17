import Foundation

public struct ResearchLink: Equatable, Identifiable, Sendable {
    public let name: String
    public let url: URL
    public var id: String { name }
}

/// The external research sites of the web app's stock page (`research-links.ts`); change a site in both places.
public enum ResearchLinks {
    private static let googleExchanges = [
        "NASDAQ": "NASDAQ", "NYSE": "NYSE", "NYSE Arca": "NYSEARCA", "NYSE American": "NYSEAMERICAN", "Cboe BZX": "BATS",
    ]

    public static func links(market: WatchlistMarket, symbol: String, name: String, exchange: String?) -> [ResearchLink] {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.!~*'()")
        func encoded(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        let ticker = encoded(symbol)
        let words = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let named = words.isEmpty || words.uppercased() == symbol ? "" : "+" + encoded(words)
        let images = ("Google image search", "https://www.google.com/search?q=\(ticker)\(named)+business+products+services+images+photos")
        let sites: [(String, String)] = market == .india
            ? [("TradingView", "https://in.tradingview.com/symbols/NSE-\(ticker)/"),
               ("Screener", "https://www.screener.in/company/\(ticker)/consolidated/"),
               ("Finology", "https://ticker.finology.in/company/\(ticker)"), images]
            : [("Yahoo Finance", "https://finance.yahoo.com/quote/\(ticker)/"),
               ("TradingView", "https://www.tradingview.com/symbols/\(ticker)/"),
               ("Finviz", "https://finviz.com/stock?t=\(ticker)&p=d"),
               ("Google Finance", "https://www.google.com/finance/beta/quote/\(ticker):\(googleExchanges[exchange ?? ""] ?? "NASDAQ")"),
               images]
        return sites.compactMap { name, address in URL(string: address).map { ResearchLink(name: name, url: $0) } }
    }
}
