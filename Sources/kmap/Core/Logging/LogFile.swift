import Foundation

/// Writes events to a file as they come, so that a finished run has a record. `KMAP_LOG_TIME` puts
/// the seconds since the start before each line.
final class LogFile: LogSink {
    private let lock = NSLock()
    private var handle: FileHandle?
    private let born = Date()
    private static let stamped = ProcessInfo.processInfo.environment["KMAP_LOG_TIME"] != nil

    init?(at url: URL) {
        Paths.ensure(url.deletingLastPathComponent())
        guard let handle = try? FileTools.openForWriting(url, appending: false) else { return nil }
        self.handle = handle
    }

    /// Made in the folder, with a number after the name where 2 runs begin in 1 second.
    /// - Returns: nil where it cannot be made.
    static func new(_ name: String, in folder: URL) -> URL? {
        Paths.ensure(folder)
        for copy in 1... {
            let url = folder.appendingPathComponent(copy == 1 ? "\(name).log" : "\(name)-\(copy).log")
            if (try? FileTools.makeNew(url)) != nil { return url }
            guard FileTools.exists(url) else { return nil }
        }
        return nil
    }

    deinit { try? handle?.close() }

    func receive(_ event: LogEvent) {
        let stamp =
            Self.stamped
            ? String(format: "%8.2f ", event.at.timeIntervalSince(born)) : ""
        guard let data = (stamp + event.text + "\n").data(using: .utf8) else { return }
        lock.lock()
        try? handle?.write(contentsOf: data)
        lock.unlock()
    }
}
