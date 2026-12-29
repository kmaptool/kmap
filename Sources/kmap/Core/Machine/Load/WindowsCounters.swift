#if os(Windows)
import Foundation
import WinSDK

enum WindowsCounters {
    /// In units of 100 nanoseconds.
    static func ticks() -> CPUTicks? {
        var idle = FILETIME(), kernel = FILETIME(), user = FILETIME()
        guard GetSystemTimes(&idle, &kernel, &user) else { return nil }
        // The time of the kernel includes the idle time.
        let total = number(kernel) &+ number(user)
        let free = number(idle)
        return CPUTicks(busy: total >= free ? total - free : 0, total: total)
    }

    static func utility() -> Double? { ProcessorUtility.read() }

    static func memory() -> (used: UInt64, total: UInt64) {
        var status = MEMORYSTATUSEX()
        status.dwLength = DWORD(MemoryLayout<MEMORYSTATUSEX>.size)
        guard GlobalMemoryStatusEx(&status) else { return (0, ProcessInfo.processInfo.physicalMemory) }
        let total = status.ullTotalPhys
        let available = status.ullAvailPhys
        return (total >= available ? total - available : 0, total)
    }

    private static func number(_ time: FILETIME) -> UInt64 {
        UInt64(time.dwHighDateTime) << 32 | UInt64(time.dwLowDateTime)
    }
}
#endif
