import Foundation

/// Repeats a file operation while another process holds the file. On Windows antivirus, indexers
/// and cloud clients block a new file for a moment.
enum FileRetry {
    /// Short first: a scanner needs tens of milliseconds. Over a second in all.
    static let pausesMilliseconds: [UInt32] = [10, 20, 40, 80, 160, 320, 640]

    /// Throws the last error when the pauses are over, and at once one that is not transient.
    static func attempt<T>(
        isTransient: (Error) -> Bool,
        pause: (UInt32) -> Void = { Thread.sleep(forTimeInterval: Double($0) / 1000) },
        _ body: () throws -> T
    ) throws -> T {
        for milliseconds in pausesMilliseconds {
            do {
                return try body()
            } catch {
                guard isTransient(error) else { throw error }
                pause(milliseconds)
            }
        }
        return try body()
    }
}
