import Foundation

/// The log of 1 run. Each event is numbered and sent to every sink that takes its severity: the
/// ring of the interface and the log file.
///
/// `@unchecked Sendable`: the outlets, the floor and the number are used only under `lock`, and a
/// sink has a lock of its own.
final class Log: @unchecked Sendable {
    /// A sink and the lowest severity it takes.
    private struct Outlet {
        let sink: LogSink
        var floor: LogSeverity
    }

    private let lock = NSLock()
    /// Held while the sinks besides the ring get events. Never waited for under `lock`, as a disk
    /// may be slow.
    private let writing = NSLock()
    /// The events for these sinks, in the order of their numbers.
    private var waiting: [LogEvent] = []
    /// That of the ring is the first.
    private var outlets: [Outlet]
    private var lowest: LogSeverity
    private var sequence = 0
    private let ring: LogRing

    /// - Parameters:
    ///   - limit: of the events in the ring.
    ///   - mirrorTo: a file for the events of every severity.
    ///   - showing: the lowest severity in the interface.
    init(limit: Int = 4000, mirrorTo url: URL? = nil, showing: LogSeverity = .info) {
        ring = LogRing(limit: limit)
        outlets = [Outlet(sink: ring, floor: showing)]
        if let url, let file = LogFile(at: url) {
            outlets.append(Outlet(sink: file, floor: .debug))
        }
        lowest = outlets.map(\.floor).min() ?? showing
    }

    /// The lowest severity in the interface. An event below the floors of all sinks is not kept, so
    /// a lower value does not bring it back.
    var showing: LogSeverity {
        get { lock.lock(); defer { lock.unlock() }; return outlets[0].floor }
        set {
            lock.lock()
            outlets[0].floor = newValue
            lowest = outlets.map(\.floor).min() ?? newValue
            lock.unlock()
        }
    }

    /// The number of the last event.
    var lastSeq: Int {
        lock.lock()
        defer { lock.unlock() }
        return sequence
    }

    var count: Int { ring.count }

    func attach(_ sink: LogSink, showing floor: LogSeverity = .debug) {
        lock.lock()
        outlets.append(Outlet(sink: sink, floor: floor))
        lowest = outlets.map(\.floor).min() ?? floor
        lock.unlock()
    }

    /// Removes control sequences and drops an event without text, as another program may write
    /// blank lines.
    func send(_ event: LogEvent) {
        var event = event
        event.text = stripControlSequences(event.text)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\r\n"))
        guard !event.text.isEmpty else { return }

        lock.lock()
        guard event.severity >= lowest else { lock.unlock(); return }
        sequence += 1
        event.seq = sequence
        if event.severity >= outlets[0].floor { ring.receive(event) }
        guard outlets.count > 1 else { lock.unlock(); return }
        waiting.append(event)
        lock.unlock()
        writeWaiting()
    }

    func append(_ text: String, stage: String? = nil, fields: [String: JSONValue] = [:]) {
        send(LogEvent(text: text, stage: stage, fields: fields))
    }

    func step(_ text: String, stage: String? = nil, fields: [String: JSONValue] = [:]) {
        send(LogEvent(text: text, kind: .step, stage: stage, fields: fields))
    }

    func ok(_ text: String, stage: String? = nil, fields: [String: JSONValue] = [:]) {
        send(LogEvent(text: text, kind: .ok, stage: stage, fields: fields))
    }

    func warn(_ text: String, stage: String? = nil, fields: [String: JSONValue] = [:]) {
        send(LogEvent(text: text, severity: .warn, stage: stage, fields: fields))
    }

    func error(_ text: String, stage: String? = nil, fields: [String: JSONValue] = [:]) {
        send(LogEvent(text: text, severity: .error, stage: stage, fields: fields))
    }

    func debug(_ text: String, stage: String? = nil, fields: [String: JSONValue] = [:]) {
        send(LogEvent(text: text, severity: .debug, stage: stage, fields: fields))
    }

    /// A line of another program.
    func output(_ text: String, stage: String? = nil) {
        send(LogEvent(text: text, severity: .debug, kind: .output, stage: stage))
    }

    /// Oldest first.
    func snapshot() -> [LogEvent] { ring.snapshot() }

    /// An event that another thread took is written when this returns.
    private func writeWaiting() {
        writing.lock()
        defer { writing.unlock() }
        lock.lock()
        let events = waiting, targets = outlets.dropFirst()
        waiting = []
        lock.unlock()
        for event in events {
            for outlet in targets where event.severity >= outlet.floor { outlet.sink.receive(event) }
        }
    }
}
