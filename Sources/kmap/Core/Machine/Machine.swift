import Foundation

#if os(Windows)
import WinSDK
#endif

/// The resources of this process and the concurrency they allow.
enum Machine {
    /// Cores available to this process, not the cores the chip has: a quality-of-service
    /// class or a container CPU quota lowers it.
    static var cores: Int {
        #if os(Windows)
        // Foundation may count only the first processor group, so Windows itself is called. 0xffff
        // is ALL_PROCESSOR_GROUPS, a macro that is not imported.
        let active = Int(GetActiveProcessorCount(WORD(0xffff)))
        if active > 0 { return active }
        #endif
        return max(1, ProcessInfo.processInfo.activeProcessorCount)
    }

    /// Performance cores where the platform has them, else `cores`. For work on a few lanes where
    /// latency counts. Other work uses `cores`.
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

    /// Raises the limit on open files to at least `count` where possible. A macOS terminal gives
    /// 256, and a split has a file open per tile.
    static func allowOpenFiles(_ count: Int) {
        #if !os(Windows)
        #if os(Linux)
        let resource = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
        #else
        let resource = RLIMIT_NOFILE
        #endif
        var limit = rlimit()
        guard getrlimit(resource, &limit) == 0, limit.rlim_cur < rlim_t(count) else { return }
        #if canImport(Darwin)
        var most = limit.rlim_max
        // Darwin refuses a soft limit past the per-process maximum.
        var perProcess: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.maxfilesperproc", &perProcess, &size, nil, 0) == 0, perProcess > 0 {
            most = min(most, rlim_t(perProcess))
        }
        #else
        let most = limit.rlim_max
        #endif
        limit.rlim_cur = min(rlim_t(count), most)
        _ = setrlimit(resource, &limit)
        #endif
    }

    /// No more than the tiles, the cores or the gigabytes of heap. The jobs share 1 heap, with
    /// about 1 GB of live data each at `referenceNodesPerTile`.
    static func compileJobs(tiles: Int, heapGB: Int, nodesPerTile: Int) -> Int {
        let perJobGB = max(1.0, Double(nodesPerTile) / Double(referenceNodesPerTile))
        let byHeap = Int((Double(max(1, heapGB)) - 1) / perJobGB)
        return max(1, min(tiles, cores, max(1, byHeap)))
    }

    /// The tile size for 1 GB per job.
    private static let referenceNodesPerTile = 1_200_000

    /// Whole gigabytes of physical memory, or the smaller figure of `KMAP_MEMORY_GB` or `told(_:)`.
    static var memoryGB: Int {
        said.withLock { said in
            if let said { return said }
            if let told = ProcessInfo.processInfo.environment["KMAP_MEMORY_GB"],
                let gigabytes = Int(told), gigabytes > 0
            {
                said = gigabytes
                return gigabytes
            }
            said = physicalGB
            return physicalGB
        }
    }

    /// In whole gigabytes. From the system on Windows, where Foundation may give 0.
    private static var physicalGB: Int {
        #if os(Windows)
        var status = MEMORYSTATUSEX()
        status.dwLength = DWORD(MemoryLayout<MEMORYSTATUSEX>.size)
        if GlobalMemoryStatusEx(&status), status.ullTotalPhys > 0 {
            return max(1, Int(status.ullTotalPhys / 1_073_741_824))
        }
        #endif
        return max(1, Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824))
    }

    /// Sets the memory for this run. Once, before a build starts, as it is read on every queue.
    static func told(_ gigabytes: Int) {
        said.withLock { $0 = max(1, gigabytes) }
    }

    private static let said = Locked<Int?>(nil)

    /// Of the memory, for the workers of a stage: other stages run beside it, and swapping costs
    /// more than waiting.
    private static let shareForLanes = 0.5

    /// The bytes for the workers of a stage.
    static var bytesForLanes: Int {
        Int(exactly: (Double(memoryGB) * shareForLanes * 1_073_741_824).rounded(.down)) ?? .max
    }

    /// How many workers of `gigabytes` each may run at once: up to `wanted`, by the memory for a
    /// stage, and at least 1.
    static func lanes(
        _ wanted: Int,
        holdingEach gigabytes: Double,
        memoryGB: Int = Machine.memoryGB
    ) -> Int {
        guard gigabytes > 0 else { return max(1, wanted) }
        let byMemory = Int(Double(memoryGB) * shareForLanes / gigabytes)
        return max(1, min(wanted, byMemory))
    }

    /// Workers for a decode pass. A file does not feed more than 16.
    static var readers: Int { min(cores, 16) }

    /// Workers for a pass with a buffer each. The reader and the writer have a core each, and 1
    /// for both on a small machine.
    static var workers: Int { max(1, cores - (cores > 4 ? 2 : 1)) }

    /// The largest resident memory of this process so far, in bytes. 0 where unknown.
    static func memoryInUse() -> Int64 {
        #if os(Windows)
        // Windows has no `rusage`; `PeakWorkingSetSize` is the same. The K32 function is in
        // kernel32, so psapi.lib is not linked.
        var counters = PROCESS_MEMORY_COUNTERS()
        counters.cb = DWORD(MemoryLayout<PROCESS_MEMORY_COUNTERS>.size)
        guard K32GetProcessMemoryInfo(GetCurrentProcess(), &counters, counters.cb) else {
            return 0
        }
        return Int64(counters.PeakWorkingSetSize)
        #else
        var usage = rusage()
        // Glibc declares `who` as an enum and Darwin as a plain int.
        #if canImport(Darwin)
        let ok = getrusage(RUSAGE_SELF, &usage) == 0
        #else
        let ok = getrusage(RUSAGE_SELF.rawValue, &usage) == 0
        #endif
        guard ok else { return 0 }
        // Darwin reports bytes here, Linux kilobytes.
        #if canImport(Darwin)
        return Int64(usage.ru_maxrss)
        #else
        return Int64(usage.ru_maxrss) * 1024
        #endif
        #endif
    }
}
