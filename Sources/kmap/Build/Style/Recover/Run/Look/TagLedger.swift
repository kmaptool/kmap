import Foundation

enum TagLedger {
    /// A building claimed by 1 of `claimants` is a meaning of its own.
    /// - Returns: the code of claimed buildings, how many it draws, and how many were found.
    @discardableResult
    static func tally(
        _ evidence: Evidence,
        into report: inout RecoveryReport,
        claimedBy claimants: Set<String> = [],
        stop: StopFlag = StopFlag()
    ) throws -> (code: String?, drawn: Int, buildings: Int) {
        // Areas are half-integers far below 2^53: their sums are exact in any order.
        let codes = Array(evidence.codes)
        let layer = ClaimedBuildings.code(in: codes, claimedBy: claimants, stop: stop)
        let order = ClaimedBuildings.order(claimants)
        let tallies = Lanes.map(codes.count, lanes: codes.count) { at in
            var counts: [String: Int] = [:]
            var areas: [String: Double] = [:]
            let code = codes[at].value
            let draws = codes[at].key == layer.code
            var read = 0
            for (id, tags) in code.sources {
                read += 1
                if read % RecoverPace.progressStride == 0, stop.isRaised { break }
                let claimed = draws && ClaimedBuildings.claimant(of: tags, among: order) != nil
                guard let tag = claimed ? StylePort.claimedBuilding : TagMeaning.of(tags) else {
                    continue
                }
                counts[tag, default: 0] += 1
                if let area = code.extent[id] { areas[tag, default: 0] += area }
            }
            return (counts, areas)
        }
        if stop.isRaised { throw CancellationError() }
        for (at, (key, _)) in codes.enumerated() {
            for (tag, count) in tallies[at].0 { report.codesByTag[tag, default: [:]][key] = count }
            for (tag, area) in tallies[at].1 { report.areaByTag[tag, default: [:]][key] = area }
        }
        if layer.buildings > 0 { report.groundTags[StylePort.claimedBuilding] = layer.buildings }
        return layer
    }
}
