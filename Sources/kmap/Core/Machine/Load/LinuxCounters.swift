#if os(Linux)
import Foundation

enum LinuxCounters {
    static func ticks() -> CPUTicks? {
        guard let text = try? String(contentsOfFile: "/proc/stat", encoding: .utf8),
            let line = text.split(separator: "\n").first(where: { $0.hasPrefix("cpu ") })
        else { return nil }
        // user nice system idle iowait irq softirq steal ...
        let fields = line.split(separator: " ").dropFirst().compactMap { UInt64($0) }
        guard fields.count >= 4 else { return nil }
        let idle = fields[3...].prefix(2).reduce(0, &+)
        let total = fields.reduce(0, &+)
        return CPUTicks(busy: total >= idle ? total - idle : 0, total: total)
    }

    static func utility() -> Double? { nil }

    /// By `MemAvailable`, the memory for a new program without swapping. `MemFree` is far less.
    static func memory() -> (used: UInt64, total: UInt64) {
        guard let text = try? String(contentsOfFile: "/proc/meminfo", encoding: .utf8) else {
            return (0, ProcessInfo.processInfo.physicalMemory)
        }
        var values: [String: UInt64] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: ":")
            guard parts.count == 2, let kilobytes = UInt64(parts[1].split(separator: " ").first ?? "") else { continue }
            values[String(parts[0])] = kilobytes * 1024
        }
        let total = values["MemTotal"] ?? ProcessInfo.processInfo.physicalMemory
        let available = values["MemAvailable"] ?? values["MemFree"] ?? 0
        return (total >= available ? total - available : 0, total)
    }
}
#endif
