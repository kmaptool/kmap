import Foundation

final class CompileOutput: Sendable {
    private let state = Locked(CompileFindings())

    var findings: CompileFindings { state.withLock { $0 } }

    static func isCleanFinish(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("Number of ExitExceptions: 0")
    }

    /// - Returns: whether the line goes to the log.
    func take(_ line: String) -> Bool {
        if line.contains("HGTReader"), line.contains("not found") {
            if let cell = line.range(of: #"[NS]\d{2}[EW]\d{3}"#, options: .regularExpression) {
                state.withLock { _ = $0.missingElevation.insert(String(line[cell])) }
            }
            return false
        }
        if JavaWarmStart.isOwnRemark(line) { return false }
        if Self.isCleanFinish(line) { state.withLock { $0.finishedCleanly = true } }
        if line.contains("java.lang.OutOfMemoryError") { state.withLock { $0.outOfMemory = true } }
        if line.contains("RGN section"), line.contains("too big") {
            let tile = line.range(of: #"(\d{8})\.osm\.pbf"#, options: .regularExpression)
                .flatMap { Int(line[$0].prefix(8)) }
            state.withLock {
                $0.overflowed = true
                if let tile { $0.denseTiles.append(tile) }
            }
        }
        return true
    }
}
