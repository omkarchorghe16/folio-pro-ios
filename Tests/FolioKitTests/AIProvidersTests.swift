import Foundation
import Testing
@testable import FolioKit

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func client(_ transport: StubTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

private let settingsJSON = #"{"enabled":true,"configured":true,"paid":true,"model":"claude-haiku-5-5","models":[{"id":"claude-sonnet-5-5","label":"Sonnet 5.5","note":"Best quality"},{"id":"claude-haiku-5-5","label":"Haiku 5.5","note":"Cheaper"}]}"#

@MainActor
struct ClaudeSettingsViewModelTests {
    @Test func theAdminLoadsTheSettingsAndSavesTheSwitchAndModel() async throws {
        let transport = StubTransport([reply(settingsJSON), reply(settingsJSON.replacingOccurrences(of: "\"enabled\":true", with: "\"enabled\":false"))])
        let model = ClaudeSettingsViewModel(service: AIProvidersService(client: client(transport)))

        await model.load()
        #expect(model.settings?.model == "claude-haiku-5-5" && model.settings?.models.count == 2)
        await model.save(enabled: false, model: "claude-haiku-5-5")

        #expect(model.message == "Saved." && model.settings?.enabled == false)
        let put = try #require(transport.requests.last)
        #expect(put.httpMethod == "PUT" && put.url?.path == "/api/ai/providers/claude")
        let sent = try #require(JSONSerialization.jsonObject(with: put.httpBody ?? Data()) as? [String: Any])
        #expect(sent["enabled"] as? Bool == false && sent["model"] as? String == "claude-haiku-5-5")
    }

    @Test func aRefusedSaveKeepsTheOldValuesAndSaysWhy() async {
        let transport = StubTransport([reply(settingsJSON), reply(#"{"detail":"Unknown Claude model."}"#, status: 400)])
        let model = ClaudeSettingsViewModel(service: AIProvidersService(client: client(transport)))
        await model.load()

        await model.save(enabled: true, model: "claude-opus-5-5")

        #expect(model.settings?.model == "claude-haiku-5-5" && model.error?.contains("could not be saved") == true && model.message == nil)
    }

    @Test func aFailedLoadSaysSo() async {
        let model = ClaudeSettingsViewModel(service: AIProvidersService(client: client(StubTransport(json: "{}", status: 500))))

        await model.load()

        #expect(model.settings == nil && model.error?.contains("could not be loaded") == true)
    }

    @Test func theDemoServiceKeepsTheChoice() async throws {
        let service = DemoAIProvidersService()
        _ = try await service.updateClaude(enabled: false, model: "claude-haiku-5-5")

        #expect(try await service.claudeSettings().model == "claude-haiku-5-5")
    }
}
