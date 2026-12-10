import XCTest

@testable import kmap

final class PortCoverageTests: PortTestCase {
    func testALayerIsNeverLeftToTheReceiver() throws {
        let rules = try index(
            polygons: """
                building=* & building!=no & (amenity=*) [0x36 resolution 24 continue]
                amenity=* & area!=no [0x23 resolution 22]
                building=* & building!=no [0x13 resolution 24]
                """
        )
        let evidence = ["building=*": ["A13": 5000], StylePort.claimedBuilding: ["A13": 40]]
        let unstyled = PortCoverage.leftToTheDevice(
            codesByTag: evidence,
            rules: rules,
            theirTyp: TypSource.parse(ladder),
            ported: []
        )
        XCTAssertEqual(unstyled[.polygon], [0x13])
    }

    func testAMeaningLeftToTheReceiverKeepsTheNumberItIsDrawnBy() throws {
        let rules = try index(
            lines: """
                highway=living_street [0x10 road_class=0 road_speed=1 resolution 22]
                highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
                """
        )
        let theirs = TypSource.parse(ladder)
        func unstyled(_ evidence: [String: [String: Int]]) -> Set<Int>? {
            PortCoverage.leftToTheDevice(codesByTag: evidence, rules: rules, theirTyp: theirs, ported: [])[.line]
        }
        XCTAssertEqual(unstyled(["highway=living_street": ["L6": 8]]), [0x06])
        XCTAssertEqual(unstyled(["highway=living_street": ["L6": 800, "L8": 3]]), [0x06])
        XCTAssertEqual(unstyled(["highway=living_street": ["L7": 8]]), [0x10])
    }

    func testWhatTheirMapLeavesToTheReceiverIsDeclaredUnstyled() throws {
        let rules = try index(points: "natural=bay & name=* [0x6503 resolution 20]\n")
        let theirs = TypSource.parse(ladder)
        let evidence = ["natural=bay": ["P6503": 10]]
        let ported = PortMapping(codesByTag: evidence, rules: rules, theirTyp: theirs).ported()
        let unstyled = PortCoverage.leftToTheDevice(
            codesByTag: evidence,
            rules: rules,
            theirTyp: theirs,
            ported: ported
        )
        XCTAssertEqual(unstyled[.point], [0x6503])
        let out = PortTyp.typ(
            from: theirs,
            ported: ported,
            familyID: nil,
            productID: nil,
            codePage: nil,
            unstyled: unstyled
        )
        XCTAssertEqual(TypSource.parse(out).deliberatelyUnstyled[.point], [0x6503])
    }

    func testAPortOntoTheGroundLeavesItsPictureUncovered() throws {
        let rules = try index(polygons: "building=yes [0x13 resolution 24]\n")
        let theirs = TypSource.parse(
            """
            [_polygon]
            Type=0x13
            Xpm="0 0 1 0"
            "1 c #AA5500"
            [end]
            [_polygon]
            Type=0x4b
            Xpm="0 0 1 0"
            "1 c #FFFFEE"
            [end]
            """
        )
        let onGround = PortedCode(
            ours: StylePort.backgroundCode,
            theirs: 0x13,
            kind: .polygon,
            meaning: "building=yes",
            witnesses: 50,
            width: nil
        )
        XCTAssertTrue(StylePort.landsOnGround(onGround))
        let uncovered = PortCoverage.uncovered(
            codesByTag: ["building=yes": ["A13": 50, "A4b": 40]],
            rules: rules,
            theirs: theirs,
            ported: StylePort.drawn([onGround])
        )
        XCTAssertTrue(StylePort.drawn([onGround]).isEmpty, "counted as the TYP draws it")
        XCTAssertEqual(uncovered.map(\.theirs), [0x13])
    }
}
