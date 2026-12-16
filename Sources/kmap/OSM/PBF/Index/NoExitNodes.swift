import Foundation

/// The nodes of a block, and those of them the road repair does not join: gates, and dead ends
/// tagged `noexit=yes`.
struct NoExitNodes: OSMSink {
    private static let words: [(bytes: [UInt8], word: NoExitWord)] =
        [("noexit", .noExit), ("yes", .yes), ("barrier", .barrier)].map { (Array($0.utf8), $1) }
        + RepairPlanner.gateWords.map { (Array($0.utf8), .gate) }
    private static let longestWord = words.map(\.bytes.count).max() ?? 0

    let wantedParts: OSMParts = .nodes

    var nodes = BlockNodes()
    var noExit: [Int64] = []
    var gates: [Int64] = []
    /// By the index in the strings of the block.
    private var words: [NoExitWord] = []
    private var hasMarks = false

    mutating func begin(_ block: OSMBlock) {
        words = (0..<block.strings.count).map { at in
            guard let bytes = block.strings.bytes(at), bytes.count <= Self.longestWord else { return .other }
            return Self.words.first { $0.bytes.count == bytes.count && bytes.elementsEqual($0.bytes) }?.word ?? .other
        }
        hasMarks = words.contains(.noExit) || words.contains(.gate)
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
        var isDeadEnd = false, isGate = false
        for at in stride(from: tags.startIndex, to: tags.endIndex - 1, by: 2) {
            switch (word(tags[at]), word(tags[at + 1])) {
            case (.noExit, .yes): isDeadEnd = true
            case (.barrier, .gate): isGate = true
            default: break
            }
        }
        if isDeadEnd { noExit.append(id) }
        if isGate { gates.append(id) }
    }

    mutating func clear() {
        nodes.clear()
        noExit.removeAll(keepingCapacity: true)
        gates.removeAll(keepingCapacity: true)
    }

    private func word(_ index: Int32) -> NoExitWord {
        words.indices.contains(Int(index)) ? words[Int(index)] : .other
    }
}
