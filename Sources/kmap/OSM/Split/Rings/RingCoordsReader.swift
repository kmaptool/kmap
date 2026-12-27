import Foundation

struct RingCoordsReader {
    let inputs: SplitInputs
    let log: (String) -> Void

    /// `ids` are sorted and unique. Where files overlap, the earlier stands.
    func read(_ ids: [Int64], report: ProgressReport = .silent) throws -> RingCoords {
        let coords = RingCoords(ids: ids)
        guard !ids.isEmpty else { return coords }
        let wanted = WantedIDs(sorted: ids)
        for file in inputs.indices {
            _ = try inputs.reader(file, reporting: report).readConcurrently {
                RingNodeScan(wanted: wanted, coords: coords, file: file)
            }
            if coords.takeConflict() { try readInOrder(file, wanted: wanted, into: coords) }
        }
        return coords
    }

    /// So that the result does not depend on which reader came first.
    private func readInOrder(_ file: Int, wanted: WantedIDs, into coords: RingCoords) throws {
        log("\(inputs.urls[file].lastPathComponent) holds a node at 2 places, reading it again in order")
        coords.forget(file: file)
        let lastStands = inputs.lastStands
        try inputs.reader(file).readInOrder(make: { OrderedRingNodeScan(wanted: wanted) }) { scan in
            for (rank, point) in scan.found {
                coords.settle(point, at: rank, file: file, lastStands: lastStands)
            }
            scan.clear()
        }
    }
}
