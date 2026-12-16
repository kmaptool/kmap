import XCTest

@testable import kmap

final class TileSplitterTests: SplitTestCase {
    private var grid: [TileArea] {
        let side = MapUnits.grain * 8
        return (0..<9).map { area($0 / 3 * side, $0 % 3 * side, ($0 / 3 + 1) * side, ($0 % 3 + 1) * side) }
    }

    func testTileNumbersRunOnFromTheOneGiven() throws {
        let input = try extract("ids.osm.pbf", nodes: [(1, 100), (2, 3000)])
        let result = try splitter(input, into: "ids", areas: sideBySide).run()
        XCTAssertEqual(result.map(\.mapID), ["63050001", "63050002"])
    }

    func testAnExtractWithNoNodesIsRefusedRatherThanSplitIntoNothing() throws {
        let input = try nodeFile("empty.osm.pbf", [])
        XCTAssertThrowsError(try splitter(input, into: "none").run()) {
            XCTAssertEqual($0 as? SplitTrouble, .empty)
        }
    }

    func testOptionsItCannotSplitByAreRefusedBeforeAnythingIsRead() throws {
        XCTAssertThrowsError(try splitter(path("absent.osm.pbf"), into: "refused", maxNodes: 0).run()) {
            XCTAssertEqual($0 as? SplitTrouble, .noRoomForNodes)
        }
    }

