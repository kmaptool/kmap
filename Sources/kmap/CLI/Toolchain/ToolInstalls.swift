import Foundation

struct ToolInstalls: Sendable {
    typealias Install = @Sendable (_ id: String, _ log: Log, _ runner: ProcessRunner) async throws -> Void

    private static let pollNanoseconds: UInt64 = 400_000_000
    private static let logLimit = 400

    /// What is left to install, computed after every tool: one may depend on another.
    let plan: @Sendable () -> [ToolStatus]
    let install: Install

    /// Nil where all are installed.
    func run() async -> Int32? {
        let log = Log(limit: Self.logLimit, showing: CLIOutput.showing)
        let printer = Locked(LogPrinter())
        let ticker = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.pollNanoseconds)
                printer.withLock { $0.drain(log) }
            }
        }
        defer { ticker.cancel() }
        var done: Set<String> = []
        while let tool = plan().first(where: { !done.contains($0.id) }) {
            done.insert(tool.id)
            if Task.isCancelled { return CLIOutput.cancelled() }
            CLILog.line("── installing \(tool.name)")
            do {
                try await install(tool.id, log, ProcessRunner())
                printer.withLock { $0.drain(log) }
            } catch {
                printer.withLock { $0.drain(log) }
                if Task.isCancelled { return CLIOutput.cancelled() }
                return CLIOutput.failure("failed: \(ErrorWords.of(error))")
            }
        }
        return nil
    }
}
