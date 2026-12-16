import Foundation

/// The lines have the tags `contour`, `ele` and `contour_ext`, the class of their weight.
enum ContourOutput {
    /// Batches limit the memory: a tile has hundreds of thousands of contour nodes.
    private static let nodesPerBatch = 8_000
    private static let waysPerBatch = 4_000

    /// Above the ids of OSM, 1.4e10 nodes in 2026, and of the passes, from 2^40. A cell has its own
    /// slice.
    static let nodeIDBase: Int64 = 1 << 42
    static let wayIDBase: Int64 = 1 << 42
    static let nodeIDSlice: Int64 = 200_000_000
    static let wayIDSlice: Int64 = 50_000_000

    static func write(
        _ lines: [Contours.Line],
        to url: URL,
        nodeStart: Int64,
        wayStart: Int64,
        major: Int,
        medium: Int,
        shouldStop: () -> Bool = { false }
    ) throws -> (nodes: Int, ways: Int) {
        // Past the slice the ids would repeat those of the next cell.
        let nodeCount = lines.reduce(0) { $0 + $1.points.count }
        guard Int64(nodeCount) <= nodeIDSlice else { throw ContourTrouble.tooManyNodes(nodeCount) }
        guard Int64(lines.count) <= wayIDSlice else { throw ContourTrouble.tooManyLines(lines.count) }
        guard !nodeStart.addingReportingOverflow(Int64(nodeCount)).overflow,
            !wayStart.addingReportingOverflow(Int64(lines.count)).overflow
        else { throw ContourTrouble.noRoomForIDs }
        return try writeWhole(
            lines,
            to: url,
            nodeStart: nodeStart,
            wayStart: wayStart,
            major: major,
            medium: medium,
            shouldStop: shouldStop
        )
    }

    private static func writeWhole(
        _ lines: [Contours.Line],
        to url: URL,
        nodeStart: Int64,
        wayStart: Int64,
        major: Int,
        medium: Int,
        shouldStop: () -> Bool
    ) throws -> (nodes: Int, ways: Int) {
        let writer = try PBFWriter(to: url)
        writer.header()

        // Each line has its own nodes, even where 2 cross.
        var id = nodeStart
        var nodes = NodeRun()
        var ways: [WayRun] = []
        var wayID = wayStart
        var written = 0

        for line in lines {
            let first = id
            // For mkgmap a closed line ends on its first node.
            let isRing = line.closed && line.points.count > 2
            for point in isRing ? line.points.dropLast() : line.points[...] {
                nodes.append(id, point.lat, point.lon)
                id += 1
            }
            if ways.last.map({ $0.count >= Self.waysPerBatch }) ?? true { ways.append(WayRun()) }
            ways[ways.count - 1].add("contour", "elevation")
            ways[ways.count - 1].add("ele", "\(line.elevation)")
            ways[ways.count - 1].add("contour_ext", extra(line.elevation, major: major, medium: medium))
            ways[ways.count - 1].append(wayID, Array(first..<id) + (isRing ? [first] : []))
            wayID += 1

            if nodes.count >= Self.nodesPerBatch {
                if shouldStop() { throw CancellationError() }
                let batch = nodes
                ContourTiming.measure("hand over") { writer.nodes(runs: [(batch, 0..<batch.count)]) }
                written += nodes.count
                nodes = NodeRun()
            }
        }
        let batch = nodes
        ContourTiming.measure("hand over") { writer.nodes(runs: [(batch, 0..<batch.count)]) }
        written += nodes.count
        let finished = ways
        ContourTiming.measure("hand over") {
            for run in finished { writer.ways(runs: [(run, 0..<run.count)]) }
        }
        try ContourTiming.measure("finish") { try writer.finish() }
        return (written, lines.count)
    }

    static func extra(_ elevation: Int, major: Int, medium: Int) -> String {
        if major > 0, elevation % major == 0 { return "elevation_major" }
        if medium > 0, elevation % medium == 0 { return "elevation_medium" }
        return "elevation_minor"
    }
}
