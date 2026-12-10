import Foundation

struct GroundShares {
    /// Spots per lane, summed in spot order so the result does not depend on the core count.
    private static let spotsPerLane = 512
    private static let ownSteps = 24

    let drawn: DrawnGround

    /// A grid of cell centres over the box, 6 to 24 a side unless given, so a region smaller than
    /// the box still gets samples.
    static func cells(over box: BBox, steps: Int? = nil) -> [(lat: Double, lon: Double)] {
        let steps = steps ?? max(6, min(24, Int(max(box.maxLon - box.minLon, box.maxLat - box.minLat) * 2)))
        var out: [(lat: Double, lon: Double)] = []
        out.reserveCapacity(steps * steps)
        for row in 0..<steps {
            for column in 0..<steps {
                let f = (Double(row) + 0.5) / Double(steps)
                let g = (Double(column) + 0.5) / Double(steps)
                out.append(
                    (lat: box.minLat + f * (box.maxLat - box.minLat), lon: box.minLon + g * (box.maxLon - box.minLon))
                )
            }
        }
        return out
    }

    func share(on grounds: [Region]) -> Double {
        stances(of: grounds).reduce(0.0) { $0 + $1.share }
    }

    func stance(of region: Region) -> RegionStance {
        stances(of: [region])[0]
    }

    /// A point counts only for the first extract holding it.
    func stances(of extracts: [Region]) -> [RegionStance] {
        // 1 box per ring; the single box for a region whose outline did not parse.
        let grounds = extracts.map { $0.boxes.isEmpty ? [$0.bbox] : $0.boxes }
        let near = extracts.indices.filter { at in
            grounds[at].contains { box in drawn.tiles.contains { $0.intersects(box) } }
        }
        let spots = drawn.spots
        let nearExtracts = near.map { extracts[$0] }
        let nearGrounds = near.map { grounds[$0] }
        let sums = Lanes.map((spots.count + Self.spotsPerLane - 1) / Self.spotsPerLane) { lane -> [Double] in
            // Per near extract: weight and area on its own ground, and weight within its whole
            // outline.
            var held = [Double](repeating: 0, count: near.count * 3)
            var over: [Int] = []
            var own: [Int] = []
            var whole: [Int] = []
            var taken: [Bool] = []
            for spot in spots[(lane * Self.spotsPerLane)..<min(spots.count, (lane + 1) * Self.spotsPerLane)] {
                over.removeAll(keepingCapacity: true)
                for slot in nearGrounds.indices where nearGrounds[slot].contains(where: { $0.intersects(spot.box) }) {
                    over.append(slot)
                }
                guard !over.isEmpty else { continue }
                let cells = Self.cells(over: spot.box)
                own.removeAll(keepingCapacity: true)
                own.append(contentsOf: repeatElement(0, count: over.count))
                whole.removeAll(keepingCapacity: true)
                whole.append(contentsOf: repeatElement(0, count: over.count))
                taken.removeAll(keepingCapacity: true)
                taken.append(contentsOf: repeatElement(false, count: cells.count))
                var free = cells.count
                for at in over.indices {
                    let extract = nearExtracts[over[at]]
                    // An outline that does not cross the box holds all of it or none.
                    if let all = extract.holdsWhole(spot.box) {
                        guard all else { continue }
                        whole[at] = cells.count
                        own[at] = free
                        if free > 0 {
                            for cell in taken.indices { taken[cell] = true }
                            free = 0
                        }
                        continue
                    }
                    for cell in cells.indices where extract.holds(lat: cells[cell].lat, lon: cells[cell].lon) {
                        whole[at] += 1
                        if !taken[cell] {
                            taken[cell] = true
                            own[at] += 1
                            free -= 1
                        }
                    }
                }
                for at in over.indices where whole[at] > 0 {
                    let each = 1 / Double(cells.count)
                    held[over[at] * 3] += spot.weight * Double(own[at]) * each
                    held[over[at] * 3 + 1] += spot.box.squareDegrees * Double(own[at]) * each
                    held[over[at] * 3 + 2] += spot.weight * Double(whole[at]) * each
                }
            }
            return held
        }
        // The own ground under the tiles is sampled, each sample weighed by its cell's area.
        let covers = Lanes.map(near.count) { slot -> (hit: Double, sampled: Double) in
            let at = near[slot]
            var hit = 0.0
            var sampled = 0.0
            for box in grounds[at] where box.squareDegrees > 0 {
                let cells = Self.cells(over: box, steps: Self.ownSteps)
                let cellArea = box.squareDegrees / Double(cells.count)
                let under = drawn.tiles.filter { $0.intersects(box) }
                let before = (0..<at).filter { grounds[$0].contains { $0.intersects(box) } }
                for cell in cells where extracts[at].holds(lat: cell.lat, lon: cell.lon) {
                    if before.contains(where: { extracts[$0].holds(lat: cell.lat, lon: cell.lon) }) { continue }
                    sampled += cellArea
                    if under.contains(where: { $0.contains(lat: cell.lat, lon: cell.lon) }) { hit += cellArea }
                }
            }
            return (hit, sampled)
        }

        let total = spots.reduce(0.0) { $0 + $1.weight }
        let wholeArea = spots.reduce(0.0) { $0 + $1.box.squareDegrees }
        var out = extracts.map { RegionStance(region: $0, inside: 0, share: 0, density: 0, drawn: 0, whole: 0) }
        for (slot, at) in near.enumerated() {
            let held = sums.reduce(0.0) { $0 + $1[slot * 3] }
            let heldArea = sums.reduce(0.0) { $0 + $1[slot * 3 + 1] }
            let heldWhole = sums.reduce(0.0) { $0 + $1[slot * 3 + 2] }
            let share = total > 0 ? held / total : 0
            let areaShare = wholeArea > 0 ? heldArea / wholeArea : 0
            out[at] = RegionStance(
                region: extracts[at],
                inside: covers[slot].sampled > 0 ? covers[slot].hit / covers[slot].sampled : 0,
                share: share,
                density: areaShare > 0 ? share / areaShare : 0,
                drawn: held,
                whole: total > 0 ? heldWhole / total : 0
            )
        }
        return out
    }
}
