import Foundation

/// A building another rule claims, as their map draws it: their code drawing most such buildings
/// is the building's picture.
enum ClaimedBuildings {
    /// The keys claiming a building, in source reading order: the meaning keys as `TagMeaning.of`
    /// reads them, then the rest by name.
    static func order(_ keys: Set<String>) -> [String] {
        TagMeaning.keys.filter(keys.contains) + keys.subtracting(TagMeaning.meaningful).sorted()
    }

    static func claimant(of tags: [String: String], among order: [String]) -> String? {
        guard let building = tags[TagMeaning.buildingKey], !building.isEmpty,
            building != TagMeaning.noBuilding
        else { return nil }
        for key in order {
            if let value = tags[key], !value.isEmpty { return "\(key)=\(value)" }
        }
        return nil
    }

    /// Their area code drawing the buildings our rules claim: the one drawing most of them and
    /// most of each claimant's. Needs claimants of 2 keys.
    /// - Returns: the code's key, how many claimed buildings it draws, and how many were
    /// identified.
    static func code(
        in codes: [(key: String, value: CodeEvidence)],
        claimedBy keys: Set<String>,
        stop: StopFlag = StopFlag()
    ) -> (code: String?, drawn: Int, buildings: Int) {
        guard !keys.isEmpty else { return (nil, 0, 0) }
        let order = Self.order(keys)
        // Each code read on its own, over every core: a building's code has millions.
        let read = Lanes.map(codes.count, lanes: codes.count) { at in
            var found: [String: [Int64]] = [:]
            guard codes[at].value.kind == .area else { return found }
            var seen = 0
            for (id, tags) in codes[at].value.sources {
                seen += 1
                if seen % RecoverPace.progressStride == 0, stop.isRaised { break }
                guard let claimant = Self.claimant(of: tags, among: order) else { continue }
                found[claimant, default: []].append(id)
            }
            return found
        }
        var claimed: [String: Set<Int64>] = [:]
        var drawn: [String: [String: Int]] = [:]
        for (at, found) in read.enumerated() {
            for (claimant, sources) in found {
                claimed[claimant, default: []].formUnion(sources)
                drawn[codes[at].key, default: [:]][claimant] = sources.count
            }
        }
        let buildings = claimed.values.reduce(0) { $0 + $1.count }
        func total(_ counts: [String: Int]) -> Int { counts.values.reduce(0, +) }
        guard let most = drawn.max(by: { (total($0.value), $1.key) < (total($1.value), $0.key) }) else {
            return (nil, 0, buildings)
        }
        let claimants = claimed.filter { $0.value.count >= PortThresholds.fewestToPort }
        let shown = Set(claimants.keys.map { $0.prefix { $0 != "=" } }).count > 1
        let whateverClaims = claimants.allSatisfy { (most.value[$0.key] ?? 0) * 2 > $0.value.count }
        return (shown && whateverClaims ? most.key : nil, total(most.value), buildings)
    }
}
