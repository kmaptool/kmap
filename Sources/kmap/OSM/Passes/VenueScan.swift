import Foundation

/// Areas that repeat a venue on the map. A place is often mapped twice, as a site and as the
/// building in it, and `--add-pois-to-areas` makes a POI of each. Style rules have no geometry.
struct VenueScan {
    /// Keys whose areas get a POI from mkgmap.
    static let keys = ["amenity", "shop", "tourism", "office", "healthcare"]

    struct Area {
        var id: Int64
        /// The place in the file, to order areas of equal size: the sort is not stable.
        var seen: Int
        var tag: String
        var ring: [(x: Double, y: Double)]
        var box: (x0: Double, y0: Double, x1: Double, y1: Double)
        var size: Double
        var named: Bool
        /// Empty where there is none.
        var name: String = ""
    }

    /// Whether 2 names are of 2 places, not of 1 mapped twice.
    static func differ(_ one: String, _ other: String) -> Bool {
        !one.isEmpty && !other.isEmpty && one != other
    }

    /// The ids of the ways that repeat an enclosing venue or a venue node.
    static func duplicates(
        in url: URL,
        shouldStop: @escaping () -> Bool = { false },
        progress: ProgressReport = .silent
    ) throws -> Set<Int64> {
        let course = Self.course
        let shape = try readVenueWays(in: url, shouldStop: shouldStop, progress: progress.part(.ways, of: course))
        let (places, venues) = try readVenueNodes(
            in: url,
            wanted: shape.refs,
            shouldStop: shouldStop,
            progress: progress.part(.nodes, of: course)
        )
        let marked = mark(assemble(shape, places: places), nodes: venues)
        progress(1)
        return marked
    }

    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case ways, nodes, mark
    }

    private static let course = ProgressCourse<Step>([(.ways, 13.2), (.nodes, 4.6), (.mark, 5.3)])

    /// Closed ways with a venue tag.
    private static func readVenueWays(
        in url: URL,
        shouldStop: @escaping () -> Bool,
        progress: ProgressReport
    ) throws -> Shapes {
        var shape = Shapes()
        var reader = PBFReader(url: url, shouldStop: shouldStop)
        reader.progress = progress
        try reader.readInOrder(make: { Shapes() }) { part in
            shape.ids.append(contentsOf: part.ids)
            shape.tags.append(contentsOf: part.tags)
            shape.named.append(contentsOf: part.named)
            shape.names.append(contentsOf: part.names)
            let base = Int32(shape.refs.count)
            shape.refs.append(contentsOf: part.refs)
            for start in part.starts.dropFirst() { shape.starts.append(base + start) }
            part.clear()
        }
        return shape
    }

    /// The places of the nodes of the ways, and the venue nodes.
    private static func readVenueNodes(
        in url: URL,
        wanted refs: [Int64],
        shouldStop: @escaping () -> Bool,
        progress: ProgressReport
    ) throws -> (NodePlaces, [(tag: String, x: Double, y: Double, name: String)]) {
        var places = NodePlaces(wanted: IDSort.unique(of: [refs]))
        var venues: [(tag: String, x: Double, y: Double, name: String)] = []
        var reader = PBFReader(url: url, shouldStop: shouldStop)
        reader.progress = progress
        try reader.readInOrder(make: { VenueNodes() }) { block in
            places.take(block.nodes)
            venues.append(contentsOf: block.venues)
            block.clear()
        }
        return (places, venues)
    }

    /// A way with less than a triangle in the extract is dropped.
    private static func assemble(_ shape: Shapes, places: NodePlaces) -> [Area] {
        var areas: [Area] = []
        for (i, id) in shape.ids.enumerated() {
            let range = Int(shape.starts[i])..<Int(shape.starts[i + 1])
            var ring: [(x: Double, y: Double)] = []
            ring.reserveCapacity(range.count)
            for at in range {
                guard let point = places.place(of: shape.refs[at]) else { continue }
                ring.append((point.lon, point.lat))
            }
            guard ring.count >= 4 else { continue }
            let xs = ring.map(\.x), ys = ring.map(\.y)
            guard let minX = xs.min(), let minY = ys.min(),
                let maxX = xs.max(), let maxY = ys.max()
            else { continue }
            let box = (minX, minY, maxX, maxY)
            areas.append(
                Area(
                    id: id,
                    seen: i,
                    tag: shape.tags[i],
                    ring: ring,
                    box: box,
                    size: (box.2 - box.0) * (box.3 - box.1),
                    named: shape.named[i],
                    name: shape.names[i]
                )
            )
        }
        return areas
    }

    static func mark(_ areas: [Area], nodes: [(tag: String, x: Double, y: Double, name: String)]) -> Set<Int64> {
        var byTag: [String: [Area]] = [:]
        for area in areas { byTag[area.tag, default: []].append(area) }
        var nodesByTag: [String: [(x: Double, y: Double, name: String)]] = [:]
        for node in nodes { nodesByTag[node.tag, default: []].append((node.x, node.y, node.name)) }

        // Areas of different tags are independent.
        let tags = byTag.keys.sorted()
        // Constants, as other threads read them.
        let groups = byTag, points = nodesByTag
        var parts = [Set<Int64>](repeating: [], count: tags.count)
        parts.withUnsafeMutableBufferPointer { slots in
            // Each tag has its own slot.
            nonisolated(unsafe) let slots = slots
            DispatchQueue.concurrentPerform(iterations: tags.count) { i in
                slots[i] = markOne(groups[tags[i]] ?? [], nodes: points[tags[i]] ?? [])
            }
        }
        var marked = Set<Int64>()
        for part in parts { marked.formUnion(part) }
        return marked
    }

    /// For the areas and the nodes of 1 tag.
    private static func markOne(_ group: [Area], nodes: [(x: Double, y: Double, name: String)]) -> Set<Int64> {
        var group = group
        // Larger areas first, as they enclose the others.
        group.sort { $0.size == $1.size ? $0.seen < $1.seen : $0.size > $1.size }
        var marked = Set<Int64>()
        let grid = Grid(group)

        // Areas round a node with the same tag.
        for point in nodes {
            grid.candidates(at: (point.x, point.y)) { at in
                let area = group[at]
                // A named area is kept over an unnamed node, or the name would be lost.
                guard !marked.contains(area.id), !differ(point.name, area.name),
                    !(area.named && point.name.isEmpty),
                    point.x >= area.box.x0, point.x <= area.box.x1,
                    point.y >= area.box.y0, point.y <= area.box.y1,
                    inside((point.x, point.y), area.ring)
                else { return }
                marked.insert(area.id)
            }
        }

        // Areas inside another with the same tag. Only a larger one can enclose an area, and its
        // box has the lower left corner of the other.
        for (j, inner) in group.enumerated() {
            let centre = ((inner.box.x0 + inner.box.x1) / 2, (inner.box.y0 + inner.box.y1) / 2)
            grid.candidates(at: (inner.box.x0, inner.box.y0)) { i in
                guard i < j else { return }
                let outer = group[i]
                // The boxes rule out nearly every pair.
                guard !differ(inner.name, outer.name),
                    inner.box.x0 >= outer.box.x0, inner.box.y0 >= outer.box.y0,
                    inner.box.x1 <= outer.box.x1, inner.box.y1 <= outer.box.y1,
                    inside(centre, outer.ring)
                else { return }
                // The inner area goes, unless only it has a name.
                marked.insert(inner.named && !outer.named ? outer.id : inner.id)
            }
        }
        return marked
    }

    /// By ray casting.
    static func inside(_ point: (x: Double, y: Double), _ ring: [(x: Double, y: Double)]) -> Bool {
        var within = false
        var j = ring.count - 1
        for i in 0..<ring.count {
            if (ring[i].y > point.y) != (ring[j].y > point.y) {
                let across =
                    (ring[j].x - ring[i].x) * (point.y - ring[i].y)
                    / (ring[j].y - ring[i].y) + ring[i].x
                if point.x < across { within.toggle() }
            }
            j = i
        }
        return within
    }
}
