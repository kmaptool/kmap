import Foundation

struct PortMapping {
    let rules: RuleSetIndex
    let theirTyp: TypSource?
    let ourCodes: [MapElementKind: [String: Set<Int>]]
    /// Meaning to the numbers that take it whole, per kind.
    let plainHomes: [MapElementKind: [String: Set<Int>]]
    let ourFinest: [MapElementKind: [Int: Int]]
    let theirs: [MapElementKind: [String: [TheirRung]]]
    let seen: [String: Int]
    let agreement: PortAgreement

    /// `theirAreas` is the ground each meaning covers under each of their codes: a number shared
    /// by 2 meanings wears the one covering more.
    init(
        codesByTag: [String: [String: Int]],
        rules: RuleSetIndex,
        theirZooms: [String: [Int: Int]] = [:],
        theirTyp: TypSource? = nil,
        theirAreas: [String: [String: Double]] = [:]
    ) {
        self.rules = rules
        self.theirTyp = theirTyp
        ourCodes = OurNumbers.byMeaning(in: rules)
        plainHomes = OurNumbers.plainHomes(in: rules)
        ourFinest = OurNumbers.reach(in: rules)
        theirs = TheirLadders.of(
            codesByTag: codesByTag,
            ourCodes: ourCodes,
            theirZooms: theirZooms,
            theirTyp: theirTyp,
            theirAreas: theirAreas
        )
        var seen: [String: Int] = [:]
        for drawn in codesByTag.values {
            for (key, count) in drawn { seen[key, default: 0] += count }
        }
        self.seen = seen
        agreement = PortAgreement(codesByTag: codesByTag, ourCodes: ourCodes)
    }

    /// Their code for each of ours the evidence speaks for, keeping the road hierarchy in the
    /// widths. Rungs pair by zoom, closest first.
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
        let total = seen[PortKeys.key(kind, code)] ?? count
        return Double(count) < PortThresholds.strayShare * Double(max(total, 1))
    }
}
