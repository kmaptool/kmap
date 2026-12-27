import Foundation

/// The closed ways of water and the wanted members of multipolygons, of a block or of the whole
/// file.
struct WaterWays: OSMSink {
    let wantedParts: OSMParts = .ways
    /// Sorted.
    let members: [Int64]

    var ids: [Int64] = []
    /// Whether a way is water by its own tags.
    var isPond: [Bool] = []
    /// Way `i` has the nodes `refs[starts[i]..<starts[i + 1]]`.
    var starts: [Int32] = [0]
    var refs: [Int64] = []
    private var keys = BlockWords<WaterKey>()

    init(members: [Int64]) { self.members = members }

    mutating func begin(_ block: OSMBlock) { keys = BlockWords(WaterTags.keys, in: block.strings) }

    mutating func way(
        id: Int64,
        refs list: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let isClosed = list.count >= RingAssembly.fewestNodes && list.first == list.last
        let isWater =
            isClosed
            && zip(keys, values).contains { key, value in
                self.keys[key].map { WaterTags.areWater($0, value: block.text(Int(value))) } ?? false
            }
        guard isWater || IDSearch.holds(id, in: members) else { return }
        ids.append(id)
        isPond.append(isWater)
        refs.append(contentsOf: list)
        starts.append(Int32(refs.count))
    }

    mutating func absorb(_ part: WaterWays) {
        ids.append(contentsOf: part.ids)
        isPond.append(contentsOf: part.isPond)
        let base = Int32(refs.count)
        refs.append(contentsOf: part.refs)
        for start in part.starts.dropFirst() { starts.append(base + start) }
    }

    func nodes(of way: Int) -> [Int64] { Array(refs[Int(starts[way])..<Int(starts[way + 1])]) }
}
