@testable import kmap

struct ElementSequence: OSMSink {
    var seen: [(kind: Character, id: Int64)] = []

    var nodesPrecedeWays: Bool {
        guard let firstWay = seen.firstIndex(where: { $0.kind == "w" }) else { return true }
        return !seen[firstWay...].contains { $0.kind == "n" }
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        seen.append(("n", id))
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        seen.append(("w", id))
    }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        seen.append(("r", id))
    }
}