    func testAStopAskedForEndsTheSplitWithoutTiles() throws {
        let input = try extract("stop.osm.pbf", nodes: [(id: 1, lon: 100), (id: 2, lon: 3000)])
        XCTAssertThrowsError(try splitter(input, into: "stop", shouldStop: { true }).run()) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: path("stop").path), [])
    }

    func testAStopAskedForLaterStillEndsTheSplit() throws {
        let input = try extract("later.osm.pbf", nodes: [(id: 1, lon: 100), (id: 2, lon: 3000)])
        let reached = Locked(0.0)
        let splitter = try splitter(
            input,
            into: "later",
            progress: ProgressReport { at in reached.withLock { $0 = at } },
            shouldStop: { reached.withLock { $0 } > 0 }
        )
        XCTAssertThrowsError(try splitter.run()) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: path("later").path), [])
    }

    func testTheSplitReportsAllAlongToTheEnd() throws {
        let input = try extract(
            "progress.osm.pbf",
            nodes: [(id: 1, lon: 100), (id: 2, lon: 3000), (id: 3, lon: 3100)],
            ways: [(id: 10, refs: [1, 2, 3])]
        )
        let told = Locked<[Double]>([])
        _ = try splitter(
            input,
            into: "progress",
            progress: ProgressReport { at in told.withLock { $0.append(at) } }
        ).run()
        let heard = told.withLock { $0 }
        XCTAssertGreaterThan(heard.count, 8)
        XCTAssertEqual(heard.last ?? 0, 1, accuracy: 1e-9)
        XCTAssertTrue(heard.allSatisfy { $0 >= 0 && $0 <= 1 + 1e-9 })
    }

    /// A node on 180 deg is in the cell past it, and no box cuts that cell off.
    func testTheAreasItCutsAreTakenBack() throws {
        let input = try nodeFile("edge.osm.pbf", [(1...20).map { (Int64($0), 10, $0 % 2 == 0 ? 180 : 179.5) }])
        let cut = try splitter(input, into: "cut").run()
        XCTAssertGreaterThan(cut.map(\.area.maxLon).max() ?? 0, MapUnits.halfCircle)
        let again = try splitter(input, into: "again", areas: cut.map(\.area)).run()
        XCTAssertEqual(again.map(\.area), cut.map(\.area))
        XCTAssertEqual(again.map(\.nodes), cut.map(\.nodes))
    }

    func testAreasOffTheGridAreMovedOntoIt() throws {
        let input = try extract("off.osm.pbf", nodes: [(1, 100), (2, 3900)])
        let off = [
            area(0, 0, scaled(4096), scaled(2048) + 5), area(0, scaled(2048) + 5, scaled(4096), scaled(4096) - 9)
        ]
        let result = try splitter(input, into: "off", areas: off).run()
        XCTAssertEqual(result.map(\.area), sideBySide)
        XCTAssertEqual(result.map(\.nodes), [1, 1])
    }

    /// A ring of 2 ways across tiles 0 and 1 of a row of 3, ending 1000 units short of tile 2, and
    /// a wood just past the border of tiles 0 and 1.
    func testTheOverlapGivenReachesTheNodesAndTheRings() throws {
        let side = MapUnits.grain * 8
        let row = (0..<3).map { area(0, Int32($0) * side, side, Int32($0 + 1) * side) }
        let url = path("overlap.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        let points: [(Int32, Int32)] = [
            (side / 4, side / 2), (side / 4, side * 2 - 1000), (side / 2, side * 2 - 1000), (side / 2, side / 2),
            (side / 2, side + 500), (side / 2, side + 900), (side / 2 + 400, side + 900)
        ]
        writer.nodes(
            points.enumerated().map {
                PBFNode(id: Int64($0 + 1), lat: degrees($1.0), lon: degrees($1.1), tags: [])
            }
        )
        writer.ways([
            PBFWay(id: 10, refs: [1, 2, 3], tags: []), PBFWay(id: 11, refs: [3, 4, 1], tags: []),
            PBFWay(id: 12, refs: [5, 6, 7, 5], tags: [("natural", "wood")])
        ])
        writer.relations([
            PBFRelation(
                id: 20,
                members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "outer")],
                tags: [("type", "multipolygon")]
            )
        ])
        try writer.finish()
        for (overlap, wood, ring) in [(0, [1], [0, 1]), (2048, [0, 1], [0, 1, 2])] as [(Int32, [Int], [Int])] {
            let name = "overlap-\(overlap)"
            let tiles = try splitter(url, into: name, areas: row, shapeOverlap: overlap).run().map { tile in
                var reader = TileContentsReader()
                try PBFReader(url: path(name).appendingPathComponent("\(tile.mapID).osm.pbf")).read(into: &reader)
                return reader.tile
            }
            XCTAssertEqual(tiles.indices.filter { tiles[$0].ways[12] != nil }, wood, name)
            XCTAssertEqual(tiles.indices.filter { tiles[$0].relations.contains(20) }, ring, name)
        }
    }

    func testAsManyTilesAreCutAsAreWanted() throws {
        let input = try extract("many.osm.pbf", nodes: (1...400).map { (Int64($0), Int32($0 * 10)) })
        XCTAssertEqual(try splitter(input, into: "one").run().count, 1)
        XCTAssertGreaterThanOrEqual(try splitter(input, into: "four", leastTiles: 4).run().count, 4)
    }

    func testMoreTilesThanNumbersAreRefusedOnceTheyAreCounted() throws {
        let input = try extract("numbers.osm.pbf", nodes: (1...400).map { (Int64($0), Int32($0 * 10)) })
        XCTAssertNoThrow(try splitter(input, into: "last", mapID: 99_999_999).run())
        XCTAssertThrowsError(try splitter(input, into: "past", leastTiles: 4, mapID: 99_999_999).run()) {
            XCTAssertEqual($0 as? SplitTrouble, .noNumbers(from: 99_999_999))
        }
    }

    /// Nodes too far apart to share a tile, 1 to a tile.
    func testMoreTilesThanASplitCanNameAreRefusedOnceTheyAreCut() throws {
        var points: [(id: Int64, lat: Double, lon: Double)] = []
        for row in 0..<130 {
            for column in 0..<130 { points.append((Int64(points.count + 1), Double(row) - 65, Double(column) - 65)) }
        }
        let input = try nodeFile("sparse.osm.pbf", [points])
        XCTAssertThrowsError(try splitter(input, into: "sparse").run()) {
            XCTAssertEqual($0 as? SplitTrouble, .tooManyAreas(130 * 130, most: 16383))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: path("sparse").path), [])
    }

    func testNoTileReachesOverTheGroundBetweenFarRegions() throws {
        func region(_ name: String, at lon: Double, ids: ClosedRange<Int64>) throws -> URL {
            let url = path(name)
            let writer = try PBFWriter(to: url)
            writer.header(bbox: BBox(minLon: lon, minLat: 43, maxLon: lon + 3, maxLat: 45))
            writer.nodes(
                ids.map {
                    let step = Double($0 - ids.lowerBound) / Double(ids.count)
                    return PBFNode(id: $0, lat: 43.1 + step * 1.8, lon: lon + 0.1 + step * 2.8, tags: [])
                }
            )
            try writer.finish()
            return url
        }
        let inputs = try [
            region("far-east.osm.pbf", at: 32, ids: 301...500), region("far-west.osm.pbf", at: -73, ids: 1...200)
        ]
        let out = path("far")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for (maxNodes, leastTiles, count) in [(1_000_000, 1, 2...2), (60, 1, 8...10), (1_000_000, 4, 4...5)] {
            let tiles = try TileSplitter(
                options: SplitOptions(
                    inputs: inputs,
                    outputDirectory: out,
                    mapID: 1,
                    maxNodes: maxNodes,
                    leastTiles: leastTiles,
                    leastNodesPerTile: 1,
                    description: ""
                )
            ) { _ in }.run()
            XCTAssertTrue(count.contains(tiles.count), "\(tiles.count) tiles")
            XCTAssertEqual(tiles.reduce(0) { $0 + $1.nodes }, 400)
            for tile in tiles {
                let lons = MapUnits.degrees(tile.area.minLon)...MapUnits.degrees(tile.area.maxLon)
                XCTAssertTrue(lons.upperBound < -69.9 || lons.lowerBound > 31.9, "\(lons)")
            }
            for (a, b) in zip(tiles.map(\.area), tiles.map(\.area).dropFirst()) {
                XCTAssertTrue((a.minLat, a.minLon) < (b.minLat, b.minLon), "south to north, then west to east")
            }
        }
    }

    func testAreasItCutsOnARoundCoordinateAreNudged() throws {
        let cells = (0..<64).map { (id: Int64($0 + 1), lat: degrees(1000), lon: degrees(Int32($0) * 2048 + 1000)) }
        let cut = try splitter(nodeFile("even.osm.pbf", [cells]), into: "even", maxNodes: 32).run().map(\.area)
        XCTAssertEqual(cut, [area(0, 0, 2048, 33 * 2048), area(0, 33 * 2048, 2048, 64 * 2048)])
    }

    func testGivenAreasThatMeetOnARoundCoordinateAreNudged() throws {
        let round = Int32(1 << 16)
        let input = try nodeFile("round.osm.pbf", [[(1, degrees(1000), degrees(1000))]])
        let halves = [area(0, 0, 2048 * 8, round), area(0, round, 2048 * 8, round * 2)]
        let cut = try splitter(input, into: "round", areas: halves).run().map(\.area)
        XCTAssertEqual(cut, BoundaryNudge.offPowersOfTwo(halves))
        XCTAssertNotEqual(cut, halves)
    }

    /// All have an edge on 0 each way. The node at 0, 0 is within the overlap of all 4.
    func test4TilesThatMeetAtZeroKeepTheirCorners() throws {
        let side = MapUnits.grain * 8, far = degrees(side / 2)
        let quarters = [
            area(-side, -side, 0, 0), area(-side, 0, 0, side), area(0, -side, side, 0), area(0, 0, side, side)
        ]
        let input = try nodeFile(
            "zero.osm.pbf",
            [[(1, -far, -far), (2, -far, far), (3, far, -far), (4, far, far), (5, 0, 0)]]
        )
        let tiles = try splitter(input, into: "zero", areas: quarters).run()
        XCTAssertEqual(tiles.map(\.area), quarters)
        for (tile, nodes) in zip(tiles, [[1, 5], [2, 5], [3, 5], [4, 5]] as [Set<Int64>]) {
            let reader = PBFReader(url: path("zero").appendingPathComponent(tile.fileName))
            var contents = TileContentsReader()
            try reader.read(into: &contents)
            XCTAssertEqual(contents.tile.nodes, nodes, tile.mapID)
            let box = try XCTUnwrap(reader.headerBBox())
            let wanted = tile.area.bbox
            XCTAssertEqual([box.minLat, box.minLon], [wanted.minLat, wanted.minLon], tile.mapID)
            XCTAssertEqual([box.maxLat, box.maxLon], [wanted.maxLat, wanted.maxLon], tile.mapID)
        }
    }

    /// Objects of up to 3 versions, spread over 3 overlapping files.
    func testOverlappingFilesSplitAsTheirFirstCopiesWouldInOneFile() throws {
        var random = SplitMix64(state: 20_261_207)
        for round in 0..<60 {
            let files = (0..<Int.random(in: 2...3, using: &random)).map { _ in objects(using: &random) }
            var merged = SplitObjects()
            for file in files {
                merged.nodes.merge(file.nodes) { first, _ in first }
                merged.ways.merge(file.ways) { first, _ in first }
                merged.relations.merge(file.relations) { first, _ in first }
            }
            let urls = try files.enumerated().map { try write($1, to: "\(round)-\($0).osm.pbf") }
            let apart = try splitTiles(inputs: urls, areas: grid)
            let together = try splitTiles(inputs: [write(merged, to: "\(round).osm.pbf")], areas: grid)
            for (tile, (a, b)) in zip(apart, together).enumerated() {
                XCTAssertEqual(a.nodes, b.nodes, "nodes of tile \(tile) in round \(round)")
                XCTAssertEqual(a.lons, b.lons, "places in tile \(tile) in round \(round)")
                XCTAssertEqual(a.ways, b.ways, "ways of tile \(tile) in round \(round)")
                XCTAssertEqual(a.relations, b.relations, "relations of tile \(tile) in round \(round)")
                XCTAssertEqual(a.written, b.written, "repeats in tile \(tile) of round \(round)")
            }
        }
    }

    private func splitter(
        _ input: URL,
        into name: String,
        areas: [TileArea]? = nil,
        maxNodes: Int = 1_000_000,
        leastTiles: Int = 1,
        shapeOverlap: Int32 = TileOverlap.shape,
        mapID: Int = 63050001,
        progress: ProgressReport = .silent,
        shouldStop: @escaping () -> Bool = { false }
    ) throws -> TileSplitter {
        let out = path(name)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        return TileSplitter(
            options: SplitOptions(
                inputs: [input],
                outputDirectory: out,
                mapID: mapID,
                maxNodes: maxNodes,
                leastTiles: leastTiles,
                leastNodesPerTile: 1,
                description: "test",
                areas: areas,
                shapeOverlap: shapeOverlap
            ),
            progress: progress,
            shouldStop: shouldStop
        ) { _ in }
    }

    /// Some of 60 nodes, 30 ways and 12 relations, each in 1 of 3 versions, some beyond the map.
    private func objects(using random: inout SplitMix64) -> SplitObjects {
        var made = SplitObjects()
        let side = MapUnits.grain * 24
        func versions(_ id: Int64) -> SplitMix64 {
            SplitMix64(state: UInt64(id) &* 31 &+ UInt64.random(in: 0..<3, using: &random))
        }
        for id in Int64(1)...60 where Int.random(in: 0..<4, using: &random) > 0 {
            var version = versions(id)
            made.nodes[id] = MapPoint(
                lat: .random(in: -side / 4..<side * 5 / 4, using: &version),
                lon: .random(in: -side / 4..<side * 5 / 4, using: &version)
            )
        }
        for id in Int64(1)...30 where Int.random(in: 0..<4, using: &random) > 0 {
            var version = versions(100 + id)
            let refs = (0..<Int.random(in: 1...5, using: &version)).map { _ in Int64.random(in: 1...60, using: &version)
            }
            made.ways[id] = refs
        }
        for id in Int64(1)...12 where Int.random(in: 0..<4, using: &random) > 0 {
            var version = versions(200 + id)
            let type = ["multipolygon", "boundary", "restriction", "route"].randomElement(using: &version)!
            let members = (0..<Int.random(in: 1...4, using: &version)).map { _ -> PBFMember in
                let kind = Int32.random(in: 0...2, using: &version)
                let last: Int64 = kind == 0 ? 60 : kind == 1 ? 30 : 12
                return .init(kind: kind, ref: .random(in: 1...last, using: &version), role: "")
            }
            made.relations[id] = PBFRelation(id: id, members: members, tags: [("type", type)])
        }
        return made
    }

    private func write(_ objects: SplitObjects, to name: String) throws -> URL {
        let url = path(name)
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            objects.nodes.sorted { $0.key < $1.key }.map {
                PBFNode(
                    id: $0.key,
                    lat: MapUnits.degrees($0.value.lat),
                    lon: MapUnits.degrees($0.value.lon),
                    tags: []
                )
            }
        )
        writer.ways(
            objects.ways.sorted { $0.key < $1.key }.map { PBFWay(id: $0.key, refs: $0.value, tags: []) }
        )
        writer.relations(objects.relations.values.sorted { $0.id < $1.id })
        try writer.finish()
        return url
    }

    func testTheMembersOfARelationKeepTheirRoles() throws {
        let members = [PBFMember(kind: 1, ref: 10, role: "outer"), PBFMember(kind: 1, ref: 11, role: "inner")]
        let input = try extract(
            "roles.osm.pbf",
            nodes: [(1, 1000), (2, 3000)],
            ways: [(10, [1, 2]), (11, [1, 2])],
            relations: [PBFRelation(id: 20, members: members, tags: [("type", "multipolygon")])]
        )
        for tile in try splitTiles(inputs: [input], areas: sideBySide) {
            XCTAssertEqual(tile.roles, [20: ["outer", "inner"]])
        }
    }
}
