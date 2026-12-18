import Foundation

/// Short runs. Nil where the tool does not start, or the program is ending.
enum ProcessProbe {
    static let defaultTimeout: TimeInterval = 20

    /// Nil also at the timeout.
    static func exitCode(
        _ executable: String,
        _ arguments: [String],
        timeout: TimeInterval = defaultTimeout,
        tools: RunningTools = .shared
    ) -> Int32? {
        guard let process = process(executable, arguments, tools) else { return nil }
        process.standardOutput = ChildStreams.discarded
        process.standardError = ChildStreams.discarded
        do { try process.run() } catch { return nil }
        return ended(process, within: timeout, tools)
    }

    /// Both streams, whatever the exit code, and at the timeout what there is so far:
    /// `java -version` prints to the error stream.
    static func capture(
        _ executable: String,
        _ arguments: [String],
        timeout: TimeInterval = defaultTimeout,
        tools: RunningTools = .shared
    ) -> String? {
        run(executable, arguments, timeout: timeout, errorsToo: true, tools)?.text
    }

    /// The standard output, only of a run that exits with 0.
    static func output(
        _ executable: String,
        _ arguments: [String],
        timeout: TimeInterval = defaultTimeout,
        tools: RunningTools = .shared
    ) -> String? {
        guard let run = run(executable, arguments, timeout: timeout, errorsToo: false, tools), run.status == 0
        else { return nil }
        return run.text
    }

    private static func run(
        _ executable: String,
        _ arguments: [String],
        timeout: TimeInterval,
        errorsToo: Bool,
        _ tools: RunningTools
    ) -> (text: String, status: Int32?)? {
        guard let process = process(executable, arguments, tools) else { return nil }
        let printed = Locked(Data())
        let output = PipeReader { data in printed.withLock { $0.append(data) } }
        process.standardOutput = output.pipe
        process.standardError = errorsToo ? output.pipe : ChildStreams.discarded
        output.start()
        do { try process.run() } catch {
            output.finish(reading: false)
            return nil
        }
        let status = ended(process, within: timeout, tools)
        output.finish(reading: true)
        // Lossy: a localized banner may hold a stray byte.
        return (String(decoding: printed.withLock { $0 }, as: UTF8.self), status)
    }

    private static func process(_ executable: String, _ arguments: [String], _ tools: RunningTools) -> Process? {
        guard FileTools.isExecutable(executable), !tools.isLeaving else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = ChildStreams.empty
        return process
    }

    private static func ended(_ process: Process, within timeout: TimeInterval, _ tools: RunningTools) -> Int32? {
        tools.track(process)
        defer { tools.untrack(process) }
        guard ProcessSignal.waitForExit(process, within: timeout) else {
            tools.stop(process)
            return nil
        }
        return process.terminationStatus
    }
}
