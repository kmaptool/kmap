import Foundation

/// Timing lines for a debug build or with `KMAP_TIMING` set.
enum Measured {
    #if DEBUG
    static let isOn = true
    #else
    static let isOn = ProcessInfo.processInfo.environment["KMAP_TIMING"] != nil
    #endif

    /// Nil where timing is off, and for work shorter than `atLeast` seconds.
    static func line(_ what: String, since: Date, atLeast: Double = 0.2) -> String? {
        guard isOn else { return nil }
        let seconds = Date().timeIntervalSince(since)
        guard seconds >= atLeast else { return nil }
        return String(format: "  %@ %.1f s, up to %@", what, seconds, Fmt.bytes(MachineMemory.peak))
    }
}
