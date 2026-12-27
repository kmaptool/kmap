import Foundation

struct PortMapping {
    let rules: RuleSetIndex
    let theirTyp: TypSource?
    let ourCodes: [MapElementKind: [String: Set<Int>]]
    /// Meaning to the numbers that take it whole, per kind.
    let plainHomes: [MapElementKind: [String: Set<Int>]]
    let reach: [MapElementKind: [Int: ZoomReach]]
    let theirs: [MapElementKind: [String: [TheirRung]]]
    /// `theirs` of a tag, by the numbers that our rules give the objects.
    let shares: [MapElementKind: [String: [(ruled: RuledNumbers, rungs: [TheirRung])]]]
    let bonds: [MapElementKind: NumberBonds]
    let underlays: [MapElementKind: Underlays]
    let undrawn: [MapElementKind: UndrawnNumbers]
    /// All that each of their codes drew.
    let seen: [String: Sighting]
    let agreement: PortAgreement

    /// - Parameters:
    ///   - theirExtents: the length and the ground each of their codes draws of a meaning.
    ///   - byNumbers: what drew the objects of a meaning, by the numbers our rules give them.
    ///   - ground: how much of all objects their map draws, by the same numbers.
    init(
        codesByTag: [String: [String: Int]],
        theirExtents: [String: [String: Double]],
        rules: RuleSetIndex,
        theirZooms: [String: [Int: Int]] = [:],
        theirTyp: TypSource? = nil,
        byNumbers: [String: [RuledNumbers: [String: Sighting]]] = [:],
        ground: GroundCensus.Counts = [:]
    ) {
        self.rules = rules
        self.theirTyp = theirTyp
        ourCodes = OurNumbers.byMeaning(in: rules)
        plainHomes = OurNumbers.plainHomes(in: rules)
        reach = OurNumbers.reach(in: rules)
        let ladders = TheirLadders(theirZooms: theirZooms, theirTyp: theirTyp)
        theirs = ladders.byMeaning(codesByTag: codesByTag, extents: theirExtents, ourCodes: ourCodes)
        shares = Dictionary(
            uniqueKeysWithValues: MapElementKind.allCases.map { kind in
                let ofKind = byNumbers.mapValues { shares in
                    shares.map { (ruled: $0.key, rungs: ladders.rungs(of: $0.value, kind)) }
                        // In 1 order, so runs agree.
                        .sorted { $0.ruled.order.lexicographicallyPrecedes($1.ruled.order) }
                }
                return (kind, ofKind)
            }
        )
        bonds = shares.mapValues(NumberBonds.init)
        underlays = Dictionary(uniqueKeysWithValues: shares.map { ($0.key, Underlays($0.value, $0.key)) })
        undrawn = Dictionary(
            uniqueKeysWithValues: ground.map { [ourCodes, close = OurNumbers.close(in: rules)] kind, counts in
                (kind, UndrawnNumbers(counts, kind, codes: ourCodes[kind] ?? [:], close: close[kind] ?? []))
            }
        )
        var seen: [String: Sighting] = [:]
        for (tag, drawn) in codesByTag {
            for (key, count) in drawn {
                seen[key, default: Sighting()].add(Sighting(count: count, extent: theirExtents[tag]?[key] ?? 0))
            }
        }
        self.seen = seen
        agreement = PortAgreement(codesByTag: codesByTag, ourCodes: ourCodes)
    }

    /// Their code for each of ours with evidence, keeping the road hierarchy in the widths. Rungs
    /// pair by zoom, closest first.
    func ported() -> [PortedCode] {
        let offers = PortOffers(mapping: self).all()
        let won = PortClaims(mapping: self).claim(offers)
        let ported = PortLending(rules: rules).lent(won).values.flatMap(\.values).sorted {
            ($0.kind.rawValue, $0.ours) < ($1.kind.rawValue, $1.ours)
        }
        return RoadWidths.ordered(ported, ranks: LineDrawOrder.ranks(in: rules), theirs: theirTyp)
    }

    /// Whether this meaning is too little of what their number drew: a reserve lies on forest, and
    /// counting alone would paint reserves as woodland.
    func isStray(_ code: Int, _ kind: MapElementKind, _ count: Int) -> Bool {
        let total = seen[PortKeys.key(kind, code)]?.count ?? count
        return Double(count) < PortThresholds.strayShare * Double(max(total, 1))
    }
}
