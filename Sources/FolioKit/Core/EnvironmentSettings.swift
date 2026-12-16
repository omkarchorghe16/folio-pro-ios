import Foundation

/// Which backend the app talks to. Dev is the Mac's backends on the local network; Production is a hosted https
/// address that does not exist yet, so it stays empty and unusable until one is set.
public enum FolioEnvironment: String, CaseIterable, Codable, Sendable, Identifiable {
    case dev
    case production

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dev: "Dev"
        case .production: "Production"
        }
    }
}

public struct EnvironmentSettings: Equatable, Codable, Sendable {
    public var selected: FolioEnvironment
    /// `host:port` or a full `http://host:port` address of the one port that serves both backends (the UI's nginx).
    public var devHost: String
    /// A full `https://` address; empty until production exists.
    public var productionAddress: String
    /// Show built-in sample data instead of calling a backend (previews, demos, UI tests).
    public var useDemoData: Bool

    public init(
        selected: FolioEnvironment = .dev, devHost: String = "localhost:8090",
        productionAddress: String = "", useDemoData: Bool = false
    ) {
        self.selected = selected
        self.devHost = devHost
        self.productionAddress = productionAddress
        self.useDemoData = useDemoData
    }

    /// The base URL of the selected environment, or nil when it is empty or not allowed.
    public var baseURL: URL? {
        switch selected {
        case .dev: Self.normalize(devHost, defaultScheme: "http", requireHTTPS: false)
        case .production: Self.normalize(productionAddress, defaultScheme: "https", requireHTTPS: true)
        }
    }

    /// Accepts `host`, `host:port` or a full address; returns nil for an empty, invalid or (when `requireHTTPS`)
    /// non-https address. A trailing slash is dropped.
    public static func normalize(_ text: String, defaultScheme: String, requireHTTPS: Bool) -> URL? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if !value.contains("://") {
            value = "\(defaultScheme)://\(value)"
        }
        while value.hasSuffix("/") { value.removeLast() }
        guard let components = URLComponents(string: value), let scheme = components.scheme?.lowercased(),
              let host = components.host, !host.isEmpty, scheme == "http" || scheme == "https" else { return nil }
        if requireHTTPS && scheme != "https" { return nil }
        return components.url
    }
}

/// Keeps the settings between launches.
public protocol SettingsStoring: Sendable {
    func load() -> EnvironmentSettings?
    func save(_ settings: EnvironmentSettings)
}

public struct UserDefaultsSettingsStore: SettingsStoring {
    private let key = "folio.environment.settings"
    private nonisolated(unsafe) let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> EnvironmentSettings? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(EnvironmentSettings.self, from: data)
    }

    public func save(_ settings: EnvironmentSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
