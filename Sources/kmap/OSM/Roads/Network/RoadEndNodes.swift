import Foundation

/// The nodes of a block, and the marks on them that the road repair goes by.
struct RoadEndNodes: OSMSink {
    private static let words = KnownWords<RoadEndWord>(
        [("noexit", .noExit), ("yes", .yes), ("barrier", .barrier)] + ObstacleKind.gates.map { ($0, .gate) }
    )

    let wantedParts: OSMParts = .nodes

    var nodes = BlockNodes()
    var noExit: [Int64] = []
    var gates: [Int64] = []
    /// With the gates.
    var barriers: [Int64] = []
    private var words = BlockWords<RoadEndWord>()
    private var hasMarks = false

    mutating func begin(_ block: OSMBlock) {
        words = BlockWords(Self.words, in: block.strings)
        hasMarks = words.contains(.noExit) || words.contains(.barrier)
    }

    mutating func node(
        id: Int64,
        lat latitude: Double,
        lon longitude: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        nodes.node(id: id, lat: latitude, lon: longitude, tags: tags, block: block)
        guard hasMarks, !tags.isEmpty else { return }
        var isDeadEnd = false, isGate = false, isBarrier = false
        for at in stride(from: tags.startIndex, to: tags.endIndex - 1, by: 2) {
            let value = words[tags[at + 1]]
            switch words[tags[at]] {
            case .noExit: isDeadEnd = isDeadEnd || value == .yes
            case .barrier:
                isBarrier = true
                isGate = isGate || value == .gate
            default: break
            }
        }
        if isDeadEnd { noExit.append(id) }
        if isGate { gates.append(id) }
        if isBarrier { barriers.append(id) }
    }

    mutating func clear() {
        nodes.clear()
        noExit.removeAll(keepingCapacity: true)
        gates.removeAll(keepingCapacity: true)
        barriers.removeAll(keepingCapacity: true)
    }
}
