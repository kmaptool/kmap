import XCTest

@testable import kmap

final class DensityReaderTests: SplitTestCase {
    func testAnInputWithoutABoxKeepsItsNodes() throws {
        func file(_ name: String, box: Bool, at lat: Double, ids: ClosedRange<Int64>) throws -> URL {
            let url = path(name)
            let writer = try PBFWriter(to: url)
            if box {
                writer.header(bbox: BBox(minLon: 9.9, minLat: lat - 0.1, maxLon: 10.1, maxLat: lat + 0.1))
            } else {
                writer.header()
            }
            writer.nodes(ids.map { PBFNode(id: $0, lat: lat, lon: 10, tags: []) })
            try writer.finish()
            return url
        }
        let boxed = try file("boxed.osm.pbf", box: true, at: 45, ids: 1...50)
        let open = try file("open.osm.pbf", box: false, at: 50, ids: 101...150)
        let areas = try read([boxed, open]).flatMap { try AreaCutter(density: $0, cap: 1_000_000).areas() }
        let fifty = MapUnits.of(50), ten = MapUnits.of(10)
        XCTAssertTrue(
            areas.contains { $0.minLat <= fifty && fifty < $0.maxLat && $0.minLon <= ten && ten < $0.maxLon },
            "\(areas)"
        )
    }

    /// Written across 180 deg, at 0,0, upside down.
    func testABoxWithoutGroundTakesNoNodesAway() throws {
        func file(
            _ name: String,
            box: (Double, Double, Double, Double),
            at lon: Double,
            ids: ClosedRange<Int64>
        ) throws
            -> URL
        {
            let url = path(name)
            let writer = try PBFWriter(to: url)
            writer.header(bbox: BBox(minLon: box.1, minLat: box.0, maxLon: box.3, maxLat: box.2))
            writer.nodes(ids.map { PBFNode(id: $0, lat: 10.5, lon: lon, tags: []) })
            try writer.finish()
            return url
        }
        let good = try file("good.osm.pbf", box: (10, 20, 11, 21), at: 20.5, ids: 1...3)
        for box in [(10.0, 177.0, 11.0, -178.0), (0, 0, 0, 0), (11, 178, 10, 179)] {
            let bad = try file("bad.osm.pbf", box: box, at: 178.5, ids: 11...15)
            var said: [String] = []
            for inputs in [[good, bad], [bad, good]] {
                XCTAssertEqual(try read(inputs) { said.append($0) }.reduce(0) { $0 + $1.total }, 8, "\(box)")
            }
            XCTAssertTrue(said.contains { $0.hasPrefix("bad.osm.pbf declares no ground") }, "\(said)")
        }
    }

    func testTheOutlineKeepsAMapAcross180OffTheOpenSea() throws {
        let input = path("fiji-tails.osm.pbf")
        let writer = try PBFWriter(to: input)
        writer.header(bbox: BBox(minLon: -180, minLat: -18, maxLon: 180, maxLat: -16))
        var nodes: [PBFNode] = []
        for i in 0..<40 {
            let lon = i < 20 ? -179.9 + Double(i) * 0.05 : 178.9 + Double(i - 20) * 0.05
            nodes.append(PBFNode(id: Int64(i + 1), lat: -17, lon: lon, tags: []))
        }
        // A sea border's tail, 20 deg west of the islands.
        for i in 0..<10 {
            nodes.append(PBFNode(id: Int64(100 + i), lat: -17, lon: 158 + Double(i), tags: []))
        }
        writer.nodes(nodes)
        try writer.finish()
        let out = directory.appendingPathComponent("fiji-tails")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let splitter = TileSplitter(
            options: .init(
                inputs: [input],
                outputDirectory: out,
                mapID: 63410001,
                maxNodes: 5,
                description: "a test map",
                areas: nil,
                outlines: [
                    BBox(minLon: 178, minLat: -18, maxLon: 180, maxLat: -16),
                    BBox(minLon: -180, minLat: -18, maxLon: -178, maxLat: -16)
                ]
            )
        ) { _ in }
        let areas = try splitter.run().map(\.area)

        XCTAssertFalse(areas.isEmpty)
        for area in areas {
            XCTAssertTrue(
                area.minLon >= MapUnits.of(178) || area.maxLon <= MapUnits.of(-178),
                "a tile over the open sea west of the islands"
            )
        }
    }

