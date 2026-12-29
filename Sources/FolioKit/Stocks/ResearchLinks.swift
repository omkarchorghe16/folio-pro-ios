import Foundation

public struct ResearchLink: Equatable, Identifiable, Sendable {
    public let name: String
    public let url: URL
    /// The name of the site's own icon in the app's asset catalog; nil for a link without one.
    public let icon: String?
    public var id: String { name }

    init(name: String, url: URL, icon: String? = nil) {
        self.name = name
        self.url = url
        self.icon = icon
    }
}

/// The external research sites of the web app's stock page (`research-links.ts`); change a site in both places.
public enum ResearchLinks {
    private static let googleExchanges = [
        "NASDAQ": "NASDAQ", "NYSE": "NYSE", "NYSE Arca": "NYSEARCA", "NYSE American": "NYSEAMERICAN", "Cboe BZX": "BATS",
    ]

    /// India ETFs get ETF Screen in place of Finology, which covers companies only, and Zerodha's ETF page.
    public static func links(market: WatchlistMarket, symbol: String, name: String, exchange: String?, isEtf: Bool = false) -> [ResearchLink] {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.!~*'()")
        func encoded(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        let ticker = encoded(symbol)
        let words = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let named = words.isEmpty || words.uppercased() == symbol ? "" : "+" + encoded(words)
        func site(_ name: String, _ icon: String, _ address: String) -> ResearchLink? {
            URL(string: address).map { ResearchLink(name: name, url: $0, icon: "site-\(icon)") }
        }
        let images = site("Google image search", "google",
                          "https://www.google.com/search?q=\(ticker)\(named)+business+products+services+images+photos")
        if market == .us {
            let google = "\(ticker):\(googleExchanges[exchange ?? ""] ?? "NASDAQ")"
            return [site("Yahoo Finance", "yahoo-finance", "https://finance.yahoo.com/quote/\(ticker)/"),
                    site("TradingView", "tradingview", "https://www.tradingview.com/symbols/\(ticker)/"),
                    site("Finviz", "finviz", "https://finviz.com/stock?t=\(ticker)&p=d"),
                    site("Google Finance", "google-finance", "https://www.google.com/finance/beta/quote/\(google)"),
                    images].compactMap { $0 }
        }
        let own = isEtf
            ? [site("ETF Screen", "etf-screen", "https://etfscreen.in/etf/\(ticker)"),
               site("Zerodha", "zerodha", "https://zerodha.com/markets/etf/NSE/\(ticker)")]
            : [site("Finology", "finology", "https://ticker.finology.in/company/\(ticker)")]
        return ([site("TradingView", "tradingview", "https://in.tradingview.com/symbols/NSE-\(ticker)/"),
                 site("Screener", "screener", "https://www.screener.in/company/\(ticker)/consolidated/")] + own + [images]).compactMap { $0 }
    }
}
