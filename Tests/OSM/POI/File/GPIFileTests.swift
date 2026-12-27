import XCTest

@testable import kmap

/// The format of the Garmin Custom POI file. `GPIAgainstGPSBabelTests` compares the bytes with
/// those of gpsbabel.
final class GPIFileTests: XCTestCase {
    private func point(
        _ lat: Double,
        _ lon: Double,
        _ name: String,
        _ note: String
    ) -> GPIPoint {
        GPIPoint(
            lat: lat,
            lon: lon,
            name: Array(name.utf8),
            description: Array(note.utf8)
        )
    }

    private func made(
        _ points: [GPIPoint],
        icon: GPIIcon? = nil,
        codePage: Int = 1252
    ) -> Data {
        GPIFile(
            points: points,
            category: Array("kmap".utf8),
            codePage: codePage,
            name: "my.gpi",
            icon: icon,
            madeAt: GPIFile.epoch.addingTimeInterval(1_157_395_458)
        )
        .data
    }

    func testItStartsWithTheFormatMarkerAndEndsWithTheClosingTag() {
        let data = made([point(45, 34, "AB", "CD")])
        XCTAssertEqual(data.prefix(8), Data([0, 0, 0, 0, 0x16, 0, 0, 0]))
        XCTAssertEqual(String(decoding: data[8..<16], as: UTF8.self), "GRMREC00")
        XCTAssertEqual(data.suffix(8), Data([0xff, 0xff, 0, 0, 0, 0, 0, 0]))
    }

    func testADateOutsideWhat32BitsHoldIsHeldToTheEdgeRatherThanTrapping() {
        func stamp(_ date: Date) -> UInt32 {
            let data = GPIFile(
                points: [point(45, 34, "AB", "CD")],
                category: [],
                codePage: 1252,
                name: "x",
                madeAt: date
            )
            .data
            return data[16..<20].reversed().reduce(0) { $0 << 8 | UInt32($1) }
        }
        XCTAssertEqual(stamp(GPIFile.epoch.addingTimeInterval(1e10)), UInt32.max)
        XCTAssertEqual(stamp(Date(timeIntervalSince1970: .infinity)), 0)
        XCTAssertEqual(stamp(GPIFile.epoch.addingTimeInterval(-5)), 0)
        XCTAssertEqual(stamp(GPIFile.epoch.addingTimeInterval(7)), 7)
    }

    func testTheCodePageIsWrittenWhereTheDeviceLooksForIt() throws {
        // The text is encoded in this page.
        for page in [1250, 1251, 1252] {
            let data = made([point(45, 34, "AB", "CD")], codePage: page)
            let marker = Data("POI".utf8) + Data([0, 0, 0]) + Data("00".utf8)
            let at = try XCTUnwrap(data.firstRange(of: marker)?.upperBound)
            XCTAssertEqual(Int(data[at]) | Int(data[at + 1]) << 8, page)
        }
    }

    func testDegreesBecomeTheUnitGarminStoresThemIn() {
        // A full turn is 2^32, so half a turn is 2^31.
        XCTAssertEqual(GPIPoint.semicircles(45), 0x2000_0000)
        XCTAssertEqual(GPIPoint.semicircles(-45), -0x2000_0000)
        XCTAssertEqual(GPIPoint.semicircles(0), 0)
        // Rounded, not truncated: 46 deg differs by a unit.
        XCTAssertEqual(GPIPoint.semicircles(46), 548_801_377)
        XCTAssertEqual(GPIPoint.semicircles(34), 405_635_800)
        // Past 180 deg east is west.
        XCTAssertEqual(GPIPoint.semicircles(181), GPIPoint.semicircles(-179))
        XCTAssertEqual(GPIPoint.semicircles(-181), GPIPoint.semicircles(179))
        XCTAssertEqual(GPIPoint.semicircles(180), .min)
    }

