import Foundation

enum TagLedger {
    /// A building claimed by 1 of `claimants` is a meaning of its own.
    /// - Returns: the code of claimed buildings, how many it draws, and how many were found.
    @discardableResult
    static func tally(
        _ evidence: Evidence,
        into report: inout RecoveryReport,
        claimedBy claimants: Set<String> = [],
        numbers: ObjectNumbers? = nil,
        stop: StopFlag = StopFlag()
    ) throws -> (code: String?, drawn: Int, buildings: Int) {
        let codes = Array(evidence.codes)
        let layer = ClaimedBuildings.code(in: codes, claimedBy: claimants, stop: stop)
        let order = ClaimedBuildings.order(claimants)
        let tallies = Lanes.map(codes.count, lanes: codes.count) { at in
            var counts: [String: Int] = [:]
            var extents: [String: Double] = [:]
            var ruled: [String: [RuledNumbers: Sighting]] = [:]
            var reached: [GroundKind: GroundCount] = [:]
            var ofRules: [Int: ZoomTally] = [:], ofPassed: [Int: ZoomTally] = [:]
            var ofRoads: [Int: Int] = [:]
            let code = codes[at].value
            var memo = numbers.map { NumberMemo($0, code.kind.onMap) }
            let draws = codes[at].key == layer.code
            var seen = 0
            for (id, tags) in code.sources {
                seen += 1
                if seen % RecoverPace.progressStride == 0, stop.isRaised { break }
                let claimed = draws && ClaimedBuildings.claimant(of: tags, among: order) != nil
                guard let tag = claimed ? StylePort.claimedBuilding : TagMeaning.of(tags) else {
                    continue
                }
                counts[tag, default: 0] += 1
                let sighting = code.sightings[id], extent = sighting?.extent
                extents[tag, default: 0] += extent ?? 0
                if !claimed, let read = memo?.of(tags, area: code.kind == .area ? extent : nil) {
                    let given = read.numbers ?? .none
                    let one = Sighting(count: 1, extent: extent ?? 0)
                    if read.numbers != nil { ruled[tag, default: [:]][given, default: Sighting()].add(one) }
                    if given.isCertain {
                        let zooms = sighting.map { evidence.levels.zooms(of: $0.levels) } ?? ZoomSet()
                        if let rule = read.rule {
                            ofRules[rule, default: ZoomTally()].see(at: zooms, extent: extent ?? 0)
                        }
                        for rule in read.passed {
                            ofPassed[rule, default: ZoomTally()].see(at: zooms, extent: extent ?? 0)
                        }
                    }
                    if given.isCertain, let road = read.road { ofRoads[road, default: 0] += 1 }
                    let isClose = sighting.map { evidence.levels.closest.contains($0.finest) }
                    // A number that has no more elements further out than close up would be on it there: it
                    // is that of a neighbour.
                    if isClose == false, code.elements >= code.furtherOut, code.elements > 0 { continue }
                    let kind = GroundKind(
                        tag: tag,
                        given: given,
                        rule: read.rule,
                        passed: read.passed,
                        isSquare: read.road != nil && GroundKind.isSquare(tags)
                    )
                    reached[kind, default: GroundCount()].see(one, isClose: isClose)
                }
            }
            return (counts, extents, ruled, reached, ofRules, ofRoads, ofPassed)
        }
        if stop.isRaised { throw CancellationError() }
        for (at, (key, _)) in codes.enumerated() {
            for (tag, count) in tallies[at].0 { report.codesByTag[tag, default: [:]][key] = count }
            for (tag, extent) in tallies[at].1 { report.extentByTag[tag, default: [:]][key] = extent }
            let code = codes[at].value
            for (rule, count) in tallies[at].4 {
                report.byRule[code.kind.onMap, default: [:]][rule, default: [:]][code.type] = count
            }
            for (rule, count) in tallies[at].6 {
                report.byPassedRule[code.kind.onMap, default: [:]][rule, default: [:]][code.type] = count
            }
            for (road, count) in tallies[at].5 { report.byRoad[road, default: [:]][code.type] = count }
            for (one, count) in tallies[at].3 {
                guard let held = report.ground[code.kind.onMap]?[one] else { continue }
                report.ground[code.kind.onMap]?[one] = held + count
            }
            for (tag, shares) in tallies[at].2 {
                for (given, seen) in shares {
                    report.byNumbers[tag, default: [:]][given, default: [:]][key] = seen
                }
            }
        }
        if layer.buildings > 0 { report.groundTags[StylePort.claimedBuilding] = layer.buildings }
        return layer
    }
}
