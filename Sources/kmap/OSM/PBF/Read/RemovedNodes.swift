import Foundation

/// Finds a file with `LocationsOnWays` whose untagged nodes are removed.
struct RemovedNodes {
    let blobs: [UnsafeRawBufferPointer]
    let checkStop: () throws -> Void

    /// Whether the ways lack nodes and have no untagged ones but members of relations, which may
    /// be kept. A cut lacks nodes too, but has untagged ones. The first block with ways is enough.
    func areFound() throws -> Bool {
        let wanted = Set(try firstWays().joined())
        guard !wanted.isEmpty else { return false }
        var missing = wanted
        var untagged = Set<Int64>(), members = Set<Int64>()
        let ring = BlockRing { WayNodeTraces(wanted: wanted) }
        try ring.decode(blobs, notes: nil) { block in
            try checkStop()
            missing.subtract(block.tagged)
            missing.subtract(block.untagged)
            untagged.formUnion(block.untagged)
            members.formUnion(block.members)
            block.clear()
        }
        return !missing.isEmpty && untagged.isSubset(of: members)
    }

    private func firstWays() throws -> [[Int64]] {
        let width = Machine.readers
        var batch = InflatedBatch(width: width)
        var buffers = DecodeBuffers()
        var found = WayRefs()
        for first in stride(from: 0, to: blobs.count, by: width) {
            try checkStop()
            let range = first..<min(first + width, blobs.count)
            try batch.inflate(blobs[range])
            for i in range {
                _ = try batch.decode(i - first, into: &found, buffers: &buffers)
                if !found.ways.isEmpty { return found.ways }
            }
        }
        return []
    }
}
