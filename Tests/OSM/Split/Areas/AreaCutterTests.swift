import XCTest

@testable import kmap

final class AreaCutterTests: SplitTestCase {
    private func density(_ cells: [(lat: Int32, lon: Int32, count: Int)]) -> DensityTable {
        var density = NodeDensity()
        for cell in cells {
            for _ in 0..<cell.count {
                density.node(
                    id: 1,
                    lat: MapUnits.degrees(cell.lat << 11) + 0.001,
                    lon: MapUnits.degrees(cell.lon << 11) + 0.001,
                    tags: [],
                    block: OSMBlock()
                )
            }
        }
        return DensityTable(density)
    }

    /// Cells with their nodes, cut by a cutter whose cap never binds.
    private func cutter(_ cells: [(lat: Int32, lon: Int32, count: Int)], cap: Int = .max / 2) -> AreaCutter {
        AreaCutter(density: density(cells), cap: cap)
    }

    func testAWideEmptyStretchIsCutThrough() {
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        for lon in Int32(0)..<3 { cells.append((0, lon, 100)) }
        for lon in Int32(23)..<26 { cells.append((0, lon, 100)) }
        let c = cutter(cells), d = c.density
        let split = c.splitAcrossGap(d.occupied)
        XCTAssertNotNil(split)
        XCTAssertEqual(d.count(split!.lower), 300)
        XCTAssertEqual(d.count(split!.upper), 300)
    }

    func testANarrowGapIsLeftAlone() {
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        for lon in Int32(0)..<3 { cells.append((0, lon, 100)) }
        for lon in Int32(8)..<11 { cells.append((0, lon, 100)) }
        let c = cutter(cells), d = c.density
        XCTAssertNil(c.splitAcrossGap(d.occupied))
    }

    func testAGapAtTheEdgeIsMarginNotADivide() {
        // Cutting the margin would leave a side with nothing.
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        for lon in Int32(0)..<3 { cells.append((0, lon, 100)) }
        let c = cutter(cells)
        let wide = GridRect(minLat: 0, minLon: 0, maxLat: 1, maxLon: 41)
        XCTAssertNil(c.splitAcrossGap(wide))
    }

    func testTheGroundOfAnOrdinaryMapIsTheBoxRoundIt() {
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        for lon in Int32(0)..<3 { cells.append((0, lon, 100)) }
        for lon in Int32(23)..<26 { cells.append((4, lon, 100)) }
        let c = cutter(cells)
        let ground = c.ground()
        XCTAssertEqual(ground.count, 1)
        XCTAssertEqual(ground.first?.minLon, 0)
        XCTAssertEqual(ground.first?.maxLon, 26)
        XCTAssertEqual(ground.first?.maxLat, 5)
    }

    /// As Fiji.
    func testTheGroundOfAMapAcross180IsTheTwoSidesOfIt() {
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        for lon in Int32(-4094)..<(-4091) { cells.append((0, lon, 100)) }
        for lon in Int32(4090)..<4094 { cells.append((5, lon, 100)) }
        let c = cutter(cells), d = c.density
        let ground = c.ground()
        XCTAssertEqual(ground.count, 2)
        XCTAssertEqual(ground.map(\.minLon), [-4096, 4090])
        XCTAssertEqual(ground.map(\.maxLon), [-4091, 4096])
        XCTAssertEqual(ground.map(\.minLat), [0, 0], "both sides keep the map's rows")
        XCTAssertEqual(ground.map(\.maxLat), [6, 6])
        XCTAssertEqual(ground.map { d.count($0) }, [300, 400])
    }

    /// As Hawaii with Japan.
    func testSidesFarFrom180EndAtTheirNodes() {
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        for lon in Int32(-3600)..<(-3500) { cells.append((0, lon, 100)) }
        for lon in Int32(3000)..<3300 { cells.append((5, lon, 100)) }
        let c = cutter(cells)
        let ground = c.ground()
        XCTAssertEqual(ground.map(\.minLon), [-3600, 3000])
        XCTAssertEqual(ground.map(\.maxLon), [-3500, 3300])
    }

    func testSidesRunTo180OnlyWhereLessThanAGapIsLeft() {
        func edges(_ left: Int32) -> [Int32] {
            let ground = cutter([(0, -4096 + left, 1), (0, 4095, 1)]).ground()
            return [ground[0].minLon, ground[1].maxLon]
        }
        XCTAssertEqual(edges(15), [-4096, 4096])
        XCTAssertEqual(edges(16), [-4080, 4096])
    }

