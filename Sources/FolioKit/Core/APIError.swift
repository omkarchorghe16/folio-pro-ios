import Foundation

/// A failed call to a backend, with text that can be shown to the user.
public enum APIError: Error, Equatable, Sendable {
    case invalidURL(String)
    /// The device could not reach the server (offline, wrong address, server down).
    case network(String)
    /// The server answered with an error status. `message` is the service's own explanation, if it sent one.
    case server(status: Int, message: String?, requestID: String?)
    /// The answer did not have the expected shape.
    case decoding(path: String)
}

extension APIError: LocalizedError {
    public var errorDescription: String? { userMessage }

    /// A short sentence for the screen. The request id, when known, is appended so the call can be found in the logs.
    public var userMessage: String {
        switch self {
        case .invalidURL:
            return "The backend address is not valid. Check it under More, Environment."
        case let .network(reason):
            var message = "The server could not be reached. Check the Wi-Fi and the backend address under More, Environment."
            if !reason.isEmpty { message += " (\(reason))" }
            if reason.localizedCaseInsensitiveContains("hostname could not be found") {
                message += " A .local name can be blocked: on a phone allow Local Network for Folio Pro in Settings; in the "
                    + "Simulator use localhost:8090."
            }
            return message
        case let .server(status, message, requestID):
            let base = message ?? "The server answered with an error (\(status))."
            return requestID.map { "\(base) Request \($0)." } ?? base
        case .decoding:
            return "The server's answer could not be read."
        }
    }
}
