import Foundation

/// A second chance for points no extract matched: what stands at the same spot.
enum PointRescue {
    /// The rescue lattice: about 38 m, a step finer than the polygon one.
    static let shift: UInt64 = 4

    /// mkgmap plants a point for a tagged area at its label spot, so a shop drawn from its
    /// building has no node there. Taken only where the cell and its 8 neighbours say 1 thing.
    static func find(
        _ dump: ElementDump,
        matches: UnsafeMutableBufferPointer<UInt8>,
        index: GroundIndex,
        skipping rescued: Set<Int> = [],
        progress: RecoverProgress? = nil
    ) async -> [RescuedPoint] {
        var wanted: [Int] = []
        for at in 0..<dump.count
        where dump.elements[at].kind == .point
            && matches[at] == EvidenceMatch.unmatched.rawValue && !rescued.contains(at)
        {
            wanted.append(at)
        }
        guard !wanted.isEmpty else { return [] }
        progress?.count(0, of: wanted.count)
        // Rings only: a bus stop beside a road would teach the style that roads are bus stops.
        let lattice = CoarseLattice(index, shift: shift, ringsOnly: true)

        let cores = RecoverPace.cores
        let span = (wanted.count + cores - 1) / cores
        let all = wanted
        // Each core's part goes to its own slot: see `ExtractLocator.newestAnswering`.
        let parts = Locked([[RescuedPoint]?](repeating: nil, count: cores))
        await withTaskGroup(of: Void.self) { group in
            for core in 0..<cores {
                let from = core * span
                let upTo = min(all.count, from + span)
                guard from < upTo else { continue }
                group.addTask {
                    var rescued: [RescuedPoint] = []
                    var stepped = 0
                    for at in all[from..<upTo] {
                        stepped += 1
                        if stepped % RecoverPace.progressStride == 0 {
                            if Task.isCancelled { break }
                            progress?.advance(RecoverPace.progressStride)
                        }
                        let element = dump.elements[at]
                        guard let cell = dump.chain(at).first,
                            let (slot, tags) = place(
                                of: cell,
                                lattice: lattice,
                                index: index
                            )
                        else { continue }
                        rescued.append(
                            RescuedPoint(
                                at: at,
                                kind: element.kind,
                                type: element.type,
                                way: index.ways[Int(slot)].id,
                                tags: tags
                            )
                        )
                    }
                    let part = rescued
                    parts.withLock { $0[core] = part }
                }
            }
        }
        // In core order, which is the points' order.
        return parts.withLock { $0 }.compactMap { $0 }.flatMap { $0 }
    }

    /// Records rescues of points still unmatched; where several extracts gave one, the first.
    static func settle(
        _ rescues: [RescuedPoint],
        matches: UnsafeMutableBufferPointer<UInt8>,
        into evidence: inout Evidence
    ) {
        for rescue in rescues where matches[rescue.at] == EvidenceMatch.unmatched.rawValue {
            evidence.witness(kind: rescue.kind, type: rescue.type, way: rescue.way, tags: rescue.tags)
            matches[rescue.at] = EvidenceMatch.matched.rawValue
        }
    }

    private static func place(
        of cell: UInt64,
        lattice: CoarseLattice,
        index: GroundIndex
    ) -> (slot: Int32, tags: [String: String])? {
        let q = CoarseLattice.quantize(cell, shift: shift)
        let lat = Int32(bitPattern: UInt32(truncatingIfNeeded: q >> 32))
        let lon = Int32(bitPattern: UInt32(truncatingIfNeeded: q))
        var meaning: String?
        var winner: Int32 = -1
        for dy in -1...1 {
            for dx in -1...1 {
                let neighbour =
                    UInt64(UInt32(bitPattern: lat &+ Int32(dy))) << 32
                    | UInt64(UInt32(bitPattern: lon &+ Int32(dx)))
                for slot in lattice.byCell[neighbour] ?? [] {
                    let tags = index.tags(ofWay: slot)
                    guard let tag = TagMeaning.of(tags) else { continue }
                    if meaning == nil {
                        meaning = tag
                        winner = slot
                    } else if meaning != tag {
                        return nil
                    }
                }
            }
        }
        guard winner >= 0 else { return nil }
        return (winner, index.tags(ofWay: winner))
    }
}
