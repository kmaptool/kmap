import Foundation

#if os(Windows)
import WinSDK
#endif

/// The memory of this computer, and the part kmap may use.
enum MachineMemory {
    /// For the workers of 1 stage, as other stages run beside it and swapping costs more than
    /// waiting.
    static let shareForStage = 0.5
    private static let bytesPerGB = 1_073_741_824

    private static let known = Locked<Int?>(nil)

    /// In whole gigabytes: as set, or by `KMAP_MEMORY_GB`, or all.
    static var gigabytes: Int {
        known.withLock { known in
            if let known { return known }
            let asked = ProcessInfo.processInfo.environment["KMAP_MEMORY_GB"].flatMap { Int($0) }
            let found = asked.flatMap { $0 > 0 ? $0 : nil } ?? physicalGB
            known = found
            return found
        }
    }

    static var bytesForStage: Int {
        Int(exactly: (Double(gigabytes) * shareForStage * Double(bytesPerGB)).rounded(.down)) ?? .max
    }

    /// Of this process so far, in bytes. 0 where unknown.
    static var peak: Int64 {
        #if os(Windows)
        // The K32 function is in kernel32, so psapi.lib is not linked.
        var counters = PROCESS_MEMORY_COUNTERS()
        counters.cb = DWORD(MemoryLayout<PROCESS_MEMORY_COUNTERS>.size)
        guard K32GetProcessMemoryInfo(GetCurrentProcess(), &counters, counters.cb) else { return 0 }
        return Int64(counters.PeakWorkingSetSize)
        #elseif canImport(Darwin)
        var usage = rusage()
        return getrusage(RUSAGE_SELF, &usage) == 0 ? Int64(usage.ru_maxrss) : 0
        #else
        // Linux counts in kilobytes.
        var usage = rusage()
        return getrusage(RUSAGE_SELF.rawValue, &usage) == 0 ? Int64(usage.ru_maxrss) * 1024 : 0
        #endif
    }

    private static var physicalGB: Int {
        #if os(Windows)
        // Foundation may give 0.
        var status = MEMORYSTATUSEX()
        status.dwLength = DWORD(MemoryLayout<MEMORYSTATUSEX>.size)
        if GlobalMemoryStatusEx(&status), status.ullTotalPhys > 0 {
            return max(1, Int(status.ullTotalPhys / UInt64(bytesPerGB)))
        }
        #endif
        return max(1, Int(ProcessInfo.processInfo.physicalMemory / UInt64(bytesPerGB)))
    }

    /// For this run. To be called before a build, as every stage reads it.
    static func set(gigabytes: Int) {
        known.withLock { $0 = max(1, gigabytes) }
    }
}
