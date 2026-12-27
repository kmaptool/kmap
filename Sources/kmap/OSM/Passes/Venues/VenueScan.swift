import Foundation

/// Areas that repeat a venue on the map. A place is often mapped twice, as a site and as the
/// building in it, and `--add-pois-to-areas` makes a POI of each. Style rules have no geometry.
struct VenueScan {
    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case areas, members, nodes, mark
    }

    private static let course = ProgressCourse<Step>([
        (.areas, 13.2), (.members, 4), (.nodes, 4.6), (.mark, 5.3)
    ])

    let url: URL
    var shouldStop: () -> Bool = { false }
    var progress = ProgressReport.silent

    /// The areas that repeat an enclosing venue or a venue node.
    func keepers() throws -> VenueKeepers {
        var shapes = VenueShapes(), blocks = WayBlocks()
        try reader(.areas).readNumbered(make: { VenueShapes() }) { part, blob in
            shapes.absorb(part)
            blocks.add(part.wayIDs, of: blob)
            part.clear()
        }
        let members = shapes.multipolygons.map(\.members)
        let ways = try blocks.refs(of: IDSort.unique(of: members.map(\.ways)), by: reader(.members))
        let rings = members.map { member in
            let rings = member.rings(from: ways)
            return rings.outers + rings.inners
        }

        var places = NodePlaces(wanted: IDSort.unique(of: [shapes.refs] + rings.map { Array($0.joined()) }))
        var nodes: [VenueNode] = []
        try reader(.nodes).readInOrder(make: { VenueNodes() }) { block in
            places.take(block.nodes)
            nodes.append(contentsOf: block.venues)
            block.clear()
        }
        nodes = LastCopies.indices(of: nodes.map(\.id)).map { nodes[$0] }
        let cut = LongitudeCut(of: places)
        for at in nodes.indices { nodes[at].x = cut.placed(nodes[at].x) }
        let areas = shapes.areas(rings) { [places] ref in
            places.place(of: ref).map { (x: cut.placed($0.lon), y: $0.lat) }
        }
        let keepers = VenueMarks(areas: areas, nodes: nodes).keepers()
        progress(1)
        return keepers
    }

    private func reader(_ step: Step) -> PBFReader {
        PBFReader(url: url, shouldStop: shouldStop, progress: progress.part(step, of: Self.course))
    }
}
