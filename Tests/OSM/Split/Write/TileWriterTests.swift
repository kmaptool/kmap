import XCTest

@testable import kmap

final class TileWriterTests: SplitTestCase {
    func testSmallRunsGatheredByTheWriterWriteTheSameBytesAsSingles() throws {
        // Small runs among large ones, past a batch's end.
        let words = ["highway", "track", "name", "Лес", "", "barrier", "gate"]
        var nodeRuns: [NodeRun] = []
        var wayRuns: [WayRun] = []
        var nextNode: Int64 = 1, nextWay: Int64 = 1
        for size in [1, 2, 300, 1, 3, 17_000, 2, 1, 64, 63] {
            var nodes = NodeRun()
            nodes.strings = words
            var ways = WayRun()
            ways.strings = words.reversed()
            for i in 0..<size {
                if i % 3 == 0 { nodes.tags += [Int32(i % 7), Int32((i + 2) % 7)] }
                nodes.append(nextNode, Double(nextNode % 90), Double(nextNode % 180))
                if i % 2 == 0 { ways.tags += [Int32((i + 1) % 7), Int32(i % 7)] }
                ways.append(nextWay, [nextNode, nextNode + 1])
                nextNode += 1
                nextWay += 1
            }
            nodeRuns.append(nodes)
            wayRuns.append(ways)
        }
        let area = sideBySide[0]
        let byRuns = directory.appendingPathComponent("runs.osm.pbf")
        let bySingles = directory.appendingPathComponent("singles.osm.pbf")
        let runs = try TileWriter(url: byRuns, area: area)
        for chunk in nodeRuns { runs.add(nodes: chunk) }
        for chunk in wayRuns { runs.add(ways: chunk) }
        try runs.finish()
        let singles = try TileWriter(url: bySingles, area: area)
        for chunk in nodeRuns { for node in chunk.nodes(0..<chunk.count) { singles.add(node) } }
        for chunk in wayRuns { for way in RunContents.ways(chunk, 0..<chunk.count) { singles.add(way) } }
        try singles.finish()
        XCTAssertEqual(try Data(contentsOf: byRuns), try Data(contentsOf: bySingles))
    }

    func testNodesAcrossTheSeamAreContinuedPastItOneByOneAndInRuns() throws {
        let half = MapUnits.halfCircle
        for east in [half, half - 16_384] {
            try checkANodeAcrossTheSeam(in: area(0, east - 8192, 8192, east))
        }
    }

    private func checkANodeAcrossTheSeam(in seam: TileArea) throws {
        var run = NodeRun()
        run.append(1, 0.01, -179.99)
        let single = try TileWriter(url: path("single.osm.pbf"), area: seam)
        single.add(PBFNode(id: 1, lat: 0.01, lon: -179.99, tags: []))
        try single.finish()
        let runs = try TileWriter(url: path("runs.osm.pbf"), area: seam)
        runs.add(nodes: run)
        try runs.finish()
        for name in ["single.osm.pbf", "runs.osm.pbf"] {
            var reader = TileContentsReader()
            try PBFReader(url: path(name)).read(into: &reader)
            XCTAssertEqual(reader.tile.lons[1] ?? 0, 180.01, accuracy: 1e-6, name)
        }
    }

    func testRelationsComeAfterEveryWayHoweverManyThereAre() throws {
        struct Order: OSMSink {
            var relations = 0, waysAfterARelation = 0, ways = 0
            mutating func way(
                id: Int64,
                refs: ArraySlice<Int64>,
                keys: ArraySlice<Int32>,
                values: ArraySlice<Int32>,
                block: OSMBlock
            ) {
                ways += 1
                if relations > 0 { waysAfterARelation += 1 }
            }
            mutating func relation(
                id: Int64,
                memberKinds: ArraySlice<Int32>,
                memberIDs: ArraySlice<Int64>,
                memberRoles: ArraySlice<Int32>,
                keys: ArraySlice<Int32>,
                values: ArraySlice<Int32>,
                block: OSMBlock
            ) {
                relations += 1
            }
        }
        let writer = try TileWriter(url: path("order.osm.pbf"), area: sideBySide[0])
        for id in Int64(1)...10 { writer.add(PBFWay(id: id, refs: [1], tags: [])) }
        for id in Int64(1)...5000 { writer.add(PBFRelation(id: id, members: [], tags: [])) }
        try writer.finish()
        var order = Order()
        try PBFReader(url: path("order.osm.pbf")).read(into: &order)
        XCTAssertEqual([order.ways, order.relations, order.waysAfterARelation], [10, 5000, 0])
    }
}
