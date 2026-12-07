import Foundation

enum FetchLine {
    /// The total size is unknown, so the estimate rests on the tiles finished.
    static func text(
        source: String,
        done: Int,
        of total: Int,
        received: Int64,
        elapsed: TimeInterval,
        secondsLeft: Double?
    ) -> String {
        var text = "\(source) \(done)/\(total) · \(Fmt.bytes(received))"
        // The first tiles are still opening connections.
        guard elapsed > Remaining.settlesAfter, received > 0 else { return text }
        text += "  ·  \(Fmt.rate(Double(received) / elapsed))"
        guard let secondsLeft else { return text }
        return text + "  ·  \(Fmt.duration(secondsLeft)) left"
    }
}
