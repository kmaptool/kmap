import Foundation

struct LogEvent: Sendable {
    var text: String
    var severity: LogSeverity = .info
    var kind: LogKind = .plain
    /// Of a build.
    var stage: String?
    /// The data of the text for a program.
    var fields: [String: JSONValue] = [:]
    var at: Date = Date()
    /// From 1, set by `Log`. A gap is an event that was not sent to this reader.
    var seq: Int = 0
}
