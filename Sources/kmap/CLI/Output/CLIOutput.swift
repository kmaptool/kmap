import Foundation

/// The answer of a run: prose through `CLILog`, and events under `--json`.
enum CLIOutput {
    private static let options = Locked(CLIOptions())

    static var isJSON: Bool { options.withLock { $0.json } }

    /// The lowest severity to report.
    static var showing: LogSeverity { options.withLock { $0.showing } }

    static func begin(_ asked: CLIOptions, command: String) {
        options.withLock { $0 = asked }
        EventStream.restart()
        CLILog.proseSuppressed = asked.json
        event(
            "start",
            [
                "command": .string(command),
                "version": .string(Version.full),
                "schema": .int(EventStream.schema)
            ]
        )
    }

    @discardableResult
    static func end(_ code: Int32) -> Int32 {
        event("end", ["ok": .bool(code == 0), "code": .int(Int(code))])
        return code
    }

    static func result(_ data: JSONValue) {
        event("result", ["data": data])
    }

    static func failure(_ message: String, code: Int32 = CLIExit.failed) -> Int32 {
        CLILog.error(message)
        event("error", ["message": .string(message), "code": .int(Int(code))])
        return code
    }

    static func cancelled() -> Int32 {
        CLILog.line("\ncancelled")
        result(["cancelled": .bool(true)])
        return CLIExit.cancelled
    }

    static func refuse(_ message: String) -> Int32 {
        failure(message, code: CLIExit.refused)
    }

    static func refuse(_ lines: [String]) -> Int32 {
        for line in lines { CLILog.error(line) }
        event(
            "error",
            [
                "message": .string(lines.joined(separator: "; ")),
                "code": .int(Int(CLIExit.refused)),
                "refused": .array(lines.map(JSONValue.string))
            ]
        )
        return CLIExit.refused
    }

    static func log(_ line: LogEvent) {
        guard isJSON else { return }
        var fields: [String: JSONValue] = [
            "severity": .string(line.severity.name),
            "kind": .string(line.kind.rawValue),
            "text": .string(line.text)
        ]
        if let stage = line.stage { fields["stage"] = .string(stage) }
        if !line.fields.isEmpty { fields["fields"] = .object(line.fields) }
        event("log", fields)
    }

    static func stage(_ id: String, _ status: String, title: String, detail: String) {
        var fields: [String: JSONValue] = [
            "stage": .string(id),
            "status": .string(status),
            "title": .string(title)
        ]
        if !detail.isEmpty { fields["detail"] = .string(detail) }
        event("stage", fields)
    }

    static func progress(
        stage id: String?,
        fraction: Double?,
        overall: Double,
        detail: String = ""
    ) {
        var fields: [String: JSONValue] = ["overall": .double(wholePercent(overall))]
        if let id { fields["stage"] = .string(id) }
        if let fraction { fields["fraction"] = .double(wholePercent(fraction)) }
        if !detail.isEmpty { fields["detail"] = .string(detail) }
        event("progress", fields)
    }

    private static func wholePercent(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    private static func event(_ name: String, _ fields: [String: JSONValue]) {
        guard isJSON else { return }
        EventStream.write(name, fields)
    }
}
