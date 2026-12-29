import Foundation

#if os(Windows)
import WinSDK
#endif

/// The cores of this computer.
enum Machine {
    /// The performance cores where there are 2 kinds, else `cores`. For a few threads where latency
    /// counts.
    static let fastCores: Int = {
        #if canImport(Darwin)
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.logicalcpu", &count, &size, nil, 0) == 0, count > 0 {
            return min(Int(count), cores)
        }
        #endif
        return cores
    }()

    /// Those available to this process: fewer than the chip has in a container with a quota.
    static var cores: Int {
        #if os(Windows)
        // Foundation may count only the first processor group. 0xffff is ALL_PROCESSOR_GROUPS, a
        // macro that is not imported.
        let active = Int(GetActiveProcessorCount(WORD(0xffff)))
        if active > 0 { return active }
        #endif
        return max(1, ProcessInfo.processInfo.activeProcessorCount)
    }
}
