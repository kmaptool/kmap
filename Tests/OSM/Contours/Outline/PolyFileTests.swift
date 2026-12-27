import XCTest

@testable import kmap

/// The `.poly` format of osmosis.
final class PolyFileTests: XCTestCase {
    func testAPlainPolygonParses() throws {
        let rings = try XCTUnwrap(PolyFile.outline(PolyFixture.square)?.rings)
        XCTAssertEqual(rings.count, 1)
        XCTAssertFalse(rings[0].isHole)
        XCTAssertEqual(rings[0].points.count, 5)
        XCTAssertEqual(rings[0].points[0].lon, 10.0)
        XCTAssertEqual(rings[0].points[2].lat, 41.0)
    }

    func testAHoleIsMarkedByItsBang() throws {
        let poly = """
            with-hole
            1
               10.0 40.0
               11.0 40.0
               11.0 41.0
               10.0 41.0
            END
            !2
               10.35 40.35
               10.65 40.35
               10.65 40.65
               10.35 40.65
            END
            END
            """
        let rings = try XCTUnwrap(PolyFile.outline(poly)?.rings)
        XCTAssertEqual(rings.map(\.isHole), [false, true])
    }

    func testWhatIsNotAPolyIsRefusedRatherThanGuessedAt() {
        // Half a polygon would cut contours over real data.
        XCTAssertNil(PolyFile.outline(""))
        XCTAssertNil(PolyFile.outline("just-a-name\nEND\n"))
        XCTAssertNil(PolyFile.outline("<html>404 not found</html>"))
        // A hole alone is no outline.
        XCTAssertNil(PolyFile.outline("x\n!1\n 10 40\n 11 40\n 11 41\nEND\nEND\n"))
    }

    /// It would leave the other rings of the region without contours.
    func testAFileCutShortIsRefused() {
        let whole = "x\n1\n 10 40\n 11 40\n 11 41\nEND\n2\n 20 40\n 21 40\n 21 41\n 20 41\nEND\nEND\n"
        XCTAssertEqual(PolyFile.outline(whole)?.rings.count, 2)
        let lines = whole.split(separator: "\n")
        for count in lines.indices {
            XCTAssertNil(PolyFile.outline(lines.prefix(count).joined(separator: "\n")), "\(count)")
        }
    }

    func testAPointThatIsNoPlaceIsRefused() {
        for point in ["nan 40", "10 inf", "1e400 40", "1e19 40", "10 91", "10", "ten 40"] {
            XCTAssertNil(PolyFile.outline("x\n1\n 10 40\n 11 40\n \(point)\n 11 41\nEND\nEND\n"), point)
        }
        XCTAssertNotNil(PolyFile.outline("x\n1\n 179 40\n 190 40\n 190 41\nEND\nEND\n"), "past 180")
    }

    func testWhatIsWrittenIsWhatParseReadsBack() throws {
        // The writer is for mkgmap's DEM polygon, the parser for the cells. They must agree.
        let written = [
            [(lon: 10.0, lat: 49.7), (lon: 10.3, lat: 50.0), (lon: 9.7, lat: 50.0)],
            [(lon: 34.0, lat: 44.0), (lon: 35.0, lat: 44.0), (lon: 35.0, lat: 45.0)]
        ]
        let text = PolyFile.text(name: "kmap-elevation", rings: written)
        let rings = try XCTUnwrap(PolyFile.outline(text)?.rings)
        XCTAssertEqual(rings.count, 2)
        XCTAssertTrue(rings.allSatisfy { !$0.isHole })
        // Each ring is closed.
        for (ring, section) in zip(rings, written) {
            XCTAssertEqual(ring.points.first!.lon, section[0].lon)
            XCTAssertEqual(ring.points.last!.lon, section[0].lon)
            XCTAssertEqual(ring.points.last!.lat, section[0].lat)
        }
    }

    /// The lines end in CR LF.
    func testAPolyWithWindowsLineEndsReadsTheSame() throws {
        let unix = try XCTUnwrap(PolyFile.outline(PolyFixture.square))
        let windows = try XCTUnwrap(
            PolyFile.outline(PolyFixture.square.replacingOccurrences(of: "\n", with: "\r\n"))
        )
        XCTAssertEqual(windows.rings.count, unix.rings.count)
        XCTAssertEqual(windows.rings.first?.points.count, unix.rings.first?.points.count)
    }
}
