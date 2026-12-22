import Foundation
import Testing
@testable import FolioKit

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func client(_ transport: StubTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

private let settingsJSON = #"{"enabled":true,"configured":true,"paid":true,"model":"claude-haiku-5-5","models":[{"id":"claude-sonnet-5-5","label":"Sonnet 5.5","note":"Best quality"},{"id":"claude-haiku-5-5","label":"Haiku 5.5","note":"Cheaper"}]}"#

struct AIProviderChoiceTests {
    @Test func claudeIsOfferedLastAndOnlyWhenAvailable() {
        #expect(AIProviderChoice.offered(claude: false) == [.auto, .gemini, .groq])
        #expect(AIProviderChoice.offered(claude: true) == [.auto, .gemini, .groq, .claude])
    }

    @Test func claudeIsMarkedPaidAndAutoAsksItFirstForAnAdmin() {
        #expect(AIProviderChoice.claude.isPaid && !AIProviderChoice.groq.isPaid)
        #expect(AIProviderChoice.claude.title == "Claude (paid)" && AIProviderChoice.claude.name == "Claude")
        #expect(AIProviderChoice.auto.title == "Gemini, then Groq")
        #expect(AIProviderChoice.auto.title(claudeFirst: true) == "Claude, then Gemini, then Groq")
    }

    @Test func aSavedClaudeAnalysisIsNamedClaude() throws {
        let saved = try JSONDecoder().decode(SavedAnalysis.self, from: Data(#"{"provider":"CLAUDE","model":"m","generatedAt":null,"content":{}}"#.utf8))
        #expect(saved.providerName == "Claude")
    }
}

@MainActor
struct ClaudeAccessTests {
    @Test func anAdminSeesClaudeWhenTheBackendSaysItIsAvailable() async {
        let transport = StubTransport(json: #"{"claude":{"available":true,"paid":true,"model":"claude-sonnet-5-5"}}"#)
        let access = ClaudeAccess()

        await access.refresh(using: AIProvidersService(client: client(transport)), isAdmin: true)

        #expect(access.isAvailable)
        #expect(transport.requests.first?.url?.path == "/api/ai/providers" && transport.requests.first?.httpMethod == "GET")
    }

    @Test func nobodyElseIsEvenAsked() async {
        let transport = StubTransport(json: #"{"claude":{"available":true}}"#)
        let access = ClaudeAccess()

        await access.refresh(using: AIProvidersService(client: client(transport)), isAdmin: false)

        #expect(!access.isAvailable && transport.requests.isEmpty)
    }

    @Test func aFailedAnswerOrASwitchedOffClaudeStaysHidden() async {
        let access = ClaudeAccess()
        await access.refresh(using: AIProvidersService(client: client(StubTransport(json: "{}", status: 500))), isAdmin: true)
        #expect(!access.isAvailable)

        await access.refresh(using: AIProvidersService(client: client(StubTransport(json: #"{"claude":{"available":false,"paid":true}}"#))), isAdmin: true)
        #expect(!access.isAvailable)
    }

    @Test func signingOutHidesItAgain() async {
        let access = ClaudeAccess()
        await access.refresh(using: AIProvidersService(client: client(StubTransport(json: #"{"claude":{"available":true}}"#))), isAdmin: true)
        #expect(access.isAvailable)

        access.reset()

        #expect(!access.isAvailable)
    }
}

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

        #expect(try await service.availability().claude.available == false)
        #expect(try await service.claudeSettings().model == "claude-haiku-5-5")
    }
}
