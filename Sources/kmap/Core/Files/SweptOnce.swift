import Foundation

/// Sweeps a folder of what a killed run left, at most once an hour per process: a sweep lists the
/// whole folder, and a build requests it for every file.
enum SweptOnce {
    private static let interval: TimeInterval = 3600
    private static let swept = Locked<[String: Date]>([:])

    static func sweep(_ folder: URL, now: Date = Date(), _ body: (URL) -> Void) {
        let path = folder.standardizedFileURL.path
        let isDue = swept.withLock { swept -> Bool in
            if let last = swept[path], now.timeIntervalSince(last) < interval { return false }
            swept[path] = now
            return true
        }
        if isDue { body(folder) }
    }
}
