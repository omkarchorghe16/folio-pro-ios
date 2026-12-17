import Foundation
import Testing
@testable import FolioKit

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func service(_ transport: StubTransport) -> AdminService {
    AdminService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
}

private let detailJSON = #"{"key":"stock-analysis","saved":true,"content":"Old","groqCharacterLimit":5,"placeholders":["{a}"]}"#
private let summary = PromptSummary(key: "stock-analysis", title: "Stock analysis")

struct AdminActionTests {
    @Test func everyJobAsksFirstAndChecksOnlyRead() {
        for action in AdminAction.all {
            #expect(action.isJob ? action.method == "POST" && action.confirm != nil : action.method == "GET")
        }
        #expect(Set(AdminAction.all.map(\.id)).count == AdminAction.all.count)
    }
}

@MainActor
struct AdminViewModelTests {
    @Test func aRunShowsTheAnswerOrTheReason() async throws {
        let transport = StubTransport([reply(#"{"b":1,"a":2}"#), reply(#"{"detail":"Paused until 5"}"#, status: 429)])
        let model = AdminViewModel(service: service(transport))
        let digest = try #require(AdminAction.all.first)
        await model.run(digest)
        #expect(model.results[digest.id]?.succeeded == true && model.results[digest.id]?.text.contains("\"a\" : 2") == true)
        await model.run(digest)
        #expect(model.results[digest.id]?.text == "Paused until 5" && model.running.isEmpty)
        #expect(transport.requests[0].httpMethod == "POST")
        #expect(transport.requests[0].url?.path == "/api/digest/run")
    }

    @Test func promptsAreGroupedAsOnTheWeb() async {
        let transport = StubTransport(json: """
        [{"key":"crypto-analysis","title":"C","saved":false},{"key":"ipo-analysis","title":"I","saved":false},
         {"key":"new-one","title":"N","saved":true,"updatedAt":"2026-12-16T03:30:19Z"}]
        """)
        let model = AdminViewModel(service: service(transport))
        await model.loadPrompts()
        #expect(model.promptGroups.map(\.title) == ["Stocks", "Crypto", "Other"])

        let failing = AdminViewModel(service: service(StubTransport(json: "{}", status: 500)))
        await failing.loadPrompts()
        #expect(failing.promptError != nil)
    }

    @Test func editingSavingAndDeleting() async {
        let transport = StubTransport([reply(detailJSON), reply("{}", status: 500),
                                       reply(#"{"key":"stock-analysis","saved":true,"content":"New text"}"#),
                                       reply(#"{"key":"stock-analysis","saved":false,"content":"File"}"#)])
        let model = PromptEditorViewModel(summary: summary, service: service(transport))
        await model.load()
        #expect(!model.canSave && !model.isTooLongForGroq)
        model.text = "New text"
        #expect(model.canSave && model.isTooLongForGroq)
        await model.save()
        #expect(model.text == "New text" && model.isEdited && model.errorText != nil)
        await model.save()
        #expect(!model.isEdited && model.note == "Saved.")
        await model.deleteSaved()
        #expect(model.text == "File" && model.detail?.saved == false)
        #expect(transport.requests.map { $0.httpMethod } == ["GET", "PUT", "PUT", "DELETE"])
        #expect(transport.requests[3].url?.path == "/api/prompts/stock-analysis")
    }

    @Test func demoDataRunsNothing() async throws {
        let demo = DemoAdminService()
        #expect(try await demo.run(AdminAction.all[0]) == "Demo data: nothing was run.")
        #expect(try await demo.prompts().count == 1)
    }
}
