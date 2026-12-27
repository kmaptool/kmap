import XCTest

@testable import kmap

/// A cell across a cliff is the average of its top and bottom, so a summit at the edge is too low.
final class BurnPeaksTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")
    private let side = 3601

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-peaks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func tile(_ name: String, height: Int16 = 1000) throws -> URL {
        try HGTFixture.constant(height, at: directory.appendingPathComponent(name))
    }

    private func extract(
        _ peaks: [(lat: Double, lon: Double, ele: String, name: String)]
    )
        throws -> URL
    {
        let url = directory.appendingPathComponent("peaks.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            peaks.enumerated().map { index, peak in
                PBFNode(
                    id: Int64(index + 1),
                    lat: peak.lat,
                    lon: peak.lon,
                    tags: [
                        ("natural", "peak"), ("ele", peak.ele),
                        ("name", peak.name)
                    ]
                )
            }
        )
        try writer.finish()
        return url
    }

    private func burn(
        _ peaks: [(lat: Double, lon: Double, ele: String, name: String)],
        tileName: String,
        height: Int16 = 1000
    ) throws -> BurnPeaksReport {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try HGTFixture.constant(height, at: hgt.appendingPathComponent(tileName))
        return try BurnPeaks(
            extracts: [try extract(peaks)],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
    }

    /// A cache may be on another disk.
    func testTheTilesOfALinkedFolderAreFound() throws {
        let real = directory.appendingPathComponent("disk"), link = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try HGTFixture.constant(1000, at: real.appendingPathComponent("N44E034.hgt"))
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let peak = (lat: 44.5, lon: 34.5, ele: "1040", name: "A")
        let report = try BurnPeaks(
            extracts: [try extract([peak])],
            tiles: BurnPeaks.tiles(in: link, to: directory.appendingPathComponent("out"))
        )
        .run()
        XCTAssertEqual(report.raised, 1)
    }

    /// Raised in 1 tile only, the contours of the 2 tiles would not meet at the edge.
    func testASummitByTheEdgeRaisesTheNeighboursSideToo() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N44E033.hgt"))
        try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N45E033.hgt"))
        let lat = 45 - 1 / Double(side - 1)
        let out = directory.appendingPathComponent("out")
        let report = try BurnPeaks(
            extracts: [try extract([(lat, 33.5, "1040", "Edge")])],
            tiles: BurnPeaks.tiles(in: hgt, to: out)
        ).run()
        XCTAssertEqual(Set(report.written), ["N44E033.hgt", "N45E033.hgt"])
        let north = out.appendingPathComponent("N45E033.hgt")
        XCTAssertEqual(try sample(north, side - 1, centre), 1040, "the shared row")
        XCTAssertEqual(try sample(north, side - 2, centre), 1000, "past the ring")
        XCTAssertEqual(try sample(out.appendingPathComponent("N44E033.hgt"), 0, centre), 1040)
    }

    /// The neighbour has a summit of its own, written before.
    func testASummitByTheEdgeKeepsThoseOfTheNeighbour() throws {
        let hgt = directory.appendingPathComponent("hgt"), out = directory.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        for name in ["N44E033.hgt", "N45E033.hgt"] {
            try HGTFixture.constant(1000, at: hgt.appendingPathComponent(name))
        }
        let edge = (45 - 1 / Double(side - 1), 33.5, "1040", "Edge"), own = (45.5, 33.5, "1030", "Own")
        _ = try BurnPeaks(extracts: [try extract([edge, own])], tiles: BurnPeaks.tiles(in: hgt, to: out)).run()
        let north = out.appendingPathComponent("N45E033.hgt")
        XCTAssertEqual(try sample(north, side - 1, centre), 1040)
        XCTAssertEqual(try sample(north, centre, centre), 1030)
    }

    /// The column at 180 E is W180's column 0: a summit beside it raises both tiles.
    func testASummitByTheAntimeridianRaisesTheTileAcrossIt() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N64E179.hgt"))
        try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N64W180.hgt"))
        let lon = 180 - 1 / Double(side - 1)
        let out = directory.appendingPathComponent("out")
        let report = try BurnPeaks(
            extracts: [try extract([(64.5, lon, "1040", "Edge")])],
            tiles: BurnPeaks.tiles(in: hgt, to: out)
        ).run()
        XCTAssertEqual(Set(report.written), ["N64E179.hgt", "N64W180.hgt"])
        let east = out.appendingPathComponent("N64W180.hgt")
        XCTAssertEqual(try sample(east, centre, 0), 1040, "the shared column")
        XCTAssertEqual(try sample(east, centre, 1), 1000, "past the ring")
    }

    /// A summit on a sea cell is misplaced and raises nothing.
    func testTheSeaIsNeverRaised() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        // Land west of the middle column, sea from it east.
        _ = try HGTFixture.rows(at: hgt.appendingPathComponent("N44E033.hgt")) { _ in
            (0..<self.side).map { $0 < self.centre ? 50 : 0 }
        }
        let step = 1 / Double(side - 1)
        let out = directory.appendingPathComponent("out")
        let coast = try BurnPeaks(
            extracts: [try extract([(44.5, 33.5 - step, "60", "Cape")])],
            tiles: BurnPeaks.tiles(in: hgt, to: out)
        ).run()
        XCTAssertEqual(coast.raised, 1)
        let tile = out.appendingPathComponent("N44E033.hgt")
        XCTAssertEqual(try sample(tile, centre, centre - 1), 60)
        XCTAssertEqual(try sample(tile, centre, centre), 0, "the sea beside it")

        // Far from the land, and beside it.
        for lon in [33.6, 33.5] {
            let wet = try BurnPeaks(
                extracts: [try extract([(44.5, lon, "55", "Rock")])],
                tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out2"))
            ).run()
            XCTAssertEqual(wet.raised, 0, "\(lon)")
        }
    }

    /// As by the Caspian. The first summit is a cell from the edge that the second is on.
    func testGroundRaisedTo0IsNoSea() throws {
        let hgt = directory.appendingPathComponent("hgt"), out = directory.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        for name in ["N44E033.hgt", "N44E034.hgt"] {
            try HGTFixture.constant(-20, at: hgt.appendingPathComponent(name))
        }
        let peaks = [(44.5, 34 - 1 / Double(side - 1), "0", "Low"), (44.5, 34.0, "20", "High")]
        _ = try BurnPeaks(extracts: [try extract(peaks)], tiles: BurnPeaks.tiles(in: hgt, to: out)).run()
        let west = out.appendingPathComponent("N44E033.hgt"), east = out.appendingPathComponent("N44E034.hgt")
        XCTAssertEqual(try (-2...0).map { try sample(west, centre, side - 1 + $0) }, [0, 20, 20])
        XCTAssertEqual(try (0...2).map { try sample(east, centre, $0) }, [20, 20, -20])
    }

    /// As by the Caspian.
    func testLandBelowTheSeaIsRaised() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        _ = try HGTFixture.rows(at: hgt.appendingPathComponent("N44E033.hgt")) { _ in
            [Int16](repeating: -20, count: self.side)
        }
        let out = directory.appendingPathComponent("out")
        let low = try BurnPeaks(
            extracts: [try extract([(44.5, 33.5, "-5", "Mound")])],
            tiles: BurnPeaks.tiles(in: hgt, to: out)
        ).run()
        XCTAssertEqual(low.raised, 1)
        XCTAssertEqual(try sample(out.appendingPathComponent("N44E033.hgt"), centre, centre), -5)
        XCTAssertEqual(try sample(out.appendingPathComponent("N44E033.hgt"), centre - 1, centre), -5, "the ring too")
    }

    func testASummitAboveItsCellIsRaisedToWhatOSMSays() throws {
        let report = try burn([(44.5, 33.5, "1040", "Peak")], tileName: "N44E033.hgt")
        XCTAssertEqual(report.peaks, 1)
        XCTAssertEqual(report.raised, 1)
        XCTAssertEqual(report.gains, [40])
        XCTAssertEqual(report.cells, 9)
        XCTAssertEqual(report.written, ["N44E033.hgt"])
    }

    /// The row and column of 44.5, 33.5 in N44E033.
    private let centre = 1800

    private func sample(_ url: URL, _ row: Int, _ column: Int) throws -> Int16 {
        let data = try Data(contentsOf: url)
        let at = (row * side + column) * 2
        return Int16(bitPattern: UInt16(data[at]) << 8 | UInt16(data[at + 1]))
    }

    /// Returns the written tile.
    private func burn(
        onto make: (URL) throws -> Void,
        _ peaks: [(lat: Double, lon: Double, ele: String, name: String)],
        only cells: Set<DegreeCell>? = nil
    ) throws -> (report: BurnPeaksReport, tile: URL) {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try make(hgt)
        let out = directory.appendingPathComponent("out")
        var burn = BurnPeaks(extracts: [try extract(peaks)], tiles: BurnPeaks.tiles(in: hgt, to: out))
        if let cells { burn.tiles = burn.tiles.filter { cells.contains($0.key) } }
        return (try burn.run(), out.appendingPathComponent("N44E033.hgt"))
    }

    func testTheRingAroundTheSummitIsRaisedWithIt() throws {
        // All the cells the receiver interpolates from.
        let (_, tile) = try burn(
            onto: { try HGTFixture.constant(1000, at: $0.appendingPathComponent("N44E033.hgt")) },
            [(44.5, 33.5, "1040", "Peak")]
        )
        for row in centre - 1...centre + 1 {
            for column in centre - 1...centre + 1 {
                XCTAssertEqual(try sample(tile, row, column), 1040, "\(row),\(column)")
            }
        }
        XCTAssertEqual(try sample(tile, centre - 2, centre), 1000)
        XCTAssertEqual(try sample(tile, centre, centre + 2), 1000)
    }

    func testACliffBesideTheSummitIsLiftedToIt() throws {
        // The cell below the cliff lowers the interpolated height at the edge.
        let (report, tile) = try burn(
            onto: { hgt in
                try HGTFixture.rows(at: hgt.appendingPathComponent("N44E033.hgt")) { _ in
                    (0..<self.side).map { $0 > self.centre ? Int16(500) : Int16(1000) }
                }
            },
            [(44.5, 33.5, "1030", "Edge")]
        )
        XCTAssertEqual(report.raised, 1)
        XCTAssertEqual(report.cells, 9)
        XCTAssertEqual(report.gains, [30])
        XCTAssertEqual(try sample(tile, centre, centre + 1), 1030, "the face cell")
        XCTAssertEqual(try sample(tile, centre, centre + 2), 500)
    }

    func testASummitAlreadyAtItsHeightStillLiftsTheRing() throws {
        let (report, _) = try burn(
            onto: { hgt in
                try HGTFixture.rows(at: hgt.appendingPathComponent("N44E033.hgt")) { row in
                    var heights = [Int16](repeating: 1000, count: self.side)
                    if row == self.centre { heights[self.centre] = 1040 }
                    return heights
                }
            },
            [(44.5, 33.5, "1040", "Peak")]
        )
        XCTAssertEqual(report.raised, 1)
        XCTAssertEqual(report.already, 0)
        XCTAssertEqual(report.cells, 8)
        XCTAssertTrue(report.gains.isEmpty)
    }

    /// The squares of 2 summits 2 cells apart share a column of 3.
    func testACellRaisedForEachOf2SummitsIsCountedOnce() throws {
        let beside = 33.5 + 2 / Double(side - 1)
        let report = try burn([(44.5, 33.5, "1030", "Low"), (44.5, beside, "1040", "High")], tileName: "N44E033.hgt")
        XCTAssertEqual(report.raised, 2)
        XCTAssertEqual(report.cells, 15)
    }

    func testAVoidInTheRingIsLeftAlone() throws {
        let (report, tile) = try burn(
            onto: { hgt in
                try HGTFixture.rows(at: hgt.appendingPathComponent("N44E033.hgt")) { row in
                    var heights = [Int16](repeating: 1000, count: self.side)
                    if row == self.centre { heights[self.centre + 1] = -32768 }
                    return heights
                }
            },
            [(44.5, 33.5, "1040", "Peak")]
        )
        XCTAssertEqual(report.cells, 8)
        XCTAssertEqual(try sample(tile, centre, centre + 1), -32768)
    }

    func testSummitsFromEveryExtractAreBurned() throws {
        let first = try extract([(44.5, 33.5, "1040", "Here")])
        let more = directory.appendingPathComponent("more.osm.pbf")
        let writer = try PBFWriter(to: more)
        writer.header()
        writer.nodes([
            PBFNode(
                id: 9,
                lat: 44.6,
                lon: 33.6,
                tags: [("natural", "peak"), ("ele", "1050")]
            )
        ])
        try writer.finish()
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N44E033.hgt"))
        let report = try BurnPeaks(
            extracts: [first, more],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.peaks, 2)
        XCTAssertEqual(report.raised, 2)
        XCTAssertEqual(report.gains.sorted(), [40, 50])
    }

    func testOnlyTheTilesAskedForAreWritten() throws {
        let (report, _) = try burn(
            onto: { hgt in
                try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N44E033.hgt"))
                try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N44E034.hgt"))
            },
            [(44.5, 33.5, "1040", "Here"), (44.5, 34.5, "1040", "There")],
            only: [cell(44, 33)]
        )
        XCTAssertEqual(report.written, ["N44E033.hgt"])
        XCTAssertEqual(report.raised, 1)
        XCTAssertEqual(report.outside, 1)
    }

    func testASummitInTheSouthernAndWesternHemispheresIsFoundToo() throws {
        let report = try burn([(-33.4, -70.6, "1040", "Peak")], tileName: "S34W071.hgt")
        XCTAssertEqual(report.raised, 1, "the southern hemisphere was not found")
        XCTAssertEqual(report.outside, 0)
    }

    func testASummitLowerThanItsCellIsLeftAlone() throws {
        // Lowering the cell would dig a pit at the summit.
        let report = try burn([(44.5, 33.5, "980", "Peak")], tileName: "N44E033.hgt")
        XCTAssertEqual(report.already, 1)
        XCTAssertEqual(report.raised, 0)
        XCTAssertTrue(report.written.isEmpty)
    }

    func testASummitThatDisagreesWithTheTerrainIsRefused() throws {
        // A rise past the tolerance is taken for a wrong tag.
        let report = try burn([(44.5, 33.5, "1200", "Wrong")], tileName: "N44E033.hgt")
        XCTAssertEqual(report.raised, 0)
        XCTAssertEqual(report.rejected.count, 1)
        XCTAssertEqual(report.rejected.first?.why, "disagrees with the terrain")
    }

    func testASummitOnATileTheBuildDoesNotHaveIsCounted() throws {
        let report = try burn([(10.5, 20.5, "1040", "Elsewhere")], tileName: "N44E033.hgt")
        XCTAssertEqual(report.outside, 1)
        XCTAssertEqual(report.raised, 0)
    }

    func testANodeThatIsNotASummitIsIgnored() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        _ = try tile("N44E033.hgt")
        try FileManager.default.moveItem(
            at: directory.appendingPathComponent("N44E033.hgt"),
            to: hgt.appendingPathComponent("N44E033.hgt")
        )
        let url = directory.appendingPathComponent("other.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(
                id: 1,
                lat: 44.5,
                lon: 33.5,
                tags: [("natural", "tree"), ("ele", "1040")]
            )
        ])
        try writer.finish()
        let report = try BurnPeaks(
            extracts: [url],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.peaks, 0)
    }

    func testASummitWithOnlyFeetIsBurnedInMetres() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try HGTFixture.constant(1000, at: hgt.appendingPathComponent("N44W111.hgt"))
        let url = directory.appendingPathComponent("feet.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(
                id: 1,
                lat: 44.5,
                lon: -110.5,
                tags: [("natural", "peak"), ("ele:ft", "3400")]
            ),
            // `ele` has priority over `ele:ft`.
            PBFNode(
                id: 2,
                lat: 44.6,
                lon: -110.6,
                tags: [("natural", "peak"), ("ele", "1010"), ("ele:ft", "9000")]
            )
        ])
        try writer.finish()
        let report = try BurnPeaks(
            extracts: [url],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.peaks, 2)
        XCTAssertEqual(report.raised, 2)
        // Over the 1000 m of the tile: 3400 ft is 1036.32 m, and `ele` is 1010 m.
        XCTAssertEqual(report.gains.sorted(), [10, 36])
    }

    func testAVolcanoCountsAsASummit() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        _ = try tile("N44E033.hgt")
        try FileManager.default.moveItem(
            at: directory.appendingPathComponent("N44E033.hgt"),
            to: hgt.appendingPathComponent("N44E033.hgt")
        )
        let url = directory.appendingPathComponent("volcano.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(
                id: 1,
                lat: 44.5,
                lon: 33.5,
                tags: [("natural", "volcano"), ("ele", "1040")]
            )
        ])
        try writer.finish()
        let report = try BurnPeaks(
            extracts: [url],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.peaks, 1)
        XCTAssertEqual(report.raised, 1)
    }

    func testHalfAMetreRoundsUpwards() throws {
        // Not to the nearest even number.
        let report = try burn([(44.5, 33.5, "1040.5", "Peak")], tileName: "N44E033.hgt")
        XCTAssertEqual(report.gains, [41])
    }

    /// Without summits there is no tile, and so no check between tiles.
    func testAStopIsHeardWhileTheExtractIsRead() throws {
        let folder = try scratchFolder(), extract = folder.appendingPathComponent("a.osm.pbf")
        let writer = try PBFWriter(to: extract)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 1, lon: 1, tags: [])])
        try writer.finish()
        var burn = BurnPeaks(
            extracts: [extract],
            tiles: BurnPeaks.tiles(in: folder, to: folder.appendingPathComponent("out"))
        )
        XCTAssertNoThrow(try burn.run())
        burn.shouldStop = { true }
        XCTAssertThrowsError(try burn.run()) { XCTAssertTrue($0 is CancellationError) }
    }

    private func fold(_ names: [String], _ row: (String, Int) -> Int16) throws -> URL {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        for name in names {
            try HGTFixture.rowConstant(at: hgt.appendingPathComponent(name + ".hgt")) { row(name, $0) }
        }
        return hgt
    }

    /// The ground falls by 40 m a row to the north and the south, by 400 m within 300 m.
    private func ridge(_ row: Int) -> Int16 { Int16(1000 - 40 * min(20, abs(row - (side - 1) / 2))) }

    private func raised(
        _ ele: Double,
        lat: Double = 44.5,
        over tiles: [DegreeCell: (source: URL, copy: URL)],
        threshold: Double? = nil,
        radius: Double? = nil
    ) throws -> Int {
        var burn = BurnPeaks(extracts: [], tiles: tiles)
        burn.threshold = threshold
        if let radius { burn.radius = radius }
        return try burn.run(summits: [Summit(lat: lat, lon: 33.5, ele: ele, name: "")]).raised
    }

    /// The elevation cuts off a sharp summit by up to half the relief.
    func testASharpSummitIsRaised() throws {
        let hgt = try fold(["N44E033"]) { _, row in ridge(row) }
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        for (ele, isRaised) in [(1060.0, true), (1190, true), (1210, false)] {
            XCTAssertEqual(try raised(ele, over: tiles), isRaised ? 1 : 0, "\(ele)")
        }
        XCTAssertEqual(try raised(1190, over: tiles, threshold: 60), 0, "a limit asked for is the limit")
        XCTAssertEqual(try raised(1190, over: tiles, threshold: 190), 1)
    }

    /// A hole in high ground is no valley.
    func testAHoleIsNoRelief() throws {
        for hole in [Int16(0), -32768] {
            let hgt = try fold(["N44E033"]) { _, row in row == (side - 1) / 2 + 8 ? hole : 2000 }
            let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
            XCTAssertEqual(try raised(2060, over: tiles), 1)
            XCTAssertEqual(try raised(2100, over: tiles), 0, "\(hole)")
        }
    }

    /// Within 400 m the ground falls by 520 m.
    func testTheReliefIsOfAWiderRadiusToo() throws {
        let hgt = try fold(["N44E033"]) { _, row in ridge(row) }
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try raised(1240, over: tiles, radius: 200), 0)
        XCTAssertEqual(try raised(1240, over: tiles, radius: 400), 1)
    }

    /// The top is 7 rows from the node.
    func testAMisplacedSummitIsNotSharp() throws {
        let hgt = try fold(["N44E033"]) { _, row in ridge(row) }
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        let slope = 44.5 + 7 / Double(side - 1)
        for ele in [1000.0, 1060, 1070, 1200] {
            XCTAssertEqual(try raised(ele, lat: slope, over: tiles), 0, "\(ele)")
        }
    }

    /// The top is 5 rows from the first node and 3 from the second, which is within the radius.
    func testAMisplacedSummitIsNotRaisedFar() throws {
        let hgt = try fold(["N44E033"]) { _, row in ridge(row) }
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        for (rows, ele, isRaised) in [(5.0, 1000.0, false), (5, 970, true), (3, 1000, true), (3, 930, false)] {
            let lat = 44.5 + rows / Double(side - 1)
            XCTAssertEqual(try raised(ele, lat: lat, over: tiles), isRaised ? 1 : 0, "\(rows) \(ele)")
        }
        XCTAssertEqual(try raised(1000, lat: 44.5 + 5 / Double(side - 1), over: tiles, threshold: 60), 1)
    }

    /// By up to 60 m, wherever the node is.
    func testASmallRaiseNeedsNoProof() throws {
        let gentle = try fold(["N44E033"]) { _, row in Int16(1000 - 5 * min(20, abs(row - (side - 1) / 2))) }
        let tiles = BurnPeaks.tiles(in: gentle, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try raised(1000, lat: 44.5 + 6 / Double(side - 1), over: tiles), 1)
    }

    /// The top is 7 rows from the node, and what is cut off there is 6 times the fall of a row.
    func testARaiseThatNeedsNoProofIsOf60Metres() throws {
        for (fall, isRaised) in [(10, true), (11, false)] {
            let hgt = try fold(["N44E033"]) { _, row in Int16(1000 - fall * min(20, abs(row - (side - 1) / 2))) }
            let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
            XCTAssertEqual(try raised(1000, lat: 44.5 + 7 / Double(side - 1), over: tiles), isRaised ? 1 : 0)
        }
    }

    /// The receiver interpolates there. The row of the node is a cleft, and the top is 5 rows away.
    func testWhatIsCutOffIsOfTheRingOfTheNode() throws {
        let middle = (side - 1) / 2
        let hgt = try fold(["N44E033"]) { _, row in row == middle ? 930 : row == middle + 5 ? 1000 : 970 }
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try raised(1000, over: tiles), 1)
    }

    /// The relief is of 60 m, and the summit 50 m above it.
    func testTheUsualLimitDoesNotDependOnTheRelief() throws {
        let step = try fold(["N44E033"]) { _, row in row < (side - 1) / 2 - 2 ? 1000 : 940 }
        let tiles = BurnPeaks.tiles(in: step, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try raised(1050, over: tiles), 1)
        XCTAssertEqual(try raised(1070, over: tiles), 0)
    }

    /// The ground beside it rises by up to half of what is cut off.
    func testASummitOnALevelRidgeIsSharp() throws {
        for (higher, isRaised) in [(Int16(15), true), (49, true), (51, false)] {
            let hgt = try fold(["N44E033"]) { _, row in row == (side - 1) / 2 + 6 ? 1000 + higher : ridge(row) }
            let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
            XCTAssertEqual(try raised(1100, over: tiles), isRaised ? 1 : 0, "\(higher)")
        }
    }

    /// The ground is level but for 1 row in the reach of the relief.
    func testAVoidIsNoRelief() throws {
        for (depth, isRaised) in [(Int16(-32768), false), (700, true)] {
            let hgt = try fold(["N44E033"]) { _, row in row == (side - 1) / 2 + 6 ? depth : 1000 }
            let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
            XCTAssertEqual(try raised(1100, over: tiles), isRaised ? 1 : 0)
        }
    }

    /// The ground falls past the seam, or away from it.
    func testTheReliefIsOfBothTilesAtASeam() throws {
        let edge = 45 - 1 / Double(side - 1)
        let away = try fold(["N44E033", "N45E033"]) { name, row in name == "N45E033" || row < 7 ? 1000 : 700 }
        let near = BurnPeaks.tiles(in: away, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try raised(1140, lat: edge, over: near), 1)
        let hgt = try fold(["N44E033", "N45E033"]) { name, row in
            name == "N44E033" || row > side - 5 ? 1000 : 700
        }
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try raised(1140, lat: edge, over: tiles), 1)
        XCTAssertEqual(try raised(1140, lat: edge, over: tiles.filter { $0.key.name == "N44E033" }), 0)
    }

    /// Whichever of 2 near summits comes first.
    func testASummitIsJudgedByTheGroundAsMeasured() throws {
        let step = 1 / Double(side - 1), hgt = try fold(["N44E033"]) { _, _ in 1000 }
        for (at, highSide) in [1.0, -1].enumerated() {
            let near = (44.5, 33.5, "1055", "Low"), far = (44.5 + highSide * step, 33.5, "1110", "High")
            let out = directory.appendingPathComponent("out\(at)")
            let report = try BurnPeaks(
                extracts: [try extract([near, far])],
                tiles: BurnPeaks.tiles(in: hgt, to: out)
            ).run()
            XCTAssertEqual(report.raised, 1)
            XCTAssertEqual(report.rejected.map(\.name), ["High"])
        }
    }

    /// The slope goes on up over the seam.
    func testTheGroundOfTheNextTileCounts() throws {
        let last = side - 1
        let hgt = try fold(["N44E033", "N45E033"]) { name, row in
            name == "N44E033" || row == last ? 1000 : row >= last - 3 ? 1090 : 1200
        }
        let summit = (45 - 1 / Double(last), 33.5, "1095", "Edge"), extract = try extract([summit])
        let tiles = BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        XCTAssertEqual(try BurnPeaks(extracts: [extract], tiles: tiles).run().raised, 1)
        let alone = tiles.filter { $0.key.name == "N44E033" }
        XCTAssertEqual(try BurnPeaks(extracts: [extract], tiles: alone).run().rejected.first?.terrain, 1000)
    }

    func testAStopIsHeardBetweenTheNeighbours() throws {
        let hgt = try fold(["N44E033", "N45E033"]) { _, _ in 1000 }
        let out = directory.appendingPathComponent("out"), summit = (45 - 1 / Double(side - 1), 33.5, "1040", "Edge")
        var burn = BurnPeaks(extracts: [try extract([summit])], tiles: BurnPeaks.tiles(in: hgt, to: out))
        let summits = try SummitScan.summits(in: burn.extracts, shouldStop: { false })
        var asked = 0
        burn.shouldStop = {
            asked += 1
            return asked == 2
        }
        XCTAssertThrowsError(try burn.run(summits: summits)) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(FileTools.contents(of: out).map(\.lastPathComponent), ["N44E033.hgt"])
    }

    /// 60 N has 2 times the columns for the same metres.
    func testTheRadiusIsInMetresOfTheLatitude() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        for (name, columns) in [("N00E033", 4), ("N60E033", 7)] {
            try HGTFixture.rows(at: hgt.appendingPathComponent(name + ".hgt")) { _ in
                (0..<self.side).map { $0 == self.centre + columns ? 1100 : 1000 }
            }
        }
        let summits = [(0.5, 33.5, "1100", "South"), (60.5, 33.5, "1100", "North")]
        let report = try BurnPeaks(
            extracts: [try extract(summits)],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.raised, 2)
    }

    /// 3 arc-seconds south of the seam and 1 north of it, or the other way round.
    func testTheSeamOf2GridsIsRaisedAlikeInBoth() throws {
        let hgt = try scratchFolder(), out = try scratchFolder(), coarse = 1201
        let flat = [UInt8](Data((0..<coarse * coarse).flatMap { _ in [UInt8(1000 >> 8), UInt8(1000 & 0xFF)] }))
        for (fine, rough, side) in [("N45E033", "N44E033", -1.0), ("N44E033", "N45E033", 1)] {
            try HGTFixture.constant(1000, at: hgt.appendingPathComponent(fine + ".hgt"))
            try Data(flat).write(to: hgt.appendingPathComponent(rough + ".hgt"))
            for inFine in [false, true] {
                let lat = 45 + side * (inFine ? -1 : 1) * 1 / 3600, lon = 33.5 + 1.0 / 3600
                _ = try BurnPeaks(
                    extracts: [try extract([(lat, lon, "1040", "Edge")])],
                    tiles: BurnPeaks.tiles(in: hgt, to: out)
                ).run()
                func raised(_ name: String, _ columns: Int, north: Bool) throws -> [Double] {
                    let tile = try SummitTile(
                        out.appendingPathComponent(name + ".hgt"),
                        of: XCTUnwrap(DegreeCell(name: name))
                    )
                    let row = north ? tile.n - 1 : 0
                    return (0..<columns).filter { tile.height(row, $0) == 1040 }.map {
                        Double($0) / Double(columns - 1)
                    }
                }
                let ofFine = try raised(fine, side == -1 ? 3601 : 3601, north: fine == "N45E033")
                let ofRough = try raised(rough, coarse, north: rough == "N45E033")
                XCTAssertEqual(ofRough.count, 3, "\(fine) \(inFine)")
                XCTAssertEqual(ofFine.count, 7, "\(fine) \(inFine)")
                XCTAssertEqual(try XCTUnwrap(ofFine.first), try XCTUnwrap(ofRough.first), accuracy: 1e-9)
                XCTAssertEqual(try XCTUnwrap(ofFine.last), try XCTUnwrap(ofRough.last), accuracy: 1e-9)
            }
        }
    }

    /// The coarse ones are to the east.
    func testACornerOf2GridsIsRaisedAlike() throws {
        let hgt = try fold(["N44E033", "N45E033"]) { _, _ in 1000 }
        for name in ["N44E034", "N45E034"] { try plant(name, side: 1201, in: hgt) { _ in 1000 } }
        let out = directory.appendingPathComponent("out")
        _ = try BurnPeaks(
            extracts: [try extract([(45 - 1.0 / 3600, 34 - 1.0 / 3600, "1040", "Corner")])],
            tiles: BurnPeaks.tiles(in: hgt, to: out)
        ).run()
        let fine = try raised("N44E033", in: out), coarse = try raised("N44E034", in: out)
        XCTAssertEqual(
            (0...1200).filter { fine.height($0 * 3, 3600) != coarse.height($0, 0) },
            [],
            "the edge they have in common"
        )
        XCTAssertEqual(coarse.height(1, 0), 1040)
    }

    /// The ground that agrees with the summit is 3 rows of the finer tile away.
    func testTheRadiusOnTheNextTileIsInItsOwnCells() throws {
        let hgt = directory.appendingPathComponent("hgt")
        try FileManager.default.createDirectory(at: hgt, withIntermediateDirectories: true)
        try plant("N44E033", side: 1201, in: hgt) { _ in 1000 }
        try HGTFixture.rowConstant(at: hgt.appendingPathComponent("N45E033.hgt")) { $0 <= 3597 ? 1095 : 1000 }
        let report = try BurnPeaks(
            extracts: [try extract([(45 - 0.1 / 3600, 33.5, "1095", "Edge")])],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.raised, 1)
    }

    private func plant(_ name: String, side: Int, in folder: URL, _ height: (_ row: Int) -> Int16) throws {
        let rows = (0..<side).map { row -> Data in
            let bits = UInt16(bitPattern: height(row))
            return Data((0..<side).flatMap { _ in [UInt8(bits >> 8), UInt8(bits & 0xFF)] })
        }
        try Data(rows.joined()).write(to: folder.appendingPathComponent(name + ".hgt"))
    }

    private func raised(_ name: String, in folder: URL) throws -> SummitTile {
        try SummitTile(folder.appendingPathComponent(name + ".hgt"), of: try XCTUnwrap(DegreeCell(name: name)))
    }

    /// Beside 2 tiles with summits by their edges.
    func testATileThatDoesNotReadIsReportedOnce() throws {
        let hgt = try fold(["N44E033", "N44E035"]) { _, _ in 1000 }
        try Data(count: 7).write(to: hgt.appendingPathComponent("N44E034.hgt"))
        let step = 1 / Double(side - 1)
        let summits = [(44.5, 34 - step, "1040", "A"), (44.6, 34 - step, "1040", "B"), (44.5, 35 + step, "1040", "C")]
        let report = try BurnPeaks(
            extracts: [try extract(summits)],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.raised, 3)
        XCTAssertEqual(report.troubles.count, 1)
    }

    func testATileThatDoesNotReadCostsItsSummits() throws {
        let hgt = try fold(["N44E033"]) { _, _ in 1000 }
        try Data(count: 7).write(to: hgt.appendingPathComponent("N44E034.hgt"))
        let report = try BurnPeaks(
            extracts: [try extract([(44.5, 33.5, "1040", "Here"), (44.5, 34.5, "1040", "There")])],
            tiles: BurnPeaks.tiles(in: hgt, to: directory.appendingPathComponent("out"))
        ).run()
        XCTAssertEqual(report.unread.count, 1)
        XCTAssertEqual(report.written, ["N44E033.hgt"])
    }

    /// The ring of the coarser tile to the north reaches the edge to the east.
    func testATileThatOnlyTheCoarserRingReachesIsRaised() throws {
        let hgt = try fold(["N44E033", "N44E034"]) { _, _ in 1000 }, out = directory.appendingPathComponent("out")
        for name in ["N45E033", "N45E034"] { try plant(name, side: 1201, in: hgt) { _ in 1000 } }
        _ = try BurnPeaks(
            extracts: [try extract([(45 - 1.0 / 3600, 34 - 3.0 / 3600, "1040", "Corner")])],
            tiles: BurnPeaks.tiles(in: hgt, to: out)
        ).run()
        let west = try raised("N44E033", in: out), east = try raised("N44E034", in: out)
        XCTAssertEqual(west.height(0, 3600), 1040)
        XCTAssertEqual((0...3600).filter { west.height($0, 3600) != east.height($0, 0) }, [])
    }

    /// Either could be the tile.
    func testAFileWithMoreInItsNameIsNoTile() throws {
        let folder = try scratchFolder()
        for name in ["N44E033.hgt", "N44E033_old.hgt", "N44E034 copy.hgt"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }
        let tiles = BurnPeaks.tiles(in: folder, to: folder)
        XCTAssertEqual(tiles.values.map(\.source.lastPathComponent), ["N44E033.hgt"])
    }
}
