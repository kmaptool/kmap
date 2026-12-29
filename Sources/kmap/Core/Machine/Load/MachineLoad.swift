import Foundation

/// The load of the whole computer, as most of a build runs in child processes.
struct MachineLoad {
    #if canImport(Darwin)
    private typealias Counters = DarwinCounters
    #elseif os(Windows)
    private typealias Counters = WindowsCounters
    #else
    private typealias Counters = LinuxCounters
    #endif

    /// 0...1 since the previous reading. Nil for the first.
    var cpu: Double?
    /// In bytes.
    var usedMemory: UInt64
    var totalMemory: UInt64

    var memoryFraction: Double { totalMemory > 0 ? Double(usedMemory) / Double(totalMemory) : 0 }

    /// - Parameter previous: the ticks of the last call, nil for the first.
    static func read(since previous: CPUTicks?) -> (load: MachineLoad, ticks: CPUTicks?) {
        let ticks = Counters.ticks()
        let memory = Counters.memory()
        // Also by the first call, as the next is counted from it.
        let utility = Counters.utility()
        let cpu = previous.flatMap { was in utility ?? ticks.flatMap { $0.busyShare(since: was) } }
        return (MachineLoad(cpu: cpu, usedMemory: memory.used, totalMemory: memory.total), ticks)
    }
}