    func testASplitByShareLandsWhereTheNodesAre() {
        var cells: [(lat: Int32, lon: Int32, count: Int)] = []
        cells.append((0, 0, 500))
        cells.append((0, 1, 500))
        for lon in Int32(2)..<10 { cells.append((0, lon, 1)) }
        let c = cutter(cells), d = c.density
        let split = c.split(d.occupied, share: 0.5)
        XCTAssertNotNil(split)
        XCTAssertEqual(d.count(split!.lower) + d.count(split!.upper), 1008)
        XCTAssertGreaterThan(d.count(split!.lower), d.count(split!.upper))
    }

    func testASingleCellCannotBeSplit() {
        let c = cutter([(0, 0, 10)]), d = c.density
        XCTAssertNil(c.split(d.occupied, share: 0.5))
    }

    func testACellOverTheCapIsLeftWhole() throws {
        XCTAssertEqual(try cutter([(3, 3, 10)], cap: 3).areas().count, 1)
    }

    func testARunawaySplitIsRefused() {
        let cells = (0..<5000).map { (lat: Int32($0 / 100), lon: Int32($0 % 100), count: 1) }
        XCTAssertThrowsError(try cutter(cells, cap: 1).areas()) {
            guard case SplitTrouble.tooManyAreas = $0 else { return XCTFail("\($0)") }
        }
    }

    private func wideExtract(_ name: String, lons: [Int32]) throws -> URL {
        let url = path(name)
        let writer = try PBFWriter(to: url)
        let top = (lons.max() ?? 0) + MapUnits.grain
        writer.header(
            bbox: (
                minLat: degrees(0), minLon: degrees(0),
                maxLat: degrees(4096), maxLon: degrees(top)
            )
        )
        writer.nodes(
            lons.enumerated().map { (i, lon) in
                PBFWriter.Node(id: Int64(i + 1), lat: degrees(1024), lon: degrees(lon), tags: [])
            }
        )
        try writer.finish()
        return url
    }

    private func gaps(_ areas: [TileArea], step: Int32 = 512) -> Int {
        guard let first = areas.first else { return 0 }
        var minLat = first.minLat, minLon = first.minLon
        var maxLat = first.maxLat, maxLon = first.maxLon
        for a in areas {
            minLat = min(minLat, a.minLat); minLon = min(minLon, a.minLon)
            maxLat = max(maxLat, a.maxLat); maxLon = max(maxLon, a.maxLon)
        }
        var missing = 0
        var lat = minLat
        while lat < maxLat {
            var lon = minLon
            while lon < maxLon {
                if !areas.contains(where: { $0.contains(MapPoint(lat: lat, lon: lon)) }) { missing += 1 }
                lon += step
            }
            lat += step
        }
        return missing
    }

    func testTheTilesLeaveNoGroundToNoTile() throws {
        // 2 far clusters.
        var lons: [Int32] = []
        for i in 0..<10 { lons.append(Int32(i) * MapUnits.grain + 8) }
        for i in 30..<40 { lons.append(Int32(i) * MapUnits.grain + 8) }
        let input = try wideExtract("cover.osm.pbf", lons: lons)
        let out = directory.appendingPathComponent("cover")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let splitter = TileSplitter(
            options: .init(
                inputs: [input],
                outputDirectory: out,
                mapID: 63410001,
                maxNodes: 3,
                description: "a test map",
                areas: nil
            )
        ) { _ in }
        let areas = try splitter.run().tiles.map(\.area)

        XCTAssertGreaterThan(areas.count, 2, "the split did not divide anything")
        XCTAssertEqual(gaps(areas), 0, "ground inside the map's box belongs to no tile")
    }

