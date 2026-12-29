import Foundation

/// The log of a run in a file. With `KMAP_LOG_TIME`, each line begins with the seconds since the start.
final class LogFile: LogSink {
    private static let stamped = ProcessInfo.processInfo.environment["KMAP_LOG_TIME"] != nil

    private let lock = NSLock()
    private let handle: FileHandle
    private let born = Date()

    init?(at url: URL) {
        Folders.ensure(url.deletingLastPathComponent())
        guard let handle = try? FileTools.openForWriting(url, appending: false) else { return nil }
        self.handle = handle
    }

    deinit { try? handle.close() }

    /// Made in the folder, with a number after the name where 2 runs begin in 1 second.
    /// - Returns: nil where it cannot be made.
    static func new(_ name: String, in folder: URL) -> URL? {
        Folders.ensure(folder)
        for copy in 1... {
            let url = folder.appendingPathComponent(copy == 1 ? "\(name).log" : "\(name)-\(copy).log")
            if (try? FileTools.makeNew(url)) != nil { return url }
            guard FileTools.exists(url) else { return nil }
        }
        return nil
    }

    func receive(_ event: LogEvent) {
        let stamp = Self.stamped ? String(format: "%8.2f ", event.at.timeIntervalSince(born)) : ""
        let line = Data((stamp + event.text + "\n").utf8)
        lock.lock()
        try? handle.write(contentsOf: line)
        lock.unlock()
    }
}
