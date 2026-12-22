import Foundation

/// Typed calls to one backend address (the Dev or Production base URL). Services build paths and decode answers;
/// nothing else in the app builds a URL or a `URLRequest`.
public struct APIClient: Sendable {
    public let baseURL: URL
    private let transport: any HTTPTransport
    private let timeout: TimeInterval

    public init(baseURL: URL, transport: any HTTPTransport = URLSessionTransport(), timeout: TimeInterval = 30) {
        self.baseURL = baseURL
        self.transport = transport
        self.timeout = timeout
    }

    public func get<Answer: Decodable & Sendable>(
        _ type: Answer.Type, path: String, query: [String: String] = [:]
    ) async throws -> Answer {
        let data = try await perform(method: "GET", path: path, query: query, body: nil as EmptyBody?)
        return try decode(type, from: data, path: path)
    }

    public func put<Body: Encodable & Sendable>(path: String, query: [String: String] = [:], body: Body) async throws {
        _ = try await perform(method: "PUT", path: path, query: query, body: body)
    }

    public func put<Body: Encodable & Sendable, Answer: Decodable & Sendable>(
        _ type: Answer.Type, path: String, body: Body
    ) async throws -> Answer {
        let data = try await perform(method: "PUT", path: path, query: [:], body: body)
        return try decode(type, from: data, path: path)
    }

    public func post<Body: Encodable & Sendable>(path: String, query: [String: String] = [:], body: Body) async throws {
        _ = try await perform(method: "POST", path: path, query: query, body: body)
    }

    public func delete(path: String, query: [String: String] = [:]) async throws {
        _ = try await perform(method: "DELETE", path: path, query: query, body: nil as EmptyBody?)
    }

    public func patch<Body: Encodable & Sendable>(path: String, query: [String: String] = [:], body: Body) async throws {
        _ = try await perform(method: "PATCH", path: path, query: query, body: body)
    }

    public func getData(path: String, query: [String: String] = [:]) async throws -> Data {
        try await perform(method: "GET", path: path, query: query, body: nil as EmptyBody?)
    }

    /// `timeout` replaces the client's for one slow call, such as an AI screen that is written while the request waits.
    public func post<Body: Encodable & Sendable, Answer: Decodable & Sendable>(
        _ type: Answer.Type, path: String, query: [String: String], body: Body, timeout: TimeInterval? = nil
    ) async throws -> Answer {
        let data = try await perform(method: "POST", path: path, query: query, body: body, timeout: timeout)
        return try decode(type, from: data, path: path)
    }

    /// A POST that reads data (such as market quotes) and decodes the answer.
    public func post<Body: Encodable & Sendable, Answer: Decodable & Sendable>(
        _ type: Answer.Type, path: String, body: Body
    ) async throws -> Answer {
        let data = try await perform(method: "POST", path: path, query: [:], body: body)
        return try decode(type, from: data, path: path)
    }

    public func delete<Answer: Decodable & Sendable>(_ type: Answer.Type, path: String) async throws -> Answer {
        let data = try await perform(method: "DELETE", path: path, query: [:], body: nil as EmptyBody?)
        return try decode(type, from: data, path: path)
    }

    /// Sends a file as `multipart/form-data` (the field is named `file`), such as a CSV import, and decodes the answer.
    public func upload<Answer: Decodable & Sendable>(
        _ type: Answer.Type, path: String, query: [String: String] = [:], fileName: String, contents: Data,
        mimeType: String = "text/csv"
    ) async throws -> Answer {
        var request = try makeRequest(method: "POST", path: path, query: query, body: nil as EmptyBody?)
        let boundary = "folio-" + UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let safeName = fileName.replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(contents)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body
        request.timeoutInterval = 120
        let data = try await send(request)
        return try decode(type, from: data, path: path)
    }

    /// A call without a body whose answer is shown as it is, such as an Admin job; waits longer than a read.
    public func run(method: String, path: String, query: [String: String]) async throws -> Data {
        var request = try makeRequest(method: method, path: path, query: query, body: nil as EmptyBody?)
        request.timeoutInterval = 120
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try await send(request)
    }

    /// Plain text answer, such as the health check.
    public func getText(path: String) async throws -> String {
        let data = try await fresh(path: path)
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A read that must come from the server, never from the offline copy.
    public func getFresh<Answer: Decodable & Sendable>(_ type: Answer.Type, path: String) async throws -> Answer {
        try decode(type, from: try await fresh(path: path), path: path)
    }

    // MARK: Internals

    private func fresh(path: String) async throws -> Data {
        var request = try makeRequest(method: "GET", path: path, query: [:], body: nil as EmptyBody?)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try await send(request)
    }

    private struct EmptyBody: Encodable, Sendable {}

    private func perform<Body: Encodable & Sendable>(
        method: String, path: String, query: [String: String], body: Body?, timeout: TimeInterval? = nil
    ) async throws -> Data {
        var request = try makeRequest(method: method, path: path, query: query, body: body)
        if let timeout { request.timeoutInterval = timeout }
        return try await send(request)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw APIError.network(error.localizedDescription)
        }
        guard (200..<300).contains(response.statusCode) else {
            let requestID = response.value(forHTTPHeaderField: "X-Request-ID")
            if [400, 409].contains(response.statusCode), let fields = Self.fieldProblems(in: data), !fields.isEmpty {
                throw APIError.fieldProblems(
                    status: response.statusCode, message: Self.problemMessage(in: data), fields: fields, requestID: requestID)
            }
            throw APIError.server(status: response.statusCode, message: Self.problemMessage(in: data), requestID: requestID)
        }
        return data
    }

    func makeRequest<Body: Encodable & Sendable>(
        method: String, path: String, query: [String: String], body: Body?
    ) throws -> URLRequest {
        let base = baseURL.absoluteString.hasSuffix("/") ? String(baseURL.absoluteString.dropLast()) : baseURL.absoluteString
        guard var components = URLComponents(string: base + path) else { throw APIError.invalidURL(base + path) }
        if !query.isEmpty {
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { throw APIError.invalidURL(base + path) }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            request.httpBody = try encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func decode<Answer: Decodable>(_ type: Answer.Type, from data: Data, path: String) throws -> Answer {
        do {
            return try Self.decoder.decode(type, from: data)
        } catch {
            throw APIError.decoding(path: path)
        }
    }

    /// The decoder is built per call: `JSONDecoder` is not `Sendable`.
    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = FolioDate.parse(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(text)"))
            }
            return date
        }
        return decoder
    }

    /// The `details` of a ProblemDetail: field name to message.
    static func fieldProblems(in data: Data) -> [String: String]? {
        struct Problem: Decodable { let details: [String: String]? }
        return (try? JSONDecoder().decode(Problem.self, from: data))?.details
    }

    /// The service's ProblemDetail explanation (`detail`, then `title`).
    static func problemMessage(in data: Data) -> String? {
        struct Problem: Decodable { let detail: String?; let title: String? }
        guard let problem = try? JSONDecoder().decode(Problem.self, from: data) else { return nil }
        let text = problem.detail ?? problem.title
        return text?.isEmpty == false ? text : nil
    }
}
