import Foundation

/// The line of a running download.
enum DownloadLine {
    /// Between the parts of the line.
    static let separator = "  ·  "

    /// The size, the speed and the time left, for a stage. The time is given by the caller: that of
    /// this file, or of a whole stage.
    static func text(_ progress: DownloadProgress, secondsLeft: Double?) -> String {
        var parts = ["\(Fmt.bytes(progress.received)) / \(Fmt.bytes(progress.total))", Fmt.rate(progress.rate)]
        if let secondsLeft, secondsLeft.isFinite {
            parts.append(t("%@ left", Fmt.duration(secondsLeft)))
        }
        return parts.joined(separator: separator)
    }
}
