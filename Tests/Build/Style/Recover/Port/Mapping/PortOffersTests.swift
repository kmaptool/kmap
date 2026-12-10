import XCTest

@testable import kmap

final class PortOffersTests: PortTestCase {
    func testAPictureTheMeaningOnlyLiesOnIsNotTakenForIt() throws {
        let rules = try index(polygons: "leisure=nature_reserve [0x16 resolution 18]\n")
        // As a real map had them.
        let evidence = [
            "leisure=nature_reserve": ["A0d": 119, "A52": 38],
            "natural=wood": ["A52": 139_104]
        ]
        let ported = PortMapping(
            codesByTag: evidence,
            rules: rules,
            theirZooms: ["A0d": [23: 119], "A52": [24: 139_142]]
        ).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x16 })?.theirs, 0x0d)
    }

    func testAFamilyFallbackIsAnsweredByTheValuesNoRuleNames() throws {
        let rules = try index(
            points: """
                tourism=attraction [0x2c0d resolution 24]
                tourism=hotel | tourism=guest_house [0x2b02 resolution 24]
                tourism=* & tourism!=no [0x2c0d resolution 24]
                """
        )
        let evidence = [
            "tourism=attraction": ["P6600": 200],
            "tourism=hotel": ["P2b02": 900],
            "tourism=guest_house": ["P2b02": 600],
            "tourism=yes": ["P6601": 20]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2c0d })?.theirs, 0x6600)
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2b02 })?.theirs, 0x2b02)
    }

    func testTheClaimedBuildingLayerTakesOnlyThePictureOfClaimedBuildings() throws {
        let rules = try index(
            polygons: """
                building=* & building!=no & (amenity=*) [0x36 resolution 24 continue]
                amenity=* & area!=no [0x23 resolution 22]
                building=* & building!=no [0x13 resolution 24]
                """
        )
        let plain = ["building=*": ["A13": 500], "amenity=*": ["A23": 60]]
        let without = PortMapping(codesByTag: plain, rules: rules).ported()
        XCTAssertEqual(without.first(where: { $0.ours == 0x13 })?.theirs, 0x13)
        XCTAssertNil(without.first { $0.ours == ClaimedBuildingPass.code })

        let theirLayer = PortMapping(
            codesByTag: plain.merging([StylePort.claimedBuilding: ["A36": 40]]) { $1 },
            rules: rules
        ).ported()
        XCTAssertEqual(theirLayer.first(where: { $0.ours == ClaimedBuildingPass.code })?.theirs, 0x36)
        XCTAssertEqual(theirLayer.first(where: { $0.ours == 0x23 })?.theirs, 0x23)

        let buildingFirst = PortMapping(
            codesByTag: plain.merging([StylePort.claimedBuilding: ["A13": 40]]) { $1 },
            rules: rules
        ).ported()
        XCTAssertEqual(buildingFirst.first(where: { $0.ours == ClaimedBuildingPass.code })?.theirs, 0x13)
        XCTAssertEqual(buildingFirst.first(where: { $0.ours == 0x13 })?.theirs, 0x13)
    }

    func testAFewClaimedBuildingsAmongManyAreNoStray() throws {
        let rules = try index(
            polygons: """
                building=* & building!=no & (amenity=*) [0x36 resolution 24 continue]
                amenity=* & area!=no [0x23 resolution 22]
                building=* & building!=no [0x13 resolution 24]
                """
        )
        let theirs = TypSource.parse(
            """
            [_polygon]
            Type=0x13
            Xpm="0 0 1 0"
            "1 c #8B8BA0"
            [end]
            """
        )
        let ported = PortMapping(
            codesByTag: ["building=*": ["A13": 5000], StylePort.claimedBuilding: ["A13": 40]],
            rules: rules,
            theirTyp: theirs
        ).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == ClaimedBuildingPass.code })?.theirs, 0x13)
    }

    func testOnePictureForSeveralMeaningsCountsThemAll() throws {
        let rules = try index(lines: "(railway=rail | railway=disused | railway=tram) [0x14 resolution 22]\n")
        let evidence = [
            "railway=disused": ["L12113": 400],
            "railway=rail": ["L12113": 12_000],
            "railway=tram": ["L10": 500]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        let rail = try XCTUnwrap(ported.first { $0.ours == 0x14 })
        XCTAssertEqual(rail.theirs, 0x12113)
        XCTAssertEqual(rail.witnesses, 12_400)
    }

    func testABlankPointIconIsStillTheirLook() throws {
        let rules = try index(points: "natural=bay & name=* [0x6503 resolution 20]\n")
        let theirs = TypSource.parse(
            """
            ; -*- coding: UTF-8 -*-
            [_point]
            Type=0x6503
            DayXpm="1 1 1 1"
            "! c none"
            "!"
            String=0x04,Bay
            [end]
            """
        )
        let ported = PortMapping(
            codesByTag: ["natural=bay": ["P6503": 10]],
            rules: rules,
            theirTyp: theirs
        ).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x6503 })?.theirs, 0x6503)
    }

    func testAMeaningTheirMapDrawsBlankIsDrawnBlank() throws {
        let rules = try index(
            lines: "highway=track [0x0a resolution 22]\n",
            polygons: """
                landuse=construction [0x34 resolution 21]
                landuse=industrial [0x0c resolution 20]
                """
        )
        let theirs = TypSource.parse(
            """
            [_polygon]
            Type=0x34
            Xpm="2 1 2 1"
            "a c none"
            "b c none"
            "ab"
            [end]
            [_polygon]
            Type=0x0c
            Xpm="0 0 1 0"
            "1 c #DBDBDB"
            [end]
            [_line]
            Type=0x0a
            Xpm="2 1 2 1"
            "a c none"
            "b c none"
            "ab"
            [end]
            [_line]
            Type=0x10e0a
            Xpm="0 0 1 0"
            "1 c #996600"
            LineWidth=2
            [end]
            """
        )
        let ported = PortMapping(
            codesByTag: [
                "landuse=construction": ["A34": 40], "landuse=industrial": ["Ac": 90],
                "highway=track": ["La": 300, "L10e0a": 300]
            ],
            rules: rules,
            theirTyp: theirs
        ).ported()
        XCTAssertEqual(ported.first(where: { $0.kind == .polygon && $0.ours == 0x34 })?.theirs, 0x34)
        XCTAssertEqual(ported.first(where: { $0.kind == .polygon && $0.ours == 0x0c })?.theirs, 0x0c)
        XCTAssertEqual(ported.first(where: { $0.kind == .line && $0.ours == 0x0a })?.theirs, 0x10e0a)
    }

    func testASharedPictureIsBelievedWhenItWasSeenOftenEnough() throws {
        let rules = try index(polygons: "leisure=garden [0x20 resolution 22]\n")
        let evidence = [
            "leisure=garden": ["A17": 465],
            "leisure=park": ["A17": 60_000]
        ]
        let ported = PortMapping(
            codesByTag: evidence,
            rules: rules,
            theirZooms: ["A17": [24: 60_465]]
        ).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x20 })?.theirs, 0x17)
    }
}
