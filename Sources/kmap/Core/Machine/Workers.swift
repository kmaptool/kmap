/// How many workers a job is given.
enum Workers {
    /// The tile for which mkgmap needs 1 GB per job.
    private static let referenceNodesPerTile = 1_200_000

    /// For decoding: a file does not feed more than 16.
    static var forReading: Int { min(Machine.cores, 16) }

    /// Beside a reader and a writer, which take a core each, or 1 for both on a small machine.
    static var besideIO: Int { max(1, Machine.cores - (Machine.cores > 4 ? 2 : 1)) }

    /// As many of `wanted` as the memory of a stage allows, at least 1.
    static func fitting(
        _ wanted: Int,
        holdingEach gigabytes: Double,
        memoryGB: Int = MachineMemory.gigabytes
    ) -> Int {
        guard gigabytes > 0 else { return max(1, wanted) }
        // Compared before the conversion, as the memory in the settings may be any number.
        return max(1, Int(min(Double(wanted), Double(memoryGB) * MachineMemory.shareForStage / gigabytes)))
    }

    /// Jobs of mkgmap: by the tiles, the cores and the heap, which they share.
    static func compileJobs(tiles: Int, heapGB: Int, nodesPerTile: Int) -> Int {
        let perJobGB = max(1.0, Double(nodesPerTile) / Double(referenceNodesPerTile))
        let byHeap = (Double(max(1, heapGB)) - 1) / perJobGB
        return max(1, Int(min(Double(min(tiles, Machine.cores)), byHeap)))
    }
}
