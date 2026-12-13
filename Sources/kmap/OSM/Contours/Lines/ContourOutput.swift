import Foundation

/// Traced contours as a PBF for mkgmap. Every line has the tags `contour`, `ele` and
/// `contour_ext`, the class of its weight.
enum ContourOutput {
    /// Batches limit the memory: a tile has hundreds of thousands of contour nodes.
    private static let nodesPerBatch = 8_000
    private static let waysPerBatch = 4_000

    /// Above the ids of OSM (about 1.4e10 nodes in 2026, 1e9 more a year) and of the passes (from
    /// 2^40, 2^32 a region). Each cell of a build has its own slice.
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
        guard Int64(nodeCount) <= nodeIDSlice else { throw Trouble.tooManyNodes(nodeCount) }
        guard Int64(lines.count) <= wayIDSlice else { throw Trouble.tooManyLines(lines.count) }
        guard !nodeStart.addingReportingOverflow(Int64(nodeCount)).overflow,
            !wayStart.addingReportingOverflow(Int64(lines.count)).overflow
        else { throw Trouble.noRoomForIDs }
        // The writer moves the finished file into place, so a failed write leaves nothing.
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

    enum Trouble: Error, CustomStringConvertible, LocalizedError {
        case tooManyNodes(Int)
        case tooManyLines(Int)
        case noRoomForIDs

        var description: String {
            switch self {
            case .tooManyNodes(let count):
                "\(count) contour points in 1 degree cell, more than its share of ids -- use a wider interval"
            case .tooManyLines(let count):
                "\(count) contour lines in 1 degree cell, more than its share of ids -- use a wider interval"
            case .noRoomForIDs:
                "the ids exceed 64 bits — start them lower"
            }
        }
        var errorDescription: String? { description }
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

        // Nodes first, in ascending order, as the splitter requires. Each line has its own
        // nodes, even where 2 lines cross.
        var id = nodeStart
        var nodes: [PBFWriter.Node] = []
        var ways: [PBFWriter.Way] = []
        var wayID = wayStart
        var written = 0

        for line in lines {
            var refs: [Int64] = []
            refs.reserveCapacity(line.points.count)
            for point in line.points {
                nodes.append(PBFWriter.Node(id: id, lat: point.lat, lon: point.lon, tags: []))
                refs.append(id)
                id += 1
            }
            // For mkgmap a closed line ends on its first node, not on a second one there.
            if line.closed, refs.count > 2 {
                nodes.removeLast()
                refs[refs.count - 1] = refs[0]
                id -= 1
            }
            ways.append(
                PBFWriter.Way(
                    id: wayID,
                    refs: refs,
                    tags: [
                        ("contour", "elevation"),
                        ("ele", "\(line.elevation)"),
                        ("contour_ext", extra(line.elevation, major: major, medium: medium))
                    ]
                )
            )
            wayID += 1

            if nodes.count >= Self.nodesPerBatch {
                if shouldStop() { throw CancellationError() }
                // A closure capturing the growing array would move it to the heap and slow
                // every append.
                let batch = nodes
                ContourTiming.measure("hand over") { writer.nodes(batch) }
                written += nodes.count
                nodes.removeAll(keepingCapacity: true)
            }
        }
        if !nodes.isEmpty {
            let batch = nodes
            ContourTiming.measure("hand over") { writer.nodes(batch) }
            written += nodes.count
        }
        let finished = ways
        ContourTiming.measure("hand over") {
            for batch in stride(from: 0, to: finished.count, by: Self.waysPerBatch) {
                writer.ways(Array(finished[batch..<min(batch + Self.waysPerBatch, finished.count)]))
            }
        }
        try ContourTiming.measure("finish") { try writer.finish() }
        return (written, ways.count)
    }

    /// The style draws the 3 classes in different weights.
    static func extra(_ elevation: Int, major: Int, medium: Int) -> String {
        if major > 0, elevation % major == 0 { return "elevation_major" }
        if medium > 0, elevation % medium == 0 { return "elevation_medium" }
        return "elevation_minor"
    }
}
