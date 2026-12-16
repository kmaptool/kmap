import XCTest

@testable import kmap

final class TileOutputTests: SplitTestCase {
    func testTheSameObjectInTwoOverlappingExtractsIsWrittenOnce() throws {
        let first = try extract(
            "a.osm.pbf",
            nodes: [(1, 100), (2, 200)],
            ways: [(10, [1, 2])]
        )
        let second = try extract(
            "b.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 300)],
            ways: [(10, [1, 2]), (11, [2, 3])]
        )
        let out = directory.appendingPathComponent("dedupe")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let splitter = TileSplitter(
            options: .init(
                inputs: [first, second],
                outputDirectory: out,
                mapID: 63410001,
                maxNodes: 1_000_000,
                description: "test",
                areas: sideBySide
            )
        ) { _ in }
        let result = try splitter.run()

        var counted: [Int64: Int] = [:]
        struct Counter: OSMSink {
            var nodes: [Int64] = []
            var ways: [Int64] = []
            mutating func node(
                id: Int64,
                lat: Double,
                lon: Double,
                tags: ArraySlice<Int32>,
                block: OSMBlock
            ) { nodes.append(id) }
            mutating func way(
                id: Int64,
                refs: ArraySlice<Int64>,
                keys: ArraySlice<Int32>,
                values: ArraySlice<Int32>,
                block: OSMBlock
            ) { ways.append(id) }
        }
        var wayCounts: [Int64: Int] = [:]
        for tile in result {
            var reader = Counter()
            try PBFReader(url: out.appendingPathComponent("\(tile.mapID).osm.pbf"))
                .read(into: &reader)
            for id in reader.nodes { counted[id, default: 0] += 1 }
            for id in reader.ways { wayCounts[id, default: 0] += 1 }
        }
        XCTAssertEqual(counted[1], 1)
        XCTAssertEqual(counted[2], 1)
        XCTAssertEqual(counted[3], 1)
        XCTAssertEqual(wayCounts[10], 1)
        XCTAssertEqual(wayCounts[11], 1)
    }

    func testAStoppedSplitLeavesTheEarlierTiles() throws {
        let input = try extract("stop.osm.pbf", nodes: [(1, 100), (2, 3000)])
        let earlier = path("1.osm.pbf")
        try FileTools.write("earlier", to: earlier)
        let output = TileOutput(
            inputs: SplitInputs([input], shouldStop: { true }),
            nodes: try placed([input], in: sideBySide),
            plan: SplitPlan(),
            log: { _ in }
        )
        XCTAssertThrowsError(try output.write(sideBySide, to: directory, mapID: 1))
        XCTAssertEqual(try String(contentsOf: earlier, encoding: .utf8), "earlier")
    }

    func testAFailedSplitLeavesNoTile() throws {
        let input = try extract("stop.osm.pbf", nodes: [(1, 100), (2, 3000)])
        let out = directory.appendingPathComponent("failed")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let output = TileOutput(
            inputs: SplitInputs([input], shouldStop: { true }),
            nodes: try placed([input], in: sideBySide),
            plan: SplitPlan(),
            log: { _ in }
        )
        XCTAssertThrowsError(try output.write(sideBySide, to: out, mapID: 1)) {
            XCTAssertTrue($0 is CancellationError)
        }
        // A partial file is removed once the queue of its writer is released.
        let left = try FileManager.default.contentsOfDirectory(atPath: out.path)
        XCTAssertEqual(left.filter { $0.hasSuffix(".osm.pbf") }, [])
    }

    func testTheNodesOfEveryTileAreCounted() throws {
        let input = try extract("counts.osm.pbf", nodes: [(1, 100), (2, 200), (3, 4000)])
        let tiles = try TileOutput(
            inputs: SplitInputs([input]),
            nodes: try placed([input], in: sideBySide),
            plan: SplitPlan(),
            log: { _ in }
        ).write(sideBySide, to: directory, mapID: 500)
        XCTAssertEqual(tiles.map(\.nodes), [2, 1])
        XCTAssertEqual(tiles.map(\.mapID), ["500", "501"])
        XCTAssertEqual(tiles.map(\.area), sideBySide)
        for name in ["500.osm.pbf", "501.osm.pbf"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: path(name).path), name)
        }
    }

    func testNothingInTwoInputsIsWrittenTwice() throws {
        let relation = PBFRelation(
            id: 20,
            members: [.init(kind: 1, ref: 10, role: "")],
            tags: [("type", "route")]
        )
        let inputs = try ["a.osm.pbf", "b.osm.pbf"].map {
            try extract($0, nodes: [(1, 100), (2, 3900)], ways: [(10, [1, 2])], relations: [relation])
        }
        for tile in try splitTiles(inputs: inputs, areas: sideBySide) {
            XCTAssertEqual(tile.relations, [20])
            XCTAssertEqual(tile.written, 4)
        }
    }

    func testNodesOutOfOrderAreWrittenOnceFromSeveralInputsAndAsTheyAreFromOne() throws {
        func file(_ name: String, _ blocks: [[(id: Int64, lon: Int32)]]) throws -> URL {
            try nodeFile(name, blocks.map { $0.map { ($0.id, degrees(scaled(1024)), degrees(scaled($0.lon))) } })
        }
        // The first copy of each counts. Node 4 lies in the other tile in the 2nd file.
        let first = try file("a.osm.pbf", [[(3, 300)], [(1, 100), (3, 300), (4, 400)]])
        let second = try file("b.osm.pbf", [[(1, 100), (2, 200), (4, 3900)]])
        func written(_ inputs: [URL]) throws -> [[Int64]] {
            let tiles = try TileOutput(
                inputs: SplitInputs(inputs),
                nodes: try placed(inputs, in: sideBySide),
                plan: SplitPlan(),
                log: { _ in }
            ).write(sideBySide, to: directory, mapID: 700)
            return try tiles.map {
                var nodes = BlockNodes()
                try PBFReader(url: path("\($0.mapID).osm.pbf")).read(into: &nodes)
                return nodes.ids.sorted()
            }
        }
        XCTAssertEqual(try written([first, second]), [[1, 2, 3, 4], []])
        XCTAssertEqual(try written([second, first]), [[1, 2, 3], [4]])
        XCTAssertEqual(try written([first]), [[1, 3, 3, 4], []])
    }

    #if !os(Windows)
    /// Windows does not remove an open file.
    func testATileThatCannotBeFinishedTakesTheOthersWithIt() throws {
        let input = try extract("landing.osm.pbf", nodes: [(1, 100), (2, 3000)])
        let out = path("landing")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let output = TileOutput(
            inputs: SplitInputs([input]),
            nodes: try placed([input], in: sideBySide),
            plan: SplitPlan(),
            log: { _ in }
        )
        // The second tile loses the file it is being written to.
        let report = ProgressReport { _ in
            for name in (try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? []
            where name.hasPrefix("2.") && name.hasSuffix(".partial") {
                try? FileManager.default.removeItem(at: out.appendingPathComponent(name))
            }
        }
        XCTAssertThrowsError(try output.write(sideBySide, to: out, mapID: 1, report: report))
        let left = try FileManager.default.contentsOfDirectory(atPath: out.path)
        XCTAssertEqual(left.filter { $0.hasSuffix(".osm.pbf") }, [])
    }
    #endif
}
