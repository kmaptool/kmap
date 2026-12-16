import Foundation

/// What a block has of the nodes of some ways.
struct WayNodeTraces: OSMSink {
    let wanted: Set<Int64>

    var tagged: [Int64] = []
    var untagged: [Int64] = []
    /// Those that are members of relations.
    var members: [Int64] = []

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        guard wanted.contains(id) else { return }
        if tags.isEmpty { untagged.append(id) } else { tagged.append(id) }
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
        for (kind, member) in zip(memberKinds, memberIDs)
        where kind == OSMMemberKind.node.rawValue && wanted.contains(member) {
            members.append(member)
        }
    }

    mutating func clear() {
        tagged.removeAll(keepingCapacity: true)
        untagged.removeAll(keepingCapacity: true)
        members.removeAll(keepingCapacity: true)
    }
}
