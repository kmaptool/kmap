import Foundation

/// The seconds of each scan and of its parts. The scans run side by side, so the time of the pass
/// is only that of the longest.
final class ScanTimings: Sendable {
    private let entries = Locked<[(what: String, seconds: Double)]>([])

    var slowestFirst: [(what: String, seconds: Double)] {
        entries.withLock { $0 }.sorted { $0.seconds > $1.seconds }
    }

    func timed<T>(_ what: String, _ body: () throws -> T) rethrows -> T {
        let started = Date()
        defer { note(what, seconds: Date().timeIntervalSince(started)) }
        return try body()
    }

    func note(_ what: String, seconds: Double) {
        entries.withLock { $0.append((what, seconds)) }
    }
}
