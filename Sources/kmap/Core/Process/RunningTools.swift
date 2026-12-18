import Foundation

/// A closed terminal does not stop them: each is in a group of its own.
final class RunningTools: Sendable {
    static let shared = RunningTools()

    static let exitGrace: TimeInterval = 2

    private let live = Locked<[ObjectIdentifier: (process: Process, alone: Bool)]>([:])
    private let leaving = Locked(false)

    var isLeaving: Bool { leaving.withLock { $0 } }

    /// - Parameter alone: signal the tool, not its group: dpkg under apt finishes.
    func track(_ process: Process, alone: Bool = false) {
        live.withLock { $0[ObjectIdentifier(process)] = (process, alone) }
        if isLeaving { insist(on: process) }
    }

    func untrack(_ process: Process) {
        _ = live.withLock { $0.removeValue(forKey: ObjectIdentifier(process)) }
    }

    /// Stops the tools started later too.
    func leave(grace: TimeInterval = exitGrace) {
        leaving.withLock { $0 = true }
        stopAll(grace: grace)
    }

    func stopAll(grace: TimeInterval = exitGrace) {
        let tracked = live.withLock { Array($0.values) }
        let running = tracked.filter(\.process.isRunning)
        for tool in running { ProcessSignal.ask(tool.process, alone: tool.alone) }
        let deadline = Date().addingTimeInterval(grace)
        while running.contains(where: \.process.isRunning), Date() < deadline {
            Thread.sleep(forTimeInterval: ProcessSignal.pollInterval)
        }
        // A cancelled tool that has ended may leave its group behind.
        for tool in tracked { ProcessSignal.insist(on: tool.process, alone: tool.alone) }
    }

    func stop(_ process: Process) {
        ask(process)
        ProcessSignal.waitForExit(process, within: Self.exitGrace)
        // Also after its exit: what it started may live on.
        insist(on: process)
        ProcessSignal.waitForExit(process, within: Self.exitGrace)
    }

    func ask(_ process: Process) { ProcessSignal.ask(process, alone: isAlone(process)) }

    func insist(on process: Process) { ProcessSignal.insist(on: process, alone: isAlone(process)) }

    private func isAlone(_ process: Process) -> Bool {
        live.withLock { $0[ObjectIdentifier(process)]?.alone ?? false }
    }
}
