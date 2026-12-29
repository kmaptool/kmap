import XCTest

@testable import kmap

final class MapCreditsTests: RecipeTestCase {
    func testTheAttributionCarriesOpenStreetMapAndKmapBoth() {
        let made = dated(recipe([region("a", "A")]))
        let lines = MapCredits.lines(for: made)
        XCTAssertGreaterThanOrEqual(lines.count, 2, "mkgmap keeps the first line off the device")
        XCTAssertTrue(lines.contains { $0.contains("OpenStreetMap") && $0.contains("ODbL") })
        XCTAssertTrue(
            lines.contains {
                $0.contains("Built by kmap \(Version.number)")
                    && $0.contains("2026-08-21")
            }
        )
    }

    func testTheAttributionIsWrittenInTheAlphabetADeviceCanStore() {
        // A label is cut at the first character outside its 6-bit alphabet.
        var made = dated(recipe([region("a", "A")]))
        made.contours = true
        made.demLayer = true
        made.demSources = "view1,view3"
        for line in MapCredits.lines(for: made) {
            XCTAssertTrue(line.allSatisfy { $0.isASCII }, line)
            for forbidden in ["·", "—", "–", "©", "\t"] {
                XCTAssertFalse(line.contains(forbidden), "\(line) holds \(forbidden)")
            }
        }
    }

    /// By the cells in the map, not by the sources of the recipe.
    func testTheCreditNamesTheSourcesTheCellsCameFrom() {
        var made = dated(recipe([region("a", "A")]))
        made.demLayer = true
        made.contours = false
        made.demSources = "gedtm1,copernicus1,copernicus3"
        let covered = MapCredits.lines(for: made, demSourcesUsed: ["gedtm1"])
        XCTAssertTrue(covered.contains { $0.hasPrefix("GEDTM30:") })
        XCTAssertFalse(covered.contains { $0.hasPrefix("Copernicus DEM:") }, "named, but no cell came from it")
        XCTAssertTrue(covered.contains("Elevation: gedtm1"))

        let filled = MapCredits.lines(for: made, demSourcesUsed: ["gedtm1", "view3"])
        XCTAssertTrue(filled.contains("Elevation: gedtm1 view3"), "a source not named still served cells")

        let none = MapCredits.lines(for: made, demSourcesUsed: [])
        XCTAssertTrue(none.contains("Elevation: gedtm1 copernicus1 copernicus3"), "no cells: the recipe's names")
        XCTAssertTrue(none.contains { $0.hasPrefix("Copernicus DEM:") })
    }

    func testFABDEMIsCreditedOnlyWhenTheMapUsesIt() {
        var made = dated(recipe([region("a", "A")]))
        made.demLayer = true
        made.demSources = "fabdem1,copernicus1"
        XCTAssertTrue(MapCredits.lines(for: made).contains { $0.hasPrefix("FABDEM:") })
        for line in MapCredits.lines(for: made) { XCTAssertTrue(line.allSatisfy { $0.isASCII }, line) }
        XCTAssertEqual(
            MapCredits.lines(for: made).filter { $0.hasPrefix("Copernicus DEM:") }.count,
            1,
            "FABDEM is made from it"
        )
        made.demSources = "copernicus1,copernicus3"
        XCTAssertFalse(MapCredits.lines(for: made).contains { $0.hasPrefix("FABDEM:") })
        XCTAssertEqual(
            MapCredits.lines(for: made).filter { $0.hasPrefix("Copernicus DEM:") }.count,
            1,
            "once for 2 flavors"
        )
        made.demSources = "gedtm1,view3"
        XCTAssertTrue(MapCredits.lines(for: made).contains { $0.hasPrefix("GEDTM30:") })
        XCTAssertFalse(MapCredits.lines(for: made).contains { $0.hasPrefix("Copernicus DEM:") })
        made.demSources = "fabdem1"
        made.contours = false
        made.demLayer = false
        XCTAssertFalse(MapCredits.lines(for: made).contains { $0.hasPrefix("FABDEM:") })
    }

    func testTheElevationLineOnlyAppearsWhenThereIsElevation() {
        var made = dated(recipe([region("a", "A")]))
        made.contours = false
        made.demLayer = false
        XCTAssertFalse(MapCredits.lines(for: made).contains { $0.hasPrefix("Elevation:") })
        made.demLayer = true
        XCTAssertTrue(MapCredits.lines(for: made).contains { $0.hasPrefix("Elevation:") })
    }
}
