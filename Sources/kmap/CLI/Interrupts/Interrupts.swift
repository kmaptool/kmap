import Foundation

#if os(Windows)
import WinSDK
#endif

/// Ctrl+C, SIGTERM and a closed terminal cancel the work; a 2nd Ctrl+C ends kmap at
/// once, see `ProgramEnd`. On Windows the system ends it with a closed console.
enum Interrupts {
    private static let state = Locked<(action: (@Sendable () -> Void)?, asked: Bool)>((nil, false))

    static func act(_ action: @escaping @Sendable () -> Void) {
        state.withLock { $0.action = action }
    }

    /// - Parameter forcing: whether a repeat leaves at once. A closed terminal sends its hang-up
    ///   twice.
    static func arrive(forcing: Bool) {
        let (action, again) = state.withLock { state in
            defer { state.asked = true }
            return (state.action, state.asked)
        }
        if again, forcing {
            ProgramEnd.clear(grace: 0)
            ConsoleCodePage.restoreFound()
            exit(CLIExit.cancelled)
        }
        action?()
    }

    static func cancelling(_ work: @escaping @Sendable () async -> Int32) async -> Int32 {
        // An interrupt may come before there is a task.
        let started = Locked<(task: Task<Int32, Never>?, asked: Bool)>((nil, false))
        let watch = InterruptWatch {
            started.withLock {
                $0.asked = true
                $0.task?.cancel()
            }
        }
        defer { watch.stop() }
        let task = Task { await work() }
        let asked = started.withLock {
            $0.task = task
            return $0.asked
        }
        if asked { task.cancel() }
        return await task.value
    }

    /// For `work` on its own threads, which task cancellation does not reach.
    static func stopping<T>(_ work: (_ shouldStop: @escaping @Sendable () -> Bool) throws -> T) rethrows -> T {
        let asked = Locked(false)
        let watch = InterruptWatch { asked.withLock { $0 = true } }
        defer { watch.stop() }
        return try work { asked.withLock { $0 } }
    }
}
