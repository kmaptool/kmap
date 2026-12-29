import Foundation

/// The pauses between the tries of a request, and their number.
enum Retry {
    static let tries = 3

    /// The number of times the pause doubles.
    private static let doublings = 3

    /// Seconds before the retry after `failures` in a row: 2, 4, 8, and then 8.
    static func pause(after failures: Int) -> Int { 1 << min(failures, doublings) }

    @Sendable static func backOff(after failures: Int) async throws {
        try await wait(seconds: pause(after: failures))
    }

    @Sendable static func wait(seconds: Int) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
    }

    /// Repeats `body` after growing pauses on a transient error, up to 3 more times. A mirror may
    /// drop 1 of several simultaneous HEADs.
    static func repeating<T>(
        attempts: Int = tries,
        pause: (Int) async throws -> Void = backOff,
        _ body: () async throws -> T
    ) async throws -> T {
        var failures = 0
        while true {
            do {
                return try await body()
            } catch {
                if Task.isCancelled { throw error }
                guard failures < attempts, NetworkFault.isPassing(error) else { throw error }
                failures += 1
                try await pause(failures)
            }
        }
    }
}
