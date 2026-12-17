import Foundation

/// A backend call the Admin screen can trigger; the list mirrors the web app's `admin-actions.ts`. Change both.
public struct AdminAction: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let method: String
    public let path: String
    public let query: [String: String]
    public let schedule: String?
    /// What the user confirms before a call with side effects is sent. Every POST has one: a tap is easy on a phone.
    public let confirm: String?

    public var isJob: Bool { method != "GET" }

    public static let all: [AdminAction] = [
        job("daily-digest", "Daily news digest", "/api/digest/run",
            "Builds the daily stock news digest and sends it out, the same as the scheduled run.",
            "Weekdays 09:00 America/Chicago", "Run the daily digest now? It sends the digest the same way the scheduled job does."),
        job("nse-symbol-sync", "NSE symbol list sync", "/api/india/nse/sync",
            "Downloads NSE's equity and ETF lists used by the India search. If it fails, the previous lists are kept.",
            "Sundays 06:00 Asia/Kolkata", "Download the NSE symbol lists now?"),
        job("nasdaq-symbol-sync", "US symbol list sync", "/api/us/nasdaq/sync",
            "Downloads Nasdaq Trader's US stock and ETF lists used by the US search. If it fails, the previous lists are kept.",
            "Daily 06:00 America/New_York", "Download the US symbol lists now?"),
        job("mutual-fund-sync", "Mutual fund sync (Groww)", "/api/mutual-funds/sync",
            "Copies every mutual fund from Groww in the background (about an hour). A Groww 429 stops and pauses it.",
            "List daily 06:30, details Sundays 02:00 Asia/Kolkata",
            "Start a mutual fund sync from Groww now? It calls Groww about once a second for up to an hour."),
        check("mutual-fund-sync-status", "Mutual fund sync status", "/api/mutual-funds/sync",
              "Whether a sync is running or paused, and how the latest run went."),
        check("news-scheduler-health", "News scheduler health check", "/api/digest/health",
              "Checks that the market feed service is up and reachable."),
        check("watchlist-service-check", "Watchlist service check", "/api/v1/watchlists",
              "Lists the India watchlists to confirm the portfolio service and its database answer.", ["market": "India"]),
    ]

    private static func job(_ id: String, _ name: String, _ path: String, _ detail: String, _ schedule: String,
                            _ confirm: String) -> AdminAction {
        AdminAction(id: id, name: name, detail: detail, method: "POST", path: path, query: [:], schedule: schedule, confirm: confirm)
    }

    private static func check(_ id: String, _ name: String, _ path: String, _ detail: String,
                              _ query: [String: String] = [:]) -> AdminAction {
        AdminAction(id: id, name: name, detail: detail, method: "GET", path: path, query: query, schedule: nil, confirm: nil)
    }
}

public struct AdminResult: Equatable, Sendable {
    public let succeeded: Bool
    public let text: String
    public let finished: Date
}
