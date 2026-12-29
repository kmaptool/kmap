import Foundation

/// The limit on open files of this process.
enum OpenFiles {
    /// Raises the limit to `count` where the system allows. The default in a macOS terminal is 256,
    /// and a split has a file open per tile. Windows has no such limit.
    static func allow(_ count: Int) {
        #if !os(Windows)
        #if os(Linux)
        let resource = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
        #else
        let resource = RLIMIT_NOFILE
        #endif
        var limit = rlimit()
        guard getrlimit(resource, &limit) == 0, limit.rlim_cur < rlim_t(count) else { return }
        limit.rlim_cur = min(rlim_t(count), most(of: limit))
        _ = setrlimit(resource, &limit)
        #endif
    }

    #if !os(Windows)
    private static func most(of limit: rlimit) -> rlim_t {
        #if canImport(Darwin)
        // Darwin refuses a soft limit over its maximum for a process.
        var perProcess: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.maxfilesperproc", &perProcess, &size, nil, 0) == 0, perProcess > 0 {
            return min(limit.rlim_max, rlim_t(perProcess))
        }
        #endif
        return limit.rlim_max
    }
    #endif
}
