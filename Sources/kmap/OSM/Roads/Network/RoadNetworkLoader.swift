import Foundation

/// Reads a `RoadNetwork` in passes over the relations, the ways and the nodes: a PBF has them in
/// the reverse order, and the wanted ones are not known at first.
struct RoadNetworkLoader {
    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case outlines, shapes, nodes, place
    }

    private static let course = ProgressCourse<Step>([(.outlines, 1), (.shapes, 15.2), (.nodes, 4.6), (.place, 10.4)])

    let url: URL
    /// True ends the load. The cancellation of a task is not seen on other threads.
    var shouldStop: () -> Bool = { false }
    var progress = ProgressReport.silent
    var inventedIDs = InventedIDs.slice(ofRegion: 0)

    func load() throws -> RoadNetwork {
        let course = Self.course
        let shapes = try readShapes()
        let nodes = try RoadNodes(
            IDSort.unique(of: [shapes.network.refs, shapes.obstacleRefs]),
            from: reader(.nodes),
            slice: inventedIDs
        )
        defer { progress(1) }
        return RoadPlacement(shapes: shapes, nodes: nodes, progress: progress.part(.place, of: course)).network()
    }

    private func reader(_ step: Step) -> PBFReader {
        PBFReader(url: url, shouldStop: shouldStop, progress: progress.part(step, of: Self.course))
    }

    private func readShapes() throws -> RoadShapes {
        var outlines = RoadOutlines()
        try reader(.outlines).readInOrder(make: { RoadOutlines() }) { part in
            outlines.outlines.append(contentsOf: part.outlines)
            part.outlines.removeAll(keepingCapacity: true)
        }
        let members = outlines.ways
        var shapes = RoadShapes(), outlined = RoadShapes()
        var vocabulary: [String: UInt8] = [:]
        try reader(.shapes).readInOrder(make: { RoadShapes(members: members) }) { part in
            try shapes.absorb(part, vocabulary: &vocabulary)
            part.clear()
        }
        for outline in outlines.outlines { outlined.add(outline, shapes.memberRefs) }
        try shapes.absorb(outlined, vocabulary: &vocabulary)
        try shapes.addRoutes()
        shapes.network.routeOutlines = outlines.routes
        return shapes
    }
}
