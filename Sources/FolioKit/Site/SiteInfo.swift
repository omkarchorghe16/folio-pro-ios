import Foundation

/// The static website text of the About, Disclaimer, Privacy and Terms screens. It is the web app's text
/// (folio-pro-ui, `src/app/core/site/site-info.ts`), which the owner reviews: change it there first, then copy it here, so the two
/// never disagree.
public enum SiteInfo {
    public static let productName = "Folio Pro"
    public static let tagline = "AI research for long-term investors in stocks and ETFs, US and India."

    public static let headline = "AI research for long-term investors."
    public static let intro = "Understand a stock, ETF or sector before you buy it. Folio Pro reads the fundamentals, explains them in plain words, and keeps your long-term portfolio beside the research."

    /// A reason to use the product, as on the web's About page.
    public struct Point: Equatable, Sendable, Identifiable {
        public let title: String
        public let text: String
        public var id: String { title }
    }

    public static let points: [Point] = [
        Point(title: "AI analysis in plain words", text: "Gemini, with Groq as a backup, writes an analysis of every stock, ETF, sector, fund and coin. It is saved, so you read it once and come back to it."),
        Point(title: "Fundamentals first", text: "Screen by P/E, ROE, debt, dividend yield, growth and margins, then read what the numbers mean for that business."),
        Point(title: "Built for the long term", text: "Monthly portfolio value, sector allocation and watchlists for the US and India. No day-trading ticker, no noise."),
        Point(title: "A research aid, not advice", text: "Folio Pro explains and you decide. Analyses are written by AI and can be wrong, so check them against the source."),
    ]

    public static let about: [String] = [
            "Folio Pro is a research workspace for people who invest for years, not days.",
            "Beside the research there is a portfolio dashboard, watchlists, sector research, ETFs, crypto and mutual funds, so what you learn and what you own stay in one place.",
            "Market data comes from third-party providers; AI-written analysis is a research aid, not a recommendation.",
        ]

    public static let disclaimer: [String] = [
            "Folio Pro is for information and research only. It is not investment, tax or legal advice, and it does not recommend buying or selling any security, fund or crypto asset.",
            "Prices and company data come from third-party providers and may be delayed, incomplete or wrong. AI analyses are estimates written by a model and can contain mistakes; check them against the source before acting.",
            "Investments, and crypto assets in particular, can lose value. Past performance does not predict future results. Talk to a licensed adviser before you invest.",
            "Folio Pro is not a SEBI-registered research analyst or investment adviser, and not a broker.",
        ]

    public static let privacy: [String] = [
            "We keep the details you give when you register (name, email, country and the profile choices you make), the portfolio entries, holdings, watchlists and favorites you enter, and a record of your sign-ins (time, device and place) so you can see and end them on the Profile page.",
            "We use this only to run Folio Pro for you. We do not sell it. AI analyses are shared across users, so the text you send to a model (a ticker, sector or coin name) never includes your personal or portfolio details.",
            "Passwords are stored only as a one-way hash. You can change your password and end other sign-ins on the Profile page.",
            "To ask for a copy or the deletion of your data, use the contact details on the About page.",
        ]

    public static let terms: [String] = [
            "By creating an account you agree to use Folio Pro lawfully, to keep your password private and to give correct details.",
            "You are responsible for what you do with the information shown. Read the disclaimer: nothing here is advice, and data can be delayed or wrong.",
            "We may change, pause or remove a page or feature, and may end an account that is misused. We provide the service as is, without a promise that it is always available or error free.",
            "These terms may change; using Folio Pro after a change means you accept it.",
        ]
}
