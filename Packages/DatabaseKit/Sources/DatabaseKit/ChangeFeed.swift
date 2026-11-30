import Foundation
import Synchronization

/// Multi-reader change signal: one `AsyncStream` per caller, each buffering only the latest
/// change. DatabaseKit cannot use `StateStreamKit` (shared packages never import each other).
final class ChangeFeed: Sendable {
    private let continuations = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])

    func stream() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Void.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let id = UUID()
        continuations.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.continuations.withLock { $0[id] = nil }
        }
        return stream
    }

    func notify() {
        continuations.withLock { all in
            for continuation in all.values { continuation.yield() }
        }
    }

    deinit {
        // Finish outside the lock: `finish()` runs `onTermination`, which takes the lock.
        let all = continuations.withLock { all in
            defer { all.removeAll() }
            return Array(all.values)
        }
        for continuation in all { continuation.finish() }
    }
}
