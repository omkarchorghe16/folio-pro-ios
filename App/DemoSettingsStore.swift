import FolioKit

/// Settings for UI tests: demo data on, nothing saved between runs.
struct DemoSettingsStore: SettingsStoring {
    func load() -> EnvironmentSettings? { EnvironmentSettings(useDemoData: true) }
    func save(_ settings: EnvironmentSettings) {}
}
