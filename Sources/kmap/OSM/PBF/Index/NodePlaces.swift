import Foundation

struct NodePlaces {
    /// The fences of any file fit the cache.
    private static let fenceStride = 4096
    private static let idsPerLane = 1 << 14

    private let wanted: [Int64]
    private let fences: IDFences
    private(set) var lat: [Double]
    private(set) var lon: [Double]
    private(set) var known: [Bool]
    /// The position in `wanted` while the file is read.
    private var at = 0
    private var lastID = Int64.min

    init(wanted: [Int64]) {
        precondition(zip(wanted, wanted.dropFirst()).allSatisfy { $0 < $1 }, "wanted ids must ascend, each once")
        self.wanted = wanted
        lat = [Double](repeating: 0, count: wanted.count)
        lon = [Double](repeating: 0, count: wanted.count)
        known = [Bool](repeating: false, count: wanted.count)

        fences = IDFences(over: wanted, stride: Self.fenceStride)
    }

    mutating func take(_ block: BlockNodes) {
        for i in 0..<block.ids.count {
            let id = block.ids[i]
            // In a file with unsorted ids.
            if id < lastID {
                at = wanted.withUnsafeBufferPointer { IDSearch.lowerBound(of: id, in: $0, within: 0..<$0.count) }
            }
            lastID = id
            while at < wanted.count, wanted[at] < id { at += 1 }
            guard at < wanted.count, wanted[at] == id else { continue }
            lat[at] = block.lat[i]
            lon[at] = block.lon[i]
            // A road to a node off the earth would be endless. Tiles of kmap go past 180 deg.
            known[at] = abs(lat[at]) <= 90 && abs(lon[at]) <= 360
            at += 1
        }
    }

    func index(of id: Int64) -> Int? {
        wanted.withUnsafeBufferPointer { ids in
            fences.window(of: id, among: ids.count).flatMap { IDSearch.index(of: id, in: ids, within: $0) }
        }
    }

    /// The index of each id in `lat` and `lon`, or -1.
    func slots(of ids: UnsafeBufferPointer<Int64>, into out: UnsafeMutablePointer<Int64>) {
        wanted.withUnsafeBufferPointer { wanted in
            known.withUnsafeBufferPointer { known in
                // The stretches of `out` do not overlap.
                nonisolated(unsafe) let wanted = wanted, known = known, ids = ids, out = out
                let perLane = Self.idsPerLane
                DispatchQueue.concurrentPerform(iterations: (ids.count + perLane - 1) / perLane) { lane in
                    let range = lane * perLane..<min(ids.count, (lane + 1) * perLane)
                    fences.find(UnsafeBufferPointer(rebasing: ids[range]), in: wanted, into: out + range.lowerBound)
                    for i in range where out[i] >= 0 && !known[Int(out[i])] { out[i] = -1 }
                }
            }
        }
    }

    func place(of id: Int64) -> (lat: Double, lon: Double)? {
        guard let at = index(of: id), known[at] else { return nil }
        return (lat[at], lon[at])
    }
}
