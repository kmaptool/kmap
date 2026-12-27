import Foundation

/// The numbers of theirs that drew a meaning.
struct TheirLadders {
    let theirZooms: [String: [Int: Int]]
    let theirTyp: TypSource?

    /// By meaning. A rule of ours for a whole key is answered by values no rule names.
    func byMeaning(
        codesByTag: [String: [String: Int]],
        extents: [String: [String: Double]],
        ourCodes: [MapElementKind: [String: Set<Int>]]
    ) -> [MapElementKind: [String: [TheirRung]]] {
        var out: [MapElementKind: [String: [TheirRung]]] = [:]
        for (tag, drawn) in codesByTag {
            let family = tag.split(separator: "=").first.map { String($0) + "=*" }
            for (key, count) in drawn {
                let sighting = Sighting(count: count, extent: extents[tag]?[key] ?? 0)
                guard let (kind, rung) = rung(key, sighting) else { continue }
                Self.add(rung, to: &out[kind, default: [:]][tag, default: []])
                if let family, ourCodes[kind]?[tag] == nil {
                    Self.add(rung, to: &out[kind, default: [:]][family, default: []])
                }
            }
        }
        return out
    }

    func rungs(of drawn: [String: Sighting], _ kind: MapElementKind) -> [TheirRung] {
        drawn.compactMap { rung($0.key, $0.value) }.filter { $0.kind == kind }.map(\.rung)
    }

    private static func add(_ rung: TheirRung, to rungs: inout [TheirRung]) {
        if let at = rungs.firstIndex(where: { $0.code == rung.code }) {
            rungs[at].seen.add(rung.seen)
        } else {
            rungs.append(rung)
        }
    }

    private func rung(_ key: String, _ seen: Sighting) -> (kind: MapElementKind, rung: TheirRung)? {
        guard seen.count >= PortThresholds.fewestToPort, let (kind, code) = PortKeys.read(key) else { return nil }
        let zooms = theirZooms[key]?.keys
        return (
            kind,
            TheirRung(
                code: code,
                look: TheirLook(kind, code, in: theirTyp),
                finest: zooms?.max() ?? GarminGrid.fullResolution,
                coarsest: zooms?.min() ?? GarminGrid.fullResolution,
                seen: seen
            )
        )
    }
}
