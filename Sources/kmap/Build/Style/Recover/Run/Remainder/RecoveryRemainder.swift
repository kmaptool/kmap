import Foundation

/// What a run left unsettled: the codes seen too little, never, or with disagreeing witnesses,
/// what it saw of each, and where the rest of the map draws them.
struct RecoveryRemainder {
    /// The map's codes in all: those met on the ground and those drawn only off it.
    var codes = 0
    var tooFew = 0
    /// Never identified: met with nothing matching, or drawn only off the ground and not a code a
    /// build draws already.
    var never = 0
    var mixed = 0
    /// What the ground showed of each unsettled code, by `Evidence.slot`.
    var seen: [Int: RemainderSighting] = [:]
    var drawn: [SubdivisionTally] = []

    var unsettled: Int { tooFew + never + mixed }

    static func read(
        of img: URL,
        off grounds: [ImgGround],
        outcomes: [String: CodeOutcome],
        rules: DefaultRuleBook,
        stop: StopFlag
    ) throws -> RecoveryRemainder {
        var out = RecoveryRemainder()
        for outcome in outcomes.values {
            switch outcome.status {
            case .singleWitness: out.tooFew += 1
            case .noEvidence: out.never += 1
            case .mixed: out.mixed += 1
            default: continue
            }
            out.seen[Evidence.slot(outcome.kind, outcome.type)] = RemainderSighting(
                elements: outcome.elements,
                sources: outcome.witnesses,
                meant: outcome.meant,
                mixed: outcome.status == .mixed
            )
        }
        let census = try OffGroundCensus(img: img, grounds: grounds, stop: stop).tallies()
        var offGround: Set<Int> = []
        for tally in census {
            for slot in tally.codes.keys { offGround.insert(slot) }
        }
        for slot in offGround {
            guard let code = Evidence.code(ofSlot: slot) else { continue }
            let key = Evidence.key(code.kind, code.type)
            if outcomes[key] != nil { continue }
            out.codes += 1
            // As on the ground: a code a build draws already has nothing to learn.
            if !StyleRecovery.generated.contains(key.uppercased()), !rules.alreadyEmits(code.type, kind: code.kind) {
                out.never += 1
                out.seen[slot] = RemainderSighting()
            }
        }
        out.codes += outcomes.count
        out.drawn = census.compactMap { tally in
            let kept = tally.codes.filter { out.seen[$0.key] != nil }
            return kept.isEmpty ? nil : SubdivisionTally(box: tally.box, codes: kept)
        }
        return out
    }

    func isWorth(_ codes: Int) -> Bool { codes >= StyleRecovery.worthARegion }

    func bestRegion(among candidates: Set<String>, owners: [Region]) -> (region: Region, codes: Int)? {
        var held: [Int: [Int: Int]] = [:]
        for tally in drawn {
            // The middle of a box across 180 deg may lie past it.
            let lat = (tally.box.minLat + tally.box.maxLat) / 2, past = (tally.box.minLon + tally.box.maxLon) / 2
            let lon = past > 180 ? past - 360 : past < -180 ? past + 360 : past
            guard
                let owner = owners.firstIndex(where: {
                    $0.bbox.contains(lat: lat, lon: lon) && $0.holds(lat: lat, lon: lon)
                }), candidates.contains(owners[owner].id)
            else { continue }
            for (slot, count) in tally.codes { held[owner, default: [:]][slot, default: 0] += count }
        }
        let ranked = held.compactMap { owner, counts -> (region: Region, codes: Int, elements: Int)? in
            let may = counts.filter { seen[$0.key]?.maySettle(drawn: $0.value) ?? false }
            return may.isEmpty ? nil : (owners[owner], may.count, may.values.reduce(0, +))
        }
        let best = ranked.max {
            ($0.codes, $0.elements, $1.region.id) < ($1.codes, $1.elements, $0.region.id)
        }
        return best.map { ($0.region, $0.codes) }
    }
}
