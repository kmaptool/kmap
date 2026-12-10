import Foundation

struct PortOffers {
    let mapping: PortMapping

    /// Every picture offered for each number of ours, rung by rung from the closest zoom out,
    /// summed over its meanings: rail and disused rail are 1 picture.
    func all() -> [MapElementKind: [Int: [Int: PortOffer]]] {
        var offers: [MapElementKind: [Int: [Int: PortOffer]]] = [:]
        for kind in MapElementKind.allCases {
            for (tag, drawn) in (mapping.theirs[kind] ?? [:]).sorted(by: { $0.key < $1.key }) {
                let best = drawn.map(\.count).max() ?? 0
                // Enough sightings to be a zoom of the meaning, and enough of what their number
                // drew. Claimed buildings were told 1 by 1 and are no stray.
                let told = tag == StylePort.claimedBuilding
                let real = drawn.filter {
                    Double($0.count) >= PortThresholds.rungShare * Double(best)
                        && (told || !mapping.isStray($0.code, kind, $0.count)
                            || $0.count >= PortThresholds.fewestIfStray)
                }
                // Closest zoom first, their code last, so equal rungs keep 1 order.
                let ladder = real.sorted {
                    ($0.finest, $0.count, $0.code) > ($1.finest, $1.count, $1.code)
                }
                guard !ladder.isEmpty else { continue }
                // Ours from the closest zoom out; of 2 drawn at every zoom the lower number is the
                // meaning's own.
                let mine = (mapping.ourCodes[kind]?[tag] ?? []).sorted {
                    let a = mapping.ourFinest[kind]?[$0] ?? GarminGrid.fullResolution
                    let b = mapping.ourFinest[kind]?[$1] ?? GarminGrid.fullResolution
                    return a == b ? $0 < $1 : a > b
                }
                for (at, ours) in mine.enumerated() {
                    // Ours beyond their ladder repeat its coarsest picture: the road stays visible
                    // zoomed out.
                    let picture = ladder[min(at, ladder.count - 1)]
                    // A line pinned to no band draws at every zoom the rule reaches: the near
                    // rung's picture, the far rung's width.
                    let far = ladder.last
                    let spread = kind == .line && mapping.ourFinest[kind]?[ours] == PortThresholds.everyZoom
                    let width =
                        spread
                        ? [
                            mapping.theirTyp?.section(kind, picture.code)?.lineWidth,
                            far.flatMap { mapping.theirTyp?.section(kind, $0.code)?.lineWidth }
                        ]
                        .compactMap { $0 }.min()
                        : nil
                    let weight = kind == .polygon && picture.area > 0 ? picture.area : Double(picture.count)
                    offers[kind, default: [:]][ours, default: [:]][picture.code, default: PortOffer()]
                        .add(tag, count: picture.count, weight: weight, width: width)
                }
            }
        }
        return offers
    }
}
