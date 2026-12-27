import Foundation

enum Blocking {
    /// Runs long work on a thread of a dispatch queue, not on one of the cooperative pool.
    static func run<Answer: Sendable>(_ work: @escaping @Sendable () throws -> Answer) async throws -> Answer {
        try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async { done.resume(with: Result { try work() }) }
        }
    }

    /// Waits for async work on a thread of a dispatch queue. Not for the threads of the cooperative
    /// pool: the work may need them.
    static func wait<Answer: Sendable>(for work: @escaping @Sendable () async throws -> Answer) throws -> Answer {
        let gate = DispatchSemaphore(value: 0)
        let landed = Locked<Result<Answer, Error>?>(nil)
        Task {
            let result: Result<Answer, Error>
            do { result = .success(try await work()) } catch { result = .failure(error) }
            landed.withLock { $0 = result }
            gate.signal()
        }
        gate.wait()
        guard let result = landed.withLock({ $0 }) else { preconditionFailure("signalled without a result") }
        return try result.get()
    }
}
