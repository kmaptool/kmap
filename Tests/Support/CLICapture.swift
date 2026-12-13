@testable import kmap

enum CLICapture {
    static func of(_ body: () throws -> Void) rethrows -> (out: String, error: String) {
        let written = Locked((out: "", error: ""))
        let previous = collect(into: written)
        defer { CLILog.sink = previous }
        try body()
        return written.withLock { $0 }
    }

    static func awaiting(_ body: () async -> Void) async -> (out: String, error: String) {
        let written = Locked((out: "", error: ""))
        let previous = collect(into: written)
        defer { CLILog.sink = previous }
        await body()
        return written.withLock { $0 }
    }

    private static func collect(into written: Locked<(out: String, error: String)>) -> CLILog.Sink? {
        let previous = CLILog.sink
        CLILog.sink = { text, isError in
            written.withLock { if isError { $0.error += text } else { $0.out += text } }
        }
        return previous
    }
}