    func testTheCutTellsHowManyNodesItCounted() throws {
        let input = try extract("count.osm.pbf", nodes: [(1, 100), (2, 200), (3, 9000)])
        XCTAssertEqual(try read([input]).map(\.total), [2], "node 3 is outside the declared box")
    }

    func testAnOutlineStandsInOnlyForABoxRoundEveryLongitude() throws {
        let input = try extract("box.osm.pbf", nodes: [(1, 100), (2, 200)])
        let elsewhere = BBox(minLon: 50, minLat: 50, maxLon: 51, maxLat: 51)
        let density = try DensityReader(inputs: SplitInputs([input]), outlines: [elsewhere], log: { _ in }).read()
        XCTAssertEqual(density.map(\.total), [2])
    }

    func testRegionsFarApartAreCountedApartAndAnEmptyOneIsNoPart() throws {
        func region(_ name: String, at lon: Double, nodes: Int64) throws -> URL {
            let url = path(name)
            let writer = try PBFWriter(to: url)
            writer.header(bbox: BBox(minLon: lon, minLat: 10, maxLon: lon + 1, maxLat: 11))
            if nodes > 0 {
                writer.nodes((1...nodes).map { PBFNode(id: $0, lat: 10.5, lon: lon + 0.5, tags: []) })
            }
            try writer.finish()
            return url
        }
        let west = try region("west.osm.pbf", at: -70, nodes: 3), empty = try region("empty.osm.pbf", at: 0, nodes: 0)
        let east = try region("east.osm.pbf", at: 35, nodes: 5),
            beside = try region("beside.osm.pbf", at: 36.2, nodes: 2)
        XCTAssertEqual(try read([west, empty, east]).map(\.total).sorted(), [3, 5])
        XCTAssertEqual(try read([east, beside]).map(\.total), [7], "0.2 deg apart")
        XCTAssertEqual(try read([empty]).count, 0)
    }

    private func read(_ inputs: [URL], log: @escaping (String) -> Void = { _ in }) throws -> [DensityTable] {
        try DensityReader(inputs: SplitInputs(inputs), log: log).read()
    }

    /// A box may go on past 180 deg. One with its sides swapped is no box.
    func testABoxOver180HasTheGroundOfBothSides() throws {
        for (name, east) in [("past", 182.0), ("swapped", -178.0)] {
            let url = path("\(name).osm.pbf")
            let writer = try PBFWriter(to: url)
            writer.header(bbox: BBox(minLon: 178, minLat: 10, maxLon: east, maxLat: 11))
            writer.nodes([(1, 179.5), (2, -179.5), (3, -178.5)].map { PBFNode(id: $0, lat: 10.5, lon: $1, tags: []) })
            try writer.finish()
            let density = try DensityReader(inputs: SplitInputs([url]), log: { _ in }).read()
            XCTAssertEqual(density.map(\.total).reduce(0, +), 3, name)
        }
    }

    /// As rounding gives. The other side has no cells, and is no reason for a table round the earth.
    func testABoxThatEndsJustPast180HasOneSide() throws {
        let url = path("just-past.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: 178, minLat: 10, maxLon: 180.0000001, maxLat: 11))
        writer.nodes([PBFNode(id: 1, lat: 10.5, lon: 179.5, tags: [])])
        try writer.finish()
        var said: [String] = []
        let density = try DensityReader(inputs: SplitInputs([url]), log: { said.append($0) }).read()
        XCTAssertEqual(density.map(\.total), [1])
        XCTAssertEqual(said.filter { $0.hasPrefix("covers") }.count, 1, "\(said)")
    }
}
