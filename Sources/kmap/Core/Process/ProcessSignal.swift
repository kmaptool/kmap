import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Each child leads a group, which holds what it forks. Windows has no signals.
enum ProcessSignal {
    static let pollInterval: TimeInterval = 0.02

    /// - Parameter alone: the process, not its group.
    static func ask(_ process: Process, alone: Bool) {
        guard process.isRunning else { return }
        #if os(Windows)
        process.terminate()
        #else
        signal(process, SIGTERM, alone: alone)
        #endif
    }

    static func insist(on process: Process, alone: Bool) {
        #if os(Windows)
        if process.isRunning { process.terminate() }
        #else
        if process.isRunning {
            signal(process, SIGKILL, alone: alone)
        } else if process.processIdentifier > 0, !alone {
            // Its group may live on. Not the pid, which may be another process by now.
            kill(-process.processIdentifier, SIGKILL)
        }
        #endif
    }

    /// `waitUntilExit()` deadlocks on the main thread on Linux.
    @discardableResult
    static func waitForExit(_ process: Process, within seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: pollInterval)
        }
        return !process.isRunning
    }

    #if !os(Windows)
    /// The process itself where it leads no group.
    private static func signal(_ process: Process, _ number: Int32, alone: Bool) {
        let pid = process.processIdentifier
        guard pid > 0 else { return }
        if alone || kill(-pid, number) != 0 { kill(pid, number) }
    }
    #endif
}
