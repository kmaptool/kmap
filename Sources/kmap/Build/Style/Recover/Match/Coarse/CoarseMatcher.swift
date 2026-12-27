import Foundation

/// Witnesses from the zoomed-out levels, for what never reaches the detailed one: their corners go
/// onto a ~76 m lattice and meet the ground's ways there. 2 meanings standing is none.
enum CoarseMatcher {
    /// The least corners a candidate must hold, and the fraction of them on a large element.
    static let fewestShared = 6
    static let cornerShare = 3

    static func match(_ dump: ElementDump, index: GroundIndex, into evidence: inout Evidence) async {
        let answered = UnsafeMutableBufferPointer<Bool>.allocate(capacity: dump.count)
        answered.initialize(repeating: false)
        defer { answered.deallocate() }
        await match(dump, index: index, answered: answered, into: &evidence)
    }

    /// Over several extracts in turn: `answered` marks what an earlier one witnessed. Lattices are
    /// built once and read by every core; each core's witnesses are merged in core order.
    static func match(
        _ dump: ElementDump,
        index: GroundIndex,
        answered: UnsafeMutableBufferPointer<Bool>,
        into evidence: inout Evidence
    ) async {
        guard !dump.elements.isEmpty else { return }
        let lattice = CoarseLattice(index)
        var shifts = Set<Int>()
        for at in 0..<dump.count where dump.elements[at].kind == .point && !answered[at] {
            if let resolution = dump.resolution(at) { shifts.insert(GarminGrid.fullResolution - resolution) }
        }
        let points = Dictionary(uniqueKeysWithValues: shifts.map { ($0, NodeLattice(index, shift: $0)) })
        let cores = RecoverPace.cores
        let span = (dump.count + cores - 1) / cores
        // Each core's part goes to its own slot, not back through the group: see
        // `ExtractLocator.newestAnswering`.
        let parts = Locked([Evidence?](repeating: nil, count: cores))
        // Each core marks only its own span: nothing is shared.
        nonisolated(unsafe) let answered = answered
        await withTaskGroup(of: Void.self) { group in
            for core in 0..<cores {
                let from = core * span
                let upTo = min(dump.count, from + span)
                guard from < upTo else { continue }
                group.addTask {
                    var mine = Evidence()
                    var scratch = CoarseScratch()
                    for at in from..<upTo where !answered[at] {
                        // Left part-done: the caller checks cancellation and throws.
                        if at % RecoverPace.progressStride == 0, Task.isCancelled { break }
                        if identify(
                            at,
                            in: dump,
                            index: index,
                            lattice: lattice,
                            points: points,
                            scratch: &scratch,
                            into: &mine
                        ) {
                            answered[at] = true
                        }
                    }
                    let part = mine
                    parts.withLock { $0[core] = part }
                }
            }
        }
        for part in parts.withLock({ $0 }) { if let part { evidence.merge(part) } }
    }

    private static func identify(
        _ at: Int,
        in dump: ElementDump,
        index: GroundIndex,
        lattice: CoarseLattice,
        points: [Int: NodeLattice],
        scratch: inout CoarseScratch,
        into evidence: inout Evidence
    ) -> Bool {
        let element = dump.elements[at]
        if element.kind == .point {
            // A point sits on its level's lattice: the nodes in its cell name it when they mean 1
            // thing.
            guard let resolution = dump.resolution(at),
                let cell = dump.chain(at).first
            else { return false }
            let shift = GarminGrid.fullResolution - resolution
            guard let slots = points[shift]?.byCell[cell], !slots.isEmpty else { return false }
            var meaning: String?
            var winner: Int32 = -1
            for slot in slots {
                guard let tag = TagMeaning.of(index.nodes[Int(slot)].tags)
                else { continue }
                if meaning == nil { meaning = tag; winner = slot } else if meaning != tag { winner = -1; break }
            }
            guard winner >= 0 else { return false }
            let node = index.nodes[Int(winner)]
            evidence.see(.point, element.type, node.id, node.tags, SourceSighting(resolution: resolution))
            return true
        }
        scratch.seen.removeAll(keepingCapacity: true)
        scratch.corners.removeAll(keepingCapacity: true)
        for cell in dump.chain(at) {
            let q = CoarseLattice.quantize(cell)
            if scratch.seen.insert(q).inserted { scratch.corners.append(q) }
        }
        let corners = scratch.corners
        guard corners.count >= fewestShared else { return false }

        scratch.held.removeAll(keepingCapacity: true)
        for corner in corners {
            for slot in lattice.byCell[corner] ?? [] { scratch.held[slot, default: 0] += 1 }
        }
        let held = scratch.held
        let wanted = max(fewestShared, corners.count / cornerShare)
        // A fill covers ground, so everything under it must agree. A zoomed-out line brushes past
        // dozens of ways, so the way sharing most of its length wins by a clear margin.
        var winner: Int32 = -1
        if element.kind == .area {
            // Sorted: which agreeing way is recorded decides an id in the ledger, and dictionary
            // order differs per run.
            let ranked = held.sorted { ($0.value, $0.key) > ($1.value, $1.key) }
                .filter { $0.value >= wanted && isInner(corners, of: index.ways[Int($0.key)]) }
            // Holes last: a fill cut around a lake traces the lake's ring too.
            if let one = unanimous(ranked, in: index) {
                winner = one
            } else if let one = unanimous(
                ranked.filter { !index.isInner($0.key) },
                in: index
            ) {
                winner = one
            }
            guard winner >= 0, !index.isTwofold(winner) else { return false }
        } else {
            var best = (slot: Int32(-1), count: 0, tag: "")
            var runnerUp = 0
            for (slot, count) in held.sorted(by: {
                ($0.value, $0.key)
                    > ($1.value, $1.key)
            }) {
                let tags = index.tags(ofWay: slot)
                guard let tag = TagMeaning.of(tags) else { continue }
                if best.slot < 0 {
                    best = (slot, count, tag)
                } else if tag != best.tag {
                    runnerUp = count
                    break
                }
            }
            guard best.slot >= 0, best.count >= wanted,
                best.count >= runnerUp * 2
            else { return false }
            winner = best.slot
        }
        evidence.see(
            element.kind,
            element.type,
            index.ways[Int(winner)].id,
            index.tags(ofWay: winner),
            dump.resolution(at).map { SourceSighting(resolution: $0, extent: element.extent(of: dump.chain(at))) }
        )
        return true
    }

    private static func isInner(_ corners: [UInt64], of way: IndexedWay) -> Bool {
        // The frame may cut a closed way open.
        guard way.isClosed, way.cells.first == way.cells.last else { return way.boundsArea }
        let ring = way.cells.map { CoarseLattice.quantize($0) }
        return RingSide.isInner(corners, of: ring, RingSide.turn(of: corners, along: ring))
    }

    private static func unanimous(
        _ ranked: [(key: Int32, value: Int)],
        in index: GroundIndex
    ) -> Int32? {
        var meaning: String?
        var winner: Int32 = -1
        for (slot, _) in ranked {
            guard let tag = TagMeaning.of(index.tags(ofWay: slot)) else { continue }
            if meaning == nil {
                meaning = tag
                winner = slot
            } else if meaning != tag {
                return nil
            }
        }
        return winner >= 0 ? winner : nil
    }
}
