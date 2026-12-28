import Foundation
import Observation

public protocol OfflineDownloadStoring: Sendable {
    /// When everything was last saved for offline use; nil when it never was, or the copies were removed.
    func savedAt() -> Date?
    func save(_ date: Date?)
    func isAutomatic() -> Bool
    func setAutomatic(_ isOn: Bool)
}

public struct UserDefaultsOfflineDownloadStore: OfflineDownloadStoring {
    private let dateKey = "folio.offline.savedAt"
    private let offKey = "folio.offline.automaticOff"

    public init() {}

    public func savedAt() -> Date? { UserDefaults.standard.object(forKey: dateKey) as? Date }
    public func save(_ date: Date?) { UserDefaults.standard.set(date, forKey: dateKey) }
    public func isAutomatic() -> Bool { !UserDefaults.standard.bool(forKey: offKey) }
    public func setAutomatic(_ isOn: Bool) { UserDefaults.standard.set(!isOn, forKey: offKey) }
}

public final class InMemoryOfflineDownloadStore: OfflineDownloadStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date?
    private var automatic: Bool

    public init(savedAt: Date? = nil, automatic: Bool = true) {
        date = savedAt
        self.automatic = automatic
    }

    public func savedAt() -> Date? { lock.withLock { date } }
    public func save(_ date: Date?) { lock.withLock { self.date = date } }
    public func isAutomatic() -> Bool { lock.withLock { automatic } }
    public func setAutomatic(_ isOn: Bool) { lock.withLock { automatic = isOn } }
}

/// "Save for offline": reads everything once and says how far it is. Once a day it does so by itself while the server answers.
@MainActor @Observable
public final class OfflineDownloadModel {
    public private(set) var savedAt: Date?
    public private(set) var isRunning = false
    /// The part being saved, such as "Portfolio".
    public private(set) var part: String?
    public private(set) var doneParts = 0
    public private(set) var allParts = 0
    /// Why the last run was not complete; nil when it was.
    public private(set) var message: String?
    public var isAutomatic: Bool { didSet { store.setAutomatic(isAutomatic) } }

    private let store: any OfflineDownloadStoring
    /// How many reads run at once: gentle on the Mac.
    private let width = 4
    private static let day: TimeInterval = 24 * 3600
    private var task: Task<Void, Never>?

    public init(store: any OfflineDownloadStoring) {
        self.store = store
        savedAt = store.savedAt()
        isAutomatic = store.isAutomatic()
    }

    /// Saves everything when the last time was more than a day ago.
    public func runIfDue(_ reads: OfflineReads?, now: Date = Date()) async {
        guard isAutomatic, savedAt.map({ now.timeIntervalSince($0) > Self.day }) ?? true else { return }
        await run(reads)
    }

    public func run(_ reads: OfflineReads?) async {
        guard !isRunning, let reads else { return }
        isRunning = true
        let task = Task { await save(reads) }
        self.task = task
        await task.value
        self.task = nil
        isRunning = false
        part = nil
    }

    public func stop() { task?.cancel() }

    /// The copies were removed (sign out, or by the person).
    public func forget() {
        stop()
        savedAt = nil
        message = nil
        store.save(nil)
    }

    private func save(_ reads: OfflineReads) async {
        let steps = reads.steps
        message = nil
        doneParts = 0
        allParts = steps.count
        var incomplete: [String] = []
        for step in steps {
            guard !Task.isCancelled else { return }
            part = step.title
            switch await Self.perform(step, width: width, answers: reads.serverAnswers) {
            case .complete: break
            case .incomplete: incomplete.append(step.title)
            case .unreachable:
                message = "The server cannot be reached, so nothing more was saved. What was saved before is still here."
                return
            }
            doneParts += 1
        }
        guard !Task.isCancelled else { return }
        guard incomplete.count < steps.count else {
            message = "The services behind the server do not answer, so nothing was saved."
            return
        }
        savedAt = Date()
        store.save(savedAt)
        if !incomplete.isEmpty { message = "Not everything could be read in: \(incomplete.joined(separator: ", "))." }
    }

    private enum Outcome { case complete, incomplete, unreachable }

    private nonisolated static func perform(
        _ step: OfflineReads.Step, width: Int, answers: @escaping @Sendable () async -> Bool
    ) async -> Outcome {
        do {
            let reads = try await step.reads()
            return try await withThrowingTaskGroup(of: Bool.self) { group in
                var waiting = reads.makeIterator()
                var isComplete = true
                func addNext() {
                    guard let read = waiting.next() else { return }
                    group.addTask {
                        do {
                            try await read()
                            return true
                        } catch {
                            // One slow read is only left out; without a server there is no point in trying the rest.
                            if isUnreachable(error), await !answers() { throw error }
                            return false
                        }
                    }
                }
                for _ in 0..<width { addNext() }
                while let ok = try await group.next() {
                    if !ok { isComplete = false }
                    if !Task.isCancelled { addNext() }
                }
                return isComplete ? .complete : .incomplete
            }
        } catch {
            return isUnreachable(error) ? .unreachable : .incomplete
        }
    }

    private nonisolated static func isUnreachable(_ error: any Error) -> Bool {
        if case APIError.network = error { return true }
        return false
    }
}
