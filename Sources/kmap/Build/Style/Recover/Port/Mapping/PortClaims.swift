import Foundation

struct PortClaims {
    let mapping: PortMapping

    /// 2 meanings on 1 number of ours: their namesake code meaning the same wins unless a
    /// believable picture has more at stake; then the fill covering more ground, else the picture
    /// seen more.
    func claim(_ offers: [MapElementKind: [Int: [Int: PortOffer]]]) -> [MapElementKind: [Int: PortedCode]] {
        var claimed: [MapElementKind: [Int: PortedCode]] = [:]
        for (kind, byOurs) in offers {
            for (ours, byTheirs) in byOurs {
                // Their code equals our number for 1 picture at most.
                let namesake = byTheirs[ours].flatMap {
                    mapping.agreement.holds(theirs: ours, ours: ours, kind: kind) ? $0 : nil
                }
                // A government office seen 90 times has no other number; a town hall seen 4 times
                // does not keep it for bearing our number.
                func outweighs(_ theirs: Int, _ offer: PortOffer) -> Bool {
                    guard let namesake, theirs != ours, !mapping.isStray(theirs, kind, offer.witnesses) else {
                        return false
                    }
                    return atStake(offer, kind, on: ours) > namesake.weight
                }
                let overruled = byTheirs.contains { outweighs($0.key, $0.value) }
                func rank(_ theirs: Int, _ offer: PortOffer) -> Int {
                    if namesake != nil, theirs == ours, !overruled { return 2 }
                    return outweighs(theirs, offer) ? 1 : 0
                }
                let ranked = byTheirs.sorted { a, b in
                    let x = (rank(a.key, a.value), mapping.isStray(a.key, kind, a.value.witnesses) ? 0 : 1)
                    let y = (rank(b.key, b.value), mapping.isStray(b.key, kind, b.value.witnesses) ? 0 : 1)
                    return (x.0, x.1, a.value.weight, b.key) > (y.0, y.1, b.value.weight, a.key)
                }
                guard let (code, winner) = ranked.first else { continue }
                let rivals = ranked.dropFirst().flatMap { other in
                    other.value.meanings.map {
                        PortRival(theirs: other.key, meaning: $0.tag, witnesses: $0.count)
                    }
                }
                claimed[kind, default: [:]][ours] = PortedCode(
                    ours: ours,
                    theirs: code,
                    kind: kind,
                    meaning: winner.meaning,
                    witnesses: winner.witnesses,
                    width: winner.width,
                    weight: winner.weight,
                    rivals: rivals
                )
            }
        }
        return claimed
    }

    /// What a picture loses with a number: the weight of its meanings no other number of ours
    /// takes whole.
    private func atStake(_ offer: PortOffer, _ kind: MapElementKind, on ours: Int) -> Double {
        offer.meanings.filter { (mapping.plainHomes[kind]?[$0.tag] ?? []).subtracting([ours]).isEmpty }
            .reduce(0) { $0 + $1.weight }
    }
}