    /// As Fiji's extract declares.
    func testAMapAcross180KeepsToEitherSideOfIt() throws {
        let input = path("fiji.osm.pbf")
        let writer = try PBFWriter(to: input)
        writer.header(bbox: (minLat: -18, minLon: -180, maxLat: -16, maxLon: 180))
        var nodes: [PBFWriter.Node] = []
        for i in 0..<40 {
            let lon = i < 20 ? -179.9 + Double(i) * 0.05 : 178.9 + Double(i - 20) * 0.05
            nodes.append(PBFWriter.Node(id: Int64(i + 1), lat: -17, lon: lon, tags: []))
        }
        writer.nodes(nodes)
        try writer.finish()
        let out = directory.appendingPathComponent("fiji")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let splitter = TileSplitter(
            options: .init(
                inputs: [input],
                outputDirectory: out,
                mapID: 63410001,
                maxNodes: 5,
                description: "a test map",
                areas: nil
            )
        ) { _ in }
        let tiles = try splitter.run().tiles
        let areas = tiles.map(\.area)

        let west = areas.filter { $0.maxLon <= MapUnits.of(-178) }
        let east = areas.filter { $0.minLon >= MapUnits.of(178) }
        XCTAssertEqual(west.count + east.count, areas.count, "a tile reaches round the planet")
        XCTAssertEqual(west.map(\.minLon).min(), MapUnits.of(-180))
        XCTAssertEqual(east.map(\.maxLon).max(), MapUnits.of(180))
        XCTAssertEqual(gaps(west), 0)
        XCTAssertEqual(gaps(east), 0)

        let seam = try XCTUnwrap(tiles.first { $0.area.maxLon == MapUnits.of(180) })
        let box = try XCTUnwrap(PBFReader(url: out.appendingPathComponent("\(seam.mapID).osm.pbf")).headerBBox())
        XCTAssertEqual(MapUnits.of(box.maxLon), MapUnits.eastmostEdge)
        XCTAssertLessThan(box.maxLon, 180)
    }

    func testNeighbouringTilesMeetRatherThanOverlapOrPartCompany() throws {
        let input = try wideExtract(
            "meet.osm.pbf",
            lons: (0..<24).map { Int32($0) * MapUnits.grain + 8 }
        )
        let out = directory.appendingPathComponent("meet")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let splitter = TileSplitter(
            options: .init(
                inputs: [input],
                outputDirectory: out,
                mapID: 63410001,
                maxNodes: 3,
                description: "a test map",
                areas: nil
            )
        ) { _ in }
        let areas = try splitter.run().tiles.map(\.area)

        XCTAssertGreaterThan(areas.count, 3)
        let west = areas.map(\.minLon).min()!
        for area in areas where area.minLon != west {
            XCTAssertTrue(
                areas.contains { $0.maxLon == area.minLon },
                "a tile starts at \(area.minLon) where none ends"
            )
        }
    }

    func testAGapPartsTheMapFromSixteenCellsOn() {
        XCTAssertNil(
            cutter([(0, 0, 1), (0, 16, 1)]).splitAcrossGap(GridRect(minLat: 0, minLon: 0, maxLat: 1, maxLon: 17))
        )
        let parted = cutter([(0, 0, 1), (0, 17, 1)]).splitAcrossGap(
            GridRect(minLat: 0, minLon: 0, maxLat: 1, maxLon: 18)
        )
        XCTAssertEqual(parted?.lower.maxLon, 9)
    }

    func testTheLargestCapDoesNotOverflow() throws {
        XCTAssertEqual(try cutter([(0, 0, 5), (0, 1, 5)], cap: .max).areas().count, 1)
    }

    /// Rows of 1 node to a cell.
    private func line(_ cells: Int32) -> [(lat: Int32, lon: Int32, count: Int)] {
        (0..<cells).map { (lat: 0, lon: $0, count: 1) }
    }

    func testNoMoreTilesAreCutThanTheNodesNeed() throws {
        for (cells, cap, tiles) in [(12, 4, 3), (12, 12, 1), (13, 12, 2), (10, 2, 5)] as [(Int32, Int, Int)] {
            XCTAssertEqual(try cutter(line(cells), cap: cap).areas().count, tiles, "\(cells) nodes by \(cap)")
        }
        XCTAssertEqual(
            try cutter(line(12), cap: 4).areas().map { GridRect(covering: $0).columns },
            [4, 4, 4],
            "an odd number of tiles is shared evenly"
        )
    }

    func testAHalfWithoutANodeMakesNoTile() throws {
        // Each end is cut again beside its only cell.
        let areas = try cutter([(0, 0, 6), (11, 9, 6)], cap: 3).areas().sorted { $0.minLat < $1.minLat }
        XCTAssertEqual(
            areas.map { GridRect(covering: $0) },
            [
                GridRect(minLat: 0, minLon: 0, maxLat: 1, maxLon: 1),
                GridRect(minLat: 11, minLon: 9, maxLat: 12, maxLon: 10)
            ]
        )
    }
}
