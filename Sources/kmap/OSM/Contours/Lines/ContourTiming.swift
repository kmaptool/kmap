import Foundation

/// The times of the contour stage, for `KMAP_CONTOUR_TIMING`.
enum ContourTiming {
    /// Read once: a lookup in the environment is too slow for a loop.
    static let on = ProcessInfo.processInfo.environment["KMAP_CONTOUR_TIMING"] != nil

    private static let record = Locked(ContourTimes())

    static func begin() {
        guard on else { return }
        record.withLock { $0 = ContourTimes() }
    }

    /// Seconds since the stage began.
    static func now() -> Double {
        let origin = record.withLock { $0.origin }
        return Double(DispatchTime.now().uptimeNanoseconds &- origin) / 1e9
    }

    @inline(__always)
    static func measure<T>(_ phase: String, _ body: () throws -> T) rethrows -> T {
        guard on else { return try body() }
        let started = DispatchTime.now().uptimeNanoseconds
        let out = try body()
        let seconds = Double(DispatchTime.now().uptimeNanoseconds &- started) / 1e9
        record.withLock { $0.add(phase, seconds) }
        return out
    }

    static func cell(_ cell: ContourCellTime) {
        guard on else { return }
        record.withLock { $0.cells.append(cell) }
    }

    /// Lines for the log of the build.
    static func report(wall: Double, lanes: Int) -> [String] {
        guard on else { return [] }
        return record.withLock { $0 }.lines(wall: wall, lanes: lanes)
    }
}
