import CryptoKit
import Foundation
import Observation

/// What is being shown from the on-device copy because the server could not be reached.
@MainActor @Observable
public final class OfflineStatus {
    private var stale: [String: Date] = [:]

    public init() {}

    /// When the oldest saved answer now in use was stored; nil when everything came from the server.
    public var savedAt: Date? { stale.values.min() }

    func served(_ key: String, savedAt: Date) { stale[key] = savedAt }
    func refreshed(_ key: String) { stale[key] = nil }
    public func reset() { stale = [:] }
}

/// The last good answer of each read, kept on the device in the Caches folder (iOS may empty it).
public struct ResponseCache: Sendable {
    private let directory: URL

    public init(directory: URL = URL.cachesDirectory.appending(path: "FolioResponses", directoryHint: .isDirectory)) {
        self.directory = directory
    }

    /// Only reads are kept: every GET, and the quote POSTs, which only read prices. A request that must not be
    /// answered from a copy (a health check, a prompt to be edited) sets `reloadIgnoringLocalCacheData`.
    static func key(for request: URLRequest) -> String? {
        guard request.cachePolicy != .reloadIgnoringLocalCacheData, let url = request.url else { return nil }
        let method = request.httpMethod ?? "GET"
        guard method == "GET" || (method == "POST" && ["/api/market/us", "/api/market/india"].contains(url.path)) else {
            return nil
        }
        var input = Data("\(method) \(url.absoluteString)\n".utf8)
        input.append(request.httpBody ?? Data())
        return SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined()
    }

    func store(_ data: Data, key: String) {
        // A failure only means this answer is not available offline.
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: directory.appending(path: key),
                        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load(_ key: String) -> (data: Data, savedAt: Date)? {
        let file = directory.appending(path: key)
        guard let data = try? Data(contentsOf: file),
              let saved = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        else { return nil }
        return (data, saved)
    }

    public func clear() {
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Answers a read from the saved copy when the server cannot be reached. An error answer from the server is passed
/// on as it is.
public struct CachingTransport: HTTPTransport {
    private let base: any HTTPTransport
    private let cache: ResponseCache
    private let status: OfflineStatus
    /// Seconds a read with a saved copy waits for the server before the copy is shown.
    static let quickLook: TimeInterval = 8

    public init(base: any HTTPTransport, cache: ResponseCache, status: OfflineStatus) {
        self.base = base
        self.cache = cache
        self.status = status
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let key = ResponseCache.key(for: request)
        var request = request
        // With a saved copy at hand, an unreachable server is given a few seconds, not 30, before the copy is shown.
        if let key, cache.load(key) != nil { request.timeoutInterval = min(request.timeoutInterval, Self.quickLook) }
        do {
            let (data, response) = try await base.send(request)
            if let key, (200..<300).contains(response.statusCode) {
                cache.store(data, key: key)
                await status.refreshed(key)
            }
            return (data, response)
        } catch let error as URLError where error.code != .cancelled {
            guard let key, let url = request.url, let saved = cache.load(key),
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            else { throw error }
            await status.served(key, savedAt: saved.savedAt)
            return (saved.data, response)
        }
    }
}
