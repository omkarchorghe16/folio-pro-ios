import Foundation
import Testing
@testable import FolioKit

@MainActor
struct AdminOperationsTests {
    private func model(_ transport: StubTransport) -> AdminOperationsViewModel {
        AdminOperationsViewModel(service: AdminOperationsService(
            client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)))
    }

    @Test func alertsAreReadAndMarkedAsSeen() async {
        let transport = StubTransport(byPath: [
            "/api/v1/admin/alerts": .init(body: Data("""
            {"checkedAt":"2026-12-26T10:00:00Z","available":true,"unread":1,"lastBackup":{"finishedAt":"2026-12-26T02:00:00Z","sizeBytes":1000},
             "alerts":[{"kind":"DOWN","severity":"critical","subject":"x","title":"A service is down","advice":"Start it.",
                        "startedAt":"2026-12-26T09:00:00Z","endedAt":null,"unread":true}]}
            """.utf8)),
            "/api/v1/admin/alerts/seen": .init(status: 204),
        ])
        let model = model(transport)
        await model.loadAlerts()
        #expect(model.alerts?.alerts.first?.isCritical == true && model.alerts?.lastBackup?.sizeBytes == 1000 && model.error == nil)
        await model.markAlertsSeen()
        #expect(transport.requests.map { $0.httpMethod } == ["GET", "POST", "GET"])
    }

    @Test func aJobSwitchIsSavedAndARefusalKeepsTheOldState() async throws {
        let off = #"[{"job":"SYNC","title":"Sync","schedule":"Daily","description":"d","enabled":false,"lastRunAt":null,"lastRunOk":null}]"#
        let transport = StubTransport([.init(body: Data(off.utf8)), .init(body: Data(off.replacingOccurrences(of: "false", with: "true").utf8)),
                                       .init(status: 403)])
        let model = model(transport)
        await model.loadJobs()
        await model.setJob(try #require(model.jobs?.first), enabled: true)
        #expect(model.jobs?.first?.enabled == true && transport.requests[1].url?.path == "/api/jobs/SYNC")
        #expect(String(decoding: transport.requests[1].httpBody ?? Data(), as: UTF8.self) == #"{"enabled":true}"#)
        await model.setJob(try #require(model.jobs?.first), enabled: false)
        #expect(model.jobs?.first?.enabled == true && model.error?.contains("Sync was not changed") == true)
    }

    @Test func providersShowTheirSwitchAndWhatIsLeftOfTheDay() async throws {
        let transport = StubTransport(byPath: [
            "/api/ai/providers/switches": .init(body: Data(#"[{"provider":"GROQ","name":"Groq","paid":false,"enabled":true,"configured":true}]"#.utf8)),
            "/api/ai/providers/usage": .init(body: Data("""
            {"dayStartedAt":"2026-12-26T08:00:00Z","resetsAt":"2026-12-27T08:00:00Z","providers":[{"provider":"GROQ","appRequests":3,"appLimit":200,
             "models":[{"model":"m","requests":12,"refused":1,"dailyLimit":1000,"remaining":988},{"model":"n","requests":0,"refused":0}]}]}
            """.utf8)),
            "/api/ai/providers/switches/GROQ": .init(),
        ])
        let model = model(transport)
        await model.loadProviders()
        #expect(model.usage?.providers[0].models.map(\.summary) == ["12 today, 988 of 1,000 left, 1 refused", "0 today"])
        await model.setProvider(try #require(model.providers?.first), enabled: false)
        #expect(transport.requests.contains { $0.httpMethod == "PUT" && $0.url?.path == "/api/ai/providers/switches/GROQ" } && model.error == nil)
    }

    @Test func demoDataAnswersEverything() async throws {
        let model = AdminOperationsViewModel(service: DemoAdminOperationsService())
        await model.loadAlerts()
        await model.markAlertsSeen()
        #expect(model.alerts?.unread == 0)
        await model.loadJobs()
        await model.setJob(try #require(model.jobs?.first), enabled: true)
        #expect(model.jobs?.first?.enabled == true)
        await model.loadProviders()
        await model.setProvider(try #require(model.providers?.first), enabled: false)
        #expect(model.providers?.first?.enabled == false && model.usage?.providers.count == 1)
    }
}