    /// By a reader that checks every size and box.
    func testTheRecordsHoldWhatWasWritten() throws {
        for count in [1, 5, 129, 1000] {
            var random = SplitMix64(state: UInt64(count))
            let points = (0..<count).map { i in
                point(
                    .random(in: -90...90, using: &random),
                    .random(in: -180...180, using: &random),
                    "Name \(i)",
                    String(repeating: "x", count: i % 40)
                )
            }
            for icon in [nil, GPIIcon.dot] {
                let read = try GPIReader(made(points, icon: icon, codePage: 1251))
                XCTAssertEqual(read.name, "my.gpi")
                XCTAssertEqual(read.codePage, 1251)
                XCTAssertEqual(read.category, Array("kmap".utf8))
                XCTAssertEqual(read.bitmaps, icon == nil ? 0 : 1)
                XCTAssertTrue(read.groups.allSatisfy { (1...128).contains($0.count) })
                let key = { (point: GPIPoint) in
                    "\(GPIPoint.semicircles(point.lat)) \(GPIPoint.semicircles(point.lon)) \(point.name)"
                        + " \(point.description.isEmpty ? point.name : point.description)"
                }
                XCTAssertEqual(read.groups.joined().map(key).sorted(), points.map(key).sorted())
            }
        }
    }

    func testTheQuadrantsGoFromTheNorthWest() {
        let corners = [(10.0, 10.0), (10, 20), (0, 10), (0, 20)]
        let points = corners.flatMap { corner in (0..<40).map { _ in point(corner.0, corner.1, "A", "") } }
        XCTAssertEqual(GPIGroup.groups(of: points).map { $0.points[0].lat }, corners.map(\.0))
        XCTAssertEqual(GPIGroup.groups(of: points).map { $0.points[0].lon }, corners.map(\.1))
    }

    /// The length of the name is a number of 16 bits.
    func testAVeryLongNameIsCut() throws {
        let long = String(repeating: "\u{416}", count: 40_000)
        let data = GPIFile(points: [point(45, 34, "A", "B")], category: [], codePage: 1251, name: long).data
        XCTAssertEqual(try GPIReader(data).name, String(repeating: "\u{416}", count: 32_767))
    }

    func testAPointWithNoDescriptionCarriesItsNameInstead() {
        // An empty note would be a blank card.
        let data = made([
            GPIPoint(
                lat: 45,
                lon: 34,
                name: Array("AB".utf8),
                description: []
            )
        ])
        XCTAssertEqual(data.ranges(of: Data("AB".utf8)).count, 2)
    }

    func testTheIconIsLeftOutWhenThePointsAreNotDrawnOnTheMap() {
        let plain = made([point(45, 34, "AB", "CD")])
        let drawn = made([point(45, 34, "AB", "CD")], icon: .dot)
        XCTAssertLessThan(plain.count, drawn.count)
        // The bitmap is a record of its own.
        XCTAssertGreaterThan(drawn.count - plain.count, 24 * 24)
    }

    func testTheDrawnIconIsADiscWithARingAndNothingAroundIt() {
        let icon = GPIIcon.dot
        XCTAssertEqual(icon.pixels.count, icon.width * icon.height)
        // The corners are transparent.
        XCTAssertEqual(icon.pixels[0], 0)
        XCTAssertEqual(icon.pixels[icon.width - 1], 0)
        // The middle is the fill.
        XCTAssertEqual(icon.pixels[icon.height / 2 * icon.width + icon.width / 2], 1)
        XCTAssertTrue(icon.pixels.contains(2), "a ring is drawn")
    }

    /// A device skips a group by its box.
    func testAGroupHas128PointsAtMost() {
        func sizes(_ count: Int) -> [Int] {
            GPIGroup.groups(of: (0..<count).map { point(Double($0) / 100, 34, "A", "") }).map(\.points.count)
        }
        XCTAssertEqual(sizes(128), [128])
        XCTAssertEqual(sizes(129).reduce(0, +), 129)
        XCTAssertEqual(sizes(129).count, 2)
        XCTAssertEqual(sizes(1000).max().map { $0 <= 128 }, true)
    }

    func testPointsIn1PlaceAre1Group() {
        let points = (0..<129).map { _ in point(45, 34, "A", "") }
        XCTAssertEqual(GPIGroup.groups(of: points).map(\.points.count), [129])
    }
}
