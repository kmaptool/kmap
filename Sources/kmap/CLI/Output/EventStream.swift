import Foundation

/// The `--json` stream, 1 object a line. `seq` has no gaps, so a lost line shows.
enum EventStream {
    /// Raised when a field is removed or changes meaning.
    static let schema = 1

    private static let sequence = Locked(0)

    private static let clock: Locked<ISO8601DateFormatter> = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(identifier: "UTC")
        return Locked(formatter)
    }()

    static func restart() { sequence.withLock { $0 = 0 } }

    static func write(_ name: String, _ fields: [String: JSONValue]) {
        // 1 lock for the number and the line, so the lines keep the order of `seq`.
        sequence.withLock { last in
            last += 1
            var object = fields
            object["event"] = .string(name)
            object["seq"] = .int(last)
            object["at"] = .string(clock.withLock { $0.string(from: Date()) })
            CLILog.data(JSONValue.object(object).line())
        }
    }
}
