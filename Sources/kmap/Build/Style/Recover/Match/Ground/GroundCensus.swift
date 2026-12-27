/// Which objects of the ground the map draws close up, by the numbers our rules give them. What it
/// leaves out shows only here: evidence is of what it draws.
struct GroundCensus {
    typealias Counts = [MapElementKind: [GroundKind: GroundCount]]

    private let numbers: ObjectNumbers
    /// When the map was made, in seconds since 1970. What was edited later is no evidence of it.
    private let made: Int64?
    private let drawn: [ElementKind: DrawnCells]
    private let covered: CoveredGround

    init(_ dump: ElementDump, _ numbers: ObjectNumbers, covered: CoveredGround, made: Int64? = nil) {
        self.numbers = numbers
        self.covered = covered
        self.made = made
        let kinds = ElementKind.allCases
        drawn = Dictionary(uniqueKeysWithValues: zip(kinds, Lanes.map(kinds.count) { DrawnCells(dump, kinds[$0]) }))
    }

    static func isOnTheMap(_ edited: Int64?, made: Int64?) -> Bool {
        guard let made, let edited else { return true }
        return edited <= made
    }

    /// - Parameters:
    ///   - ways: their meanings by slot, nil for one without and one of an earlier extract. `nodes` alike.
    ///   - filledHoles: `Evidence.filledHoles`.
    func counts(
        _ index: GroundIndex,
        ways: [String?],
        nodes: [String?],
        filledHoles: Set<Int64>,
        stop: StopFlag
    ) -> Counts {
        var counts: Counts = [:]
        for (kind, drawn) in drawn where !stop.isRaised {
            let size = kind == .point ? index.nodes.count : index.ways.count
            counts[kind.onMap] = KindCensus(
                kind: kind,
                numbers: numbers,
                drawn: drawn,
                covered: covered,
                size: size,
                stop: stop
            ) { slot in
                guard kind != .point else {
                    let node = index.nodes[slot]
                    return (node.tags, [node.cell], isOnTheMap(node.edited) ? nodes[slot] : nil, nil)
                }
                let way = index.ways[slot]
                guard kind == .line || way.boundsArea else { return nil }
                // Of an edge that 2 areas share nothing tells which of them is drawn.
                let isTelling = kind == .line || !way.isTwofold
                let isFilled = kind == .area && way.isInner ? filledHoles.contains(way.id) : nil
                return (way.tags, way.cells, isTelling && isOnTheMap(way.edited) ? ways[slot] : nil, isFilled)
            }
            .counts()
        }
        return counts
    }

    private func isOnTheMap(_ edited: Int64?) -> Bool { Self.isOnTheMap(edited, made: made) }
}
