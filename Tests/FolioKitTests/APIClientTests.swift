import Foundation
import Testing
@testable import FolioKit

struct APIClientTests {
    private let base = URL(string: "http://mac.local:8090/")!

    @Test func buildsTheURLWithSortedQueryAndNoDoubleSlash() async throws {
        let transport = StubTransport(json: "[]")
        let client = APIClient(baseURL: base, transport: transport)
        _ = try await client.get([ResearchSector].self, path: "/api/research/sectors", query: ["market": "US", "a": "b c"])

        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "http://mac.local:8090/api/research/sectors?a=b%20c&market=US")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func putSendsAJSONBody() async throws {
        let transport = StubTransport(json: "", status: 204)
        let client = APIClient(baseURL: base, transport: transport)
        try await client.put(path: "/x", body: ["isFavorite": true])

        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "PUT")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(String(decoding: request.httpBody ?? Data(), as: UTF8.self) == #"{"isFavorite":true}"#)
    }

    @Test func aServerErrorCarriesTheServicesExplanationAndRequestID() async throws {
        let transport = StubTransport(
            json: #"{"title":"Bad Request","detail":"market must be US or INDIA"}"#, status: 400,
            headers: ["X-Request-ID": "abc123"])
        let client = APIClient(baseURL: base, transport: transport)

        let error = await #expect(throws: APIError.self) { try await client.get([ResearchSector].self, path: "/x") }
        #expect(error == .server(status: 400, message: "market must be US or INDIA", requestID: "abc123"))
        #expect(error?.userMessage == "market must be US or INDIA Request abc123.")
    }

    @Test func aServerErrorWithoutABodyStillGetsAMessage() async {
        let client = APIClient(baseURL: base, transport: StubTransport(json: "<html>", status: 502))
        let error = await #expect(throws: APIError.self) { try await client.get([ResearchSector].self, path: "/x") }
        #expect(error?.userMessage == "The server answered with an error (502).")
    }

    @Test func aNetworkFailureIsReportedAsNetwork() async {
        let transport = StubTransport([.init(error: URLError(.cannotConnectToHost))])
        let client = APIClient(baseURL: base, transport: transport)
        let error = await #expect(throws: APIError.self) { try await client.get([ResearchSector].self, path: "/x") }
        guard case .network = error else { Issue.record("expected a network error, got \(String(describing: error))"); return }
    }

    @Test func aCancelledRequestIsCancellationNotAnError() async {
        let transport = StubTransport([.init(error: URLError(.cancelled))])
        let client = APIClient(baseURL: base, transport: transport)
        await #expect(throws: CancellationError.self) { try await client.get([ResearchSector].self, path: "/x") }
    }

    @Test func anAnswerOfTheWrongShapeIsADecodingError() async {
        let client = APIClient(baseURL: base, transport: StubTransport(json: #"{"not":"a list"}"#))
        let error = await #expect(throws: APIError.self) { try await client.get([ResearchSector].self, path: "/api/x") }
        #expect(error == .decoding(path: "/api/x"))
    }

    @Test func getTextReturnsThePlainAnswer() async throws {
        let client = APIClient(baseURL: base, transport: StubTransport(json: "ok\n"))
        #expect(try await client.getText(path: "/healthz") == "ok")
    }

    @Test func aBlockedHostnameSaysHowToFixIt() {
        let message = APIError.network("A server with the specified hostname could not be found.").userMessage
        #expect(message.hasPrefix("The server could not be reached."))
        #expect(message.contains("allow Local Network") && message.contains("localhost:8090"))
        #expect(!APIError.network("offline").userMessage.contains("Local Network"))
    }
}
