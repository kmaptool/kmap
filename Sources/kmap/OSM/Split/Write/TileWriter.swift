import Foundation

/// Writes 1 tile in batches: nodes, ways, then relations.
final class TileWriter {
    private static let nodesPerBatch = 16000, waysPerBatch = 4000, relationsPerBatch = 4000

    let url: URL
    private(set) var nodeCount = 0

    private let writer: PBFWriter
    /// Nodes across the seam are continued past it.
    private let seamCentre: Double?
    /// A split adds runs or single elements, never both.
    private var nodeRuns = RunBatch<PBFWriter.NodeChunk>(limit: nodesPerBatch)
    private var wayRuns = RunBatch<PBFWriter.WayChunk>(limit: waysPerBatch)
    private var nodes: [PBFWriter.Node] = []
    private var ways: [PBFWriter.Way] = []
    private var relations: [PBFWriter.Relation] = []

    init(url: URL, area: TileArea) throws {
        self.url = url
        seamCentre = area.meetsTheSeam ? MapUnits.degrees(area.centre.lon) : nil
        writer = try PBFWriter(to: url)
        writer.header(
            bbox: (
                minLat: MapUnits.degrees(area.minLat),
                minLon: MapUnits.degrees(area.minLon),
                maxLat: MapUnits.degrees(area.maxLat),
                maxLon: MapUnits.degrees(min(area.maxLon, MapUnits.eastmostEdge))
            )
        )
    }

    var failure: Error? { writer.writeFailure }
    /// Whether `url` is the file of this writer, not one that was there before.
    var landed: Bool { writer.landed }

    func add(_ node: PBFWriter.Node) {
        assert(nodeRuns.isEmpty, "a split adds single nodes or runs, never both")
        var node = node
        if let seamCentre { node.lon = MapUnits.nearSide(node.lon, of: seamCentre) }
        nodes.append(node)
        nodeCount += 1
        if nodes.count >= Self.nodesPerBatch { flushNodes() }
    }

    func add(nodes run: PBFWriter.NodeChunk) {
        assert(nodes.isEmpty, "a split adds single nodes or runs, never both")
        var run = run
        if let seamCentre { run.lons = run.lons.map { MapUnits.nearSide($0, of: seamCentre) } }
        nodeCount += run.count
        nodeRuns.add(run) { writer.nodes(runs: $0) }
    }

    func add(_ way: PBFWriter.Way) {
        assert(wayRuns.isEmpty, "a split adds single ways or runs, never both")
        flushNodes()
        ways.append(way)
        if ways.count >= Self.waysPerBatch { flushWays() }
    }

    func add(ways run: PBFWriter.WayChunk) {
        assert(ways.isEmpty, "a split adds single ways or runs, never both")
        flushNodes()
        wayRuns.add(run) { writer.ways(runs: $0) }
    }

    func add(_ relation: PBFWriter.Relation) {
        flushNodes()
        flushWays()
        relations.append(relation)
        if relations.count >= Self.relationsPerBatch { flushRelations() }
    }

    func finish() throws {
        flushNodes()
        flushWays()
        flushRelations()
        try writer.finish()
    }

    private func flushNodes() {
        nodeRuns.flush { writer.nodes(runs: $0) }
        guard !nodes.isEmpty else { return }
        writer.nodes(nodes)
        nodes.removeAll(keepingCapacity: true)
    }

    private func flushWays() {
        wayRuns.flush { writer.ways(runs: $0) }
        guard !ways.isEmpty else { return }
        writer.ways(ways)
        ways.removeAll(keepingCapacity: true)
    }

    private func flushRelations() {
        guard !relations.isEmpty else { return }
        writer.relations(relations)
        relations.removeAll(keepingCapacity: true)
    }
}
