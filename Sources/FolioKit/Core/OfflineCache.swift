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

/// Remembers for a short while that the server did not answer, so that with the Mac off only the first read waits for it
/// and every other screen shows its saved copy at once.
public final class ServerReachability: @unchecked Sendable {
    private let lock = NSLock()
    private var retryAt: Date?
    private let pause: TimeInterval

    public init(pause: TimeInterval = 20) {
        self.pause = pause
    }

    var isResting: Bool { lock.withLock { retryAt.map { $0 > Date() } ?? false } }
    func failed() { lock.withLock { retryAt = Date().addingTimeInterval(pause) } }
    /// The server answered, or the person asked to try again.
    public func reset() { lock.withLock { retryAt = nil } }
}

/// The last good answer of each read, kept on the device until the sign in ends. The folder is Application Support, which iOS
/// does not empty when the phone is short of space (it may empty Caches), and it is left out of backups.
public struct ResponseCache: Sendable {
    /// Counts the clears, so that an answer still on its way for the previous person is not stored after them.
    private final class Clears: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var current: Int { lock.withLock { count } }
        func add() { lock.withLock { count += 1 } }
    }

    public static let folderName = "FolioResponses"
    private let directory: URL
    private let clears = Clears()

    public init(directory: URL = URL.applicationSupportDirectory.appending(path: folderName, directoryHint: .isDirectory)) {
        self.directory = directory
    }

    var folder: URL { directory }

    /// Moves the copies of an older version of the app out of Caches.
    public func adopt(from old: URL = URL.cachesDirectory.appending(path: folderName, directoryHint: .isDirectory)) {
        let files = FileManager.default
        guard files.fileExists(atPath: old.path) else { return }
        if !files.fileExists(atPath: directory.path) {
            try? files.createDirectory(at: directory.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? files.moveItem(at: old, to: directory)
        }
        try? files.removeItem(at: old)
    }

    /// Only reads are kept: every GET, and the POSTs for quotes and saved prices, which only read. A request that must not be
    /// answered from a copy (a health check, a prompt to be edited) sets `reloadIgnoringLocalCacheData`.
    static func key(for request: URLRequest) -> String? {
        guard request.cachePolicy != .reloadIgnoringLocalCacheData, let url = request.url else { return nil }
        let method = request.httpMethod ?? "GET"
        guard method == "GET" || (method == "POST" && (OfflineQuotes.isQuoteRead(url) || url.path.hasSuffix("/saved-prices"))) else { return nil }
        return hash(Data("\(method) \(url.absoluteString)\n".utf8) + (request.httpBody ?? Data()))
    }

    static func hash(_ input: Data) -> String {
        SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined()
    }

    var epoch: Int { clears.current }

    /// Does nothing when the copies were cleared after `epoch`.
    func store(_ data: Data, key: String, epoch: Int? = nil) {
        guard epoch == nil || epoch == clears.current else { return }
        // A failure only means this answer is not available offline.
        if !FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var folder = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
        }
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
        clears.add()
        try? FileManager.default.removeItem(at: directory)
    }

    /// How much room the copies take on the phone.
    public func sizeInBytes() -> Int {
        let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
        return (files ?? []).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}

/// Keeps a copy of every read and answers from it when the server cannot be reached. An error answer from the service is
/// passed on as it is; 502, 503 and 504 mean the service behind the address is off, so they count as unreachable.
public struct CachingTransport: HTTPTransport {
    public enum Mode: Sendable {
        /// Asks the server first and falls back to the copy.
        case fallback
        /// Always asks the server and only keeps the copies: for saving everything for offline use.
        case storeOnly
    }

    private let base: any HTTPTransport
    private let cache: ResponseCache
    private let status: OfflineStatus
    private let reachability: ServerReachability
    private let mode: Mode
    private let waits: (read: TimeInterval, quotes: TimeInterval)
    /// Seconds a read with a saved copy waits for the server before the copy is shown. Prices get longer: the service may ask
    /// its data providers first.
    public static let quickLook: TimeInterval = 5
    public static let quoteLook: TimeInterval = 8

    public init(
        base: any HTTPTransport, cache: ResponseCache, status: OfflineStatus,
        reachability: ServerReachability = ServerReachability(), mode: Mode = .fallback,
        waits: (read: TimeInterval, quotes: TimeInterval) = (quickLook, quoteLook)
    ) {
        self.base = base
        self.cache = cache
        self.status = status
        self.reachability = reachability
        self.mode = mode
        self.waits = waits
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let key = ResponseCache.key(for: request), let url = request.url else {
            let answer = try await base.send(request)
            if !Self.isDown(answer.1) { reachability.reset() }
            return answer
        }
        guard mode == .fallback else { return try await fetch(request, key: key) }
        guard let copy = savedCopy(of: request, key: key) else {
            // Nothing saved: ask, but only briefly when the server was just found to be away.
            guard reachability.isResting else { return try await fetch(request, key: key) }
            return try await Deadline.first(within: waits.read) { try await fetch(request, key: key) }
        }
        if reachability.isResting { return await answer(url, with: copy, key: key) }

        let isQuote = OfflineQuotes.isQuoteRead(url)
        let wait = isQuote ? waits.quotes : waits.read
        do {
            let answer = try await Deadline.first(within: wait) { try await fetch(request, key: key) }
            guard Self.isDown(answer.1) else {
                await status.refreshed(key)
                return answer
            }
        } catch let error as URLError where error.code != .cancelled {
            // A slow price update says nothing about the server; anything else means it is away for now.
            if error.code != .timedOut || !isQuote { reachability.failed() }
        }
        return await self.answer(url, with: copy, key: key)
    }

    private func fetch(_ request: URLRequest, key: String) async throws -> (Data, HTTPURLResponse) {
        let epoch = cache.epoch
        let (data, response) = try await base.send(request)
        if (200..<300).contains(response.statusCode) {
            cache.store(data, key: key, epoch: epoch)
            OfflineQuotes.store(data, for: request, in: cache, epoch: epoch)
        }
        if !Self.isDown(response) { reachability.reset() }
        return (data, response)
    }

    private static func isDown(_ response: HTTPURLResponse) -> Bool { [502, 503, 504].contains(response.statusCode) }

    private func savedCopy(of request: URLRequest, key: String) -> (data: Data, savedAt: Date)? {
        OfflineQuotes.answer(for: request, from: cache) ?? cache.load(key)
    }

    private func answer(_ url: URL, with copy: (data: Data, savedAt: Date), key: String) async -> (Data, HTTPURLResponse) {
        await status.served(key, savedAt: copy.savedAt)
        // Always succeeds: the status and version are fixed.
        return (copy.data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
