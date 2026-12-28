import Foundation

/// Waits for work only so long. The work is not cancelled when the time is up: it may be renewing the sign in, whose token works
/// once, and an answer that comes late is still kept for the next time.
enum Deadline {
    private final class Once<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Value, any Error>?
        private var early: Result<Value, any Error>?
        private var isDone = false

        func wait(_ continuation: CheckedContinuation<Value, any Error>) {
            let result: Result<Value, any Error>? = lock.withLock {
                if early == nil { self.continuation = continuation }
                return early
            }
            if let result { continuation.resume(with: result) }
        }

        func finish(_ result: Result<Value, any Error>) {
            let waiting: CheckedContinuation<Value, any Error>? = lock.withLock {
                guard !isDone else { return nil }
                isDone = true
                if continuation == nil { early = result }
                defer { continuation = nil }
                return continuation
            }
            waiting?.resume(with: result)
        }
    }

    /// Throws `URLError(.timedOut)` when the work takes longer.
    static func first<Value: Sendable>(within seconds: TimeInterval, _ work: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let once = Once<Value>()
        Task {
            do { once.finish(.success(try await work())) } catch { once.finish(.failure(error)) }
        }
        let timer = Task {
            try await Task.sleep(for: .seconds(seconds))
            once.finish(.failure(URLError(.timedOut)))
        }
        defer { timer.cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { once.wait($0) }
        } onCancel: {
            once.finish(.failure(CancellationError()))
        }
    }
}
