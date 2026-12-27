import Foundation

/// The areas that repeat an enclosing venue or a venue node.
struct VenueMarks {
    let areas: [VenueArea]
    let nodes: [VenueNode]

    func keepers() -> VenueKeepers {
        let areasByGroup = Dictionary(grouping: areas, by: \.venue.group)
        let nodesByGroup = Dictionary(grouping: nodes, by: \.venue.group)
        let groups = areasByGroup.keys.sorted()
        var parts = [VenueKeepers](repeating: VenueKeepers(), count: groups.count)
        parts.withUnsafeMutableBufferPointer { slots in
            // Each group has its own slot.
            nonisolated(unsafe) let slots = slots
            DispatchQueue.concurrentPerform(iterations: groups.count) { i in
                slots[i] = Self.keepers(areasByGroup[groups[i]] ?? [], nodes: nodesByGroup[groups[i]] ?? [])
            }
        }
        return parts.reduce(into: VenueKeepers()) { $0.join($1) }
    }

    /// For the places of 1 group. An area goes for another place that shows all of it: of 2 such
    /// areas the inner one goes.
    private static func keepers(_ areas: [VenueArea], nodes: [VenueNode]) -> VenueKeepers {
        // Larger areas first, as they enclose the others.
        let areas = areas.sorted { $0.size == $1.size ? $0.seen < $1.seen : $0.size > $1.size }
        var gone: [Int: RepeatedVenue] = [:]
        func add(_ keeper: VenueKeeper, within at: Int) {
            gone[at, default: RepeatedVenue(contact: areas[at].contact)].within.insert(keeper)
        }
        let grid = VenueGrid(areas)

        for node in nodes {
            grid.candidates(at: (node.x, node.y)) { at in
                guard node.venue.covers(areas[at].venue), areas[at].contains((node.x, node.y)) else { return }
                add(.node(node.id), within: at)
            }
        }

        // Only a larger area can enclose another, and it has the lower left corner of its box.
        for (j, inner) in areas.enumerated() {
            var around: Int?
            grid.candidates(at: (inner.box.x0, inner.box.y0)) { i in
                guard i < j else { return }
                let outer = areas[i]
                if outer.venue.covers(inner.venue) {
                    // The later one is the smaller.
                    if around.map({ $0 < i }) ?? true, outer.encloses(inner) { around = i }
                } else if inner.venue.covers(outer.venue), outer.encloses(inner) {
                    add(.area(inner.id), within: i)
                }
            }
            if let around { gone[j, default: RepeatedVenue(contact: inner.contact)].around = areas[around].id }
        }
        var keepers = VenueKeepers()
        for (at, area) in areas.enumerated() {
            if let repeated = gone[at] { keepers.add(area.id, repeated) }
        }
        return keepers
    }
}
