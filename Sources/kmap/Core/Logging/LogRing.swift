import Foundation

/// The last events, up to a limit. A reader gets a copy, so drawing does not block the work.
final class LogRing: LogSink {
    private let lock = NSLock()
    private var events: [LogEvent] = []
    /// The place of the next event in a full ring.
    private var oldest = 0
    private let limit: Int

    init(limit: Int = 4000) { self.limit = max(1, limit) }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return events.count
    }

    func receive(_ event: LogEvent) {
        lock.lock()
        if events.count < limit {
            events.append(event)
        } else {
            events[oldest] = event
            oldest = (oldest + 1) % limit
        }
        lock.unlock()
    }

    /// Oldest first.
    func snapshot() -> [LogEvent] {
        lock.lock()
        defer { lock.unlock() }
        guard oldest > 0 else { return events }
        return Array(events[oldest...] + events[..<oldest])
    }
}
