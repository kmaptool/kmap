import XCTest

@testable import kmap

final class OurNumbersTests: PortTestCase {
    func testEveryTagOfAMeaningLeadsToItsNumber() throws {
        let rules = try index(lines: "highway=track | highway=service [0x0a resolution 22]\n")
        let out = OurNumbers.byMeaning(in: rules)[.line] ?? [:]
        XCTAssertEqual(out["highway=track"], [0x0a])
        XCTAssertEqual(out["highway=service"], [0x0a])
    }

    func testTheClaimedBuildingLayerHasAMeaningOfItsOwn() throws {
        let rules = try index(
            polygons: """
                building=* & building!=no & (amenity=*) [0x36 resolution 24 continue]
                building=* & building!=no [0x13 resolution 24]
                """
        )
        let out = OurNumbers.byMeaning(in: rules)[.polygon] ?? [:]
        XCTAssertEqual(out[StylePort.claimedBuilding], [ClaimedBuildingPass.code])
        XCTAssertEqual(out["building=*"], [0x13])
    }

    func testTheRoadOfAViaFerrataIsNoMeaningOfThePath() throws {
        let rules = try index(
            lines: """
                highway=via_ferrata & \(FerrataRules.ownTwin) [0x16 resolution 22]
                highway=path [0x16 resolution 22]
                """
        )
        let out = OurNumbers.byMeaning(in: rules)[.line] ?? [:]
        XCTAssertEqual(out["highway=path"], [0x16])
        XCTAssertNil(out["highway=via_ferrata"])
    }

    func testAPlainHomeTakesTheTagAloneAndNeverAContinuingRule() throws {
        let rules = try index(
            lines: """
                waterway=stream & intermittent=yes [0x26 resolution 22]
                waterway=stream [0x18 resolution 22]
                highway=track [0x10e0a resolution 22 continue]
                highway=track [0x0a resolution 22]
                """
        )
        let out = OurNumbers.plainHomes(in: rules)[.line] ?? [:]
        XCTAssertEqual(out["waterway=stream"], [0x18])
        XCTAssertEqual(out["highway=track"], [0x0a])
    }

    func testABandReachesItsTopAndABareResolutionEveryZoomIn() {
        XCTAssertEqual(OurNumbers.rung(of: "resolution 22-23").banded, true)
        XCTAssertEqual(OurNumbers.rung(of: "resolution 22-23").finest, 23)
        XCTAssertEqual(OurNumbers.rung(of: "resolution 22").banded, false)
        XCTAssertEqual(OurNumbers.rung(of: "resolution 22").finest, GarminGrid.fullResolution)
        XCTAssertEqual(OurNumbers.rung(of: "continue").finest, GarminGrid.fullResolution)
    }

    func testANumberReachesAsFarAsItsFurthestRule() throws {
        let rules = try index(
            lines: """
                highway=primary [0x02 resolution 18-20]
                highway=trunk [0x02 resolution 18-21]
                highway=track [0x0a resolution 20-22]
                highway=track & tracktype=grade1 [0x0a resolution 22]
                """
        )
        let out = OurNumbers.reach(in: rules)[.line] ?? [:]
        XCTAssertEqual(out[0x02], 21)
        XCTAssertEqual(out[0x0a], PortThresholds.everyZoom)
    }
}
