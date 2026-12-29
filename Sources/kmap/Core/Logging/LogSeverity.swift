/// Whether an event is shown. Its look is in `LogKind`.
enum LogSeverity: Int, Comparable, Sendable {
    /// Command lines, times and the output of other programs. Shown on request only.
    case debug
    case info
    /// The run goes on, but not everything is as requested.
    case warn
    /// The request cannot be fulfilled.
    case error

    var name: String {
        switch self {
        case .debug: return "debug"
        case .info: return "info"
        case .warn: return "warn"
        case .error: return "error"
        }
    }

    static func < (a: LogSeverity, b: LogSeverity) -> Bool { a.rawValue < b.rawValue }
}
