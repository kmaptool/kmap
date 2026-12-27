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

    func testWhatTheirMapDoesNotDrawIsOfferedNoPicture() throws {
        let rules = try index(points: "amenity=cafe [0x2a0e resolution 24]\namenity=bar [0x2d02 resolution 24]\n")
        let evidence = ["amenity=cafe": ["P2a00": 30], "amenity=bar": ["P2a00": 5]]
        var left = GroundCount(), drawn = GroundCount()
        left.add(Sighting(count: 40), isDrawn: false)
        drawn.add(Sighting(count: 30), isDrawn: true)
        func given(_ number: Int) -> RuledNumbers { RuledNumbers(numbers: [number], own: number, isCertain: true) }
        let ground: GroundCensus.Counts = [
            .point: [
                GroundKind(tag: "amenity=cafe", given: given(0x2a0e)): drawn,
                GroundKind(tag: "amenity=bar", given: given(0x2d02)): left
            ]
        ]
        XCTAssertEqual(PortMapping(codesByTag: evidence, rules: rules).ported().map(\.ours), [0x2a0e, 0x2d02])
        XCTAssertEqual(
            PortMapping(codesByTag: evidence, theirExtents: [:], rules: rules, ground: ground).ported().map(\.ours),
            [0x2a0e]
        )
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

    func testEachNumberTakesThePictureOfTheObjectsThatHaveIt() throws {
        let rules = try index(
            lines: """
                boundary=administrative & admin_level=2 [0x1e resolution 12]
                boundary=administrative & admin_level=4 [0x1c resolution 19]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: [
                "boundary=administrative": [
                    given([0x1e]): ["L20": Sighting(count: 20)],
                    given([0x1c]): ["L21": Sighting(count: 900)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x1e: 0x20, 0x1c: 0x21])
    }

    func testAPictureOfAllObjectsTellsLessThanOneOfTheseAlone() throws {
        let rules = try index(
            lines: """
                boundary=administrative & admin_level=2 [0x1e resolution 12]
                boundary=administrative & admin_level=4 [0x1c resolution 12]
                """
        )
        // The country's border is a district's too.
        let ported = mapped(
            rules,
            byNumbers: [
                "boundary=administrative": [
                    given([0x1e]): ["L20": Sighting(count: 20), "L21": Sighting(count: 20)],
                    given([0x1c]): ["L21": Sighting(count: 900)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x1e: 0x20, 0x1c: 0x21])
    }

    func testWhatIsCertainGoesBeforeWhatMayBe() throws {
        let rules = try index(points: "shop=* [0x2e00 resolution 24]\n")
        let ported = mapped(
            rules,
            byNumbers: [
                "shop=books": [given([0x2e00]): ["P2f01": Sighting(count: 5)]],
                "shop=toys": [given([0x2e00], isCertain: false): ["P2f02": Sighting(count: 900)]]
            ]
        )
        XCTAssertEqual(ported, [0x2e00: 0x2f01])
    }

    func testAMarkOnAnIconIsNoSecondIcon() throws {
        let rules = try index(
            points: """
                amenity=cafe & internet_access=wlan [0x2f12 resolution 24 continue]
                amenity=cafe [0x2a0e resolution 22]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: ["amenity=cafe": [given([0x2f12, 0x2a0e], own: 0x2a0e): ["P2a00": Sighting(count: 30)]]]
        )
        XCTAssertEqual(ported, [0x2a0e: 0x2a00])
    }

    func testANumberOfFurtherZoomsTakesThePictureOfItsMeaningThere() throws {
        let rules = try index(
            lines: """
                junction=roundabout & highway=trunk [0x0c resolution 24 continue]
                junction=roundabout & highway=trunk [0x10801 resolution 18]
                highway=trunk [0x02 resolution 15]
                """
        )
        let ported = mapped(
            rules,
            zooms: ["Lc": [24: 1], "L3": [18: 1, 24: 1]],
            byNumbers: [
                "highway=trunk": [
                    given([0x0c, 0x10801], own: 0x10801): ["Lc": Sighting(count: 10)],
                    given([0x02]): ["L3": Sighting(count: 300)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x0c: 0x0c, 0x10801: 0x03, 0x02: 0x03])
    }

    func testANumberNoObjectHasTakesThePictureOfTheClosestZooms() throws {
        let rules = try index(
            polygons: """
                natural=wood [0x59 resolution 18 continue]
                natural=wood & leaf_type=needleleaved [0x57 resolution 22]
                natural=wood [0x50 resolution 22]
                """
        )
        let ported = mapped(
            rules,
            zooms: ["A20": [22: 1, 24: 1], "A21": [18: 1, 24: 1]],
            byNumbers: [
                "natural=wood": [
                    given([0x59, 0x50], own: 0x50): ["A20": Sighting(count: 90), "A21": Sighting(count: 95)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x50: 0x20, 0x57: 0x20, 0x59: 0x21])
    }

    func testAStrayThatIsCloserInIsNoZoomOfTheMeaning() throws {
        let rules = try index(polygons: "landuse=residential [0x10 resolution 18-23]\n")
        let stray = mapped(
            rules,
            zooms: ["A30": [23: 1], "A31": [24: 1]],
            byNumbers: [
                "landuse=residential": [given([0x10]): ["A30": Sighting(count: 100), "A31": Sighting(count: 40)]]
            ]
        )
        XCTAssertEqual(stray, [0x10: 0x30])
        let zoom = mapped(
            rules,
            zooms: ["A30": [23: 1], "A31": [24: 1]],
            byNumbers: [
                "landuse=residential": [given([0x10]): ["A30": Sighting(count: 100), "A31": Sighting(count: 60)]]
            ]
        )
        XCTAssertEqual(zoom, [0x10: 0x31])
    }

    func testObjectsLeftBareTakeNoPictureOfWhatLiesUnderThem() throws {
        let rules = try index(
            polygons: """
                place=village [0x03 resolution 18]
                natural=wood [0x50 resolution 22]
                """
        )
        let wood = """
            [_polygon]
            Type=0x20
            Xpm="0 0 1 0"
            "1 c #00FF00"
            [end]
            """
        let blank = """
            [_polygon]
            Type=0x31
            Xpm="2 1 2 1"
            "a c none"
            "b c none"
            "ab"
            [end]
            """
        let byNumbers = [
            "place=village": [given([0x03]): ["A31": Sighting(count: 46), "A20": Sighting(count: 17)]],
            "natural=wood": [given([0x50]): ["A20": Sighting(count: 400)]]
        ]
        XCTAssertEqual(
            mapped(rules, theirs: wood + "\n" + blank, byNumbers: byNumbers),
            [0x03: 0x31, 0x50: 0x20],
            "blank, as theirs"
        )
        XCTAssertEqual(
            mapped(rules, theirs: wood, byNumbers: byNumbers),
            [0x50: 0x20],
            "left to the receiver, as theirs"
        )
    }

    func testOfASharedNumberThePictureStaysUnlessMostOfItIsBlank() throws {
        let rules = try index(
            polygons: """
                place=square [0x25 resolution 22]
                man_made=pier [0x25 resolution 22]
                """
        )
        let theirs = """
            [_polygon]
            Type=0x25
            Xpm="0 0 1 0"
            "1 c #00FF00"
            [end]
            [_polygon]
            Type=0x24
            Xpm="2 1 2 1"
            "a c none"
            "b c none"
            "ab"
            [end]
            """
        func ported(squares: Int) -> [Int: Int] {
            mapped(
                rules,
                theirs: theirs,
                byNumbers: [
                    "place=square": [given([0x25]): ["A25": Sighting(count: squares)]],
                    "man_made=pier": [given([0x25]): ["A24": Sighting(count: 100)]]
                ]
            )
        }
        XCTAssertEqual(ported(squares: 60), [0x25: 0x25])
        XCTAssertEqual(ported(squares: 40), [0x25: 0x24])
    }

    func testANumberLeftToTheReceiverTakesNoPictureOfItsMeaning() throws {
        let rules = try index(
            lines: """
                highway=residential & lit=yes [0x07 resolution 22]
                highway=residential [0x06 resolution 22]
                """
        )
        let theirs = """
            [_line]
            Type=0x21
            Xpm="0 0 1 0"
            "1 c #00FF00"
            LineWidth=2
            [end]
            """
        let ported = mapped(
            rules,
            theirs: theirs,
            byNumbers: [
                "highway=residential": [
                    given([0x06]): ["L6": Sighting(count: 100)],
                    given([0x07]): ["L21": Sighting(count: 900)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x07: 0x21])
    }

    func testTheLayerOfClaimedBuildingsIsToldByThemAlone() throws {
        let rules = try index(
            polygons: """
                building=* & building!=no & (amenity=*) [0x36 resolution 24 continue]
                amenity=school [0x23 resolution 22]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: [
                "amenity=school": [
                    given([0x36, 0x23], own: 0x23): ["A23": Sighting(count: 40), "A40": Sighting(count: 40)]
                ]
            ],
            claimed: ["A13": 30]
        )
        XCTAssertEqual(ported, [ClaimedBuildingPass.code: 0x13, 0x23: 0x23])
    }

    func testBeyondTheirPicturesOursRepeatTheCoarsest() throws {
        let rules = try index(
            lines: """
                highway=trunk [0x02 resolution 22 continue]
                highway=trunk [0x03 resolution 12-21]
                """
        )
        let ported = PortMapping(codesByTag: ["highway=trunk": ["L20": 30]], rules: rules).ported()
        XCTAssertEqual(ported.map(\.ours), [0x02, 0x03])
        XCTAssertEqual(ported.map(\.theirs), [0x20, 0x20])
    }

    func testANumberNoObjectHasTakesTheirsOfTheSameNumberFirst() throws {
        let rules = try index(
            polygons: """
                natural=wood & leaf_type=needleleaved [0x57 resolution 22]
                natural=wood [0x50 resolution 22]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: ["natural=wood": [given([0x50]): ["A20": Sighting(count: 90), "A57": Sighting(count: 60)]]]
        )
        XCTAssertEqual(ported, [0x50: 0x20, 0x57: 0x57])
    }

    func testAFewStraysSettleNoNumberOfManyObjects() throws {
        let rules = try index(
            polygons: """
                natural=wood [0x59 resolution 18 continue]
                natural=wood [0x50 resolution 22]
                """
        )
        let ported = mapped(
            rules,
            zooms: ["A52": [18: 1, 24: 1], "A15": [24: 1]],
            byNumbers: [
                "natural=wood": [
                    given([0x59, 0x50], own: 0x50): ["A52": Sighting(count: 9000)],
                    given([0x59], isCertain: false): ["A15": Sighting(count: 60)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x50: 0x52, 0x59: 0x52])
    }

    func testANumberThatMostObjectsLeaveBareTakesNoPictureOfAFew() throws {
        let rules = try index(
            points: """
                internet_access=* [0x2f12 resolution 24 continue]
                amenity=cafe [0x2a0e resolution 24]
                amenity=restaurant [0x2a00 resolution 24]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: [
                "amenity=cafe": [given([0x2f12, 0x2a0e], own: 0x2a0e): ["P2a0e": Sighting(count: 280)]],
                "amenity=restaurant": [
                    given([0x2f12, 0x2a00], own: 0x2a00): ["P2a01": Sighting(count: 46), "P2a13": Sighting(count: 46)]
                ]
            ]
        )
        XCTAssertNil(ported[0x2f12])
        XCTAssertEqual(ported[0x2a0e], 0x2a0e)
    }

    func testOfPicturesOfTheSameZoomsEachNumberTakesTheOneItHasElsewhere() throws {
        let rules = try index(
            points: """
                internet_access=* [0x2f12 resolution 24 continue]
                tourism=hotel [0x2b01 resolution 24]
                amenity=cafe [0x2a0e resolution 24]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: [
                "tourism=hotel": [
                    given([0x2f12, 0x2b01], own: 0x2b01): ["P6001": Sighting(count: 20), "P6002": Sighting(count: 20)],
                    given([0x2b01]): ["P6001": Sighting(count: 81)]
                ],
                "amenity=cafe": [
                    given([0x2f12, 0x2a0e], own: 0x2a0e): ["P6002": Sighting(count: 9), "P6003": Sighting(count: 9)],
                    given([0x2a0e]): ["P6003": Sighting(count: 30)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x2b01: 0x6001, 0x2f12: 0x6002, 0x2a0e: 0x6003])
    }

    /// Their road is blank and cut into many pieces, the line over it is drawn in few.
    func testLinesAreWeighedByTheirLength() throws {
        let rules = try index(lines: "highway=secondary [0x04 road_class=2 road_speed=3 resolution 20]\n")
        let seen = ["L11f16": Sighting(count: 227, extent: 199_624), "L4": Sighting(count: 488, extent: 184_280)]
        let typ = """
            [_line]
            Type=0x11f16
            LineWidth=4
            Xpm="0 0 1 0"
            "1 c #FFD000"
            [end]
            [_line]
            Type=0x04
            Xpm="32 1 2 1"
            "1 c #000000"
            "0 c none"
            "00000000000000000000000000000000"
            [end]
            """
        let ported = PortMapping(
            codesByTag: ["highway=secondary": seen.mapValues(\.count)],
            theirExtents: ["highway=secondary": seen.mapValues(\.extent)],
            rules: rules,
            theirTyp: TypSource.parse(typ),
            byNumbers: ["highway=secondary": [given([0x04]): seen]]
        ).ported()
        XCTAssertEqual(ported.map(\.theirs), [0x11f16])
    }

    /// The line over a roundabout runs on into the road, and is not found as the roundabout's.
    func testABlankRoadUnderADrawnLineHidesNoRoundabout() throws {
        let rules = try index(
            lines: """
                junction=roundabout & highway=secondary [0x0c resolution 24 continue]
                junction=roundabout & highway=secondary [0x10803 resolution 20]
                junction=roundabout & highway=tertiary [0x0c resolution 24 continue]
                junction=roundabout & highway=tertiary [0x10804 resolution 20]
                junction=roundabout & highway=* [0x0c resolution 22]
                highway=tertiary [0x05 resolution 20]
                """
        )
        let ported = mapped(
            rules,
            theirs: """
                [_line]
                Type=0x0c
                Xpm="32 1 2 1"
                "1 c #000000"
                "0 c none"
                "00000000000000000000000000000000"
                [end]
                """
                    + [0x11f12, 0x11f16, 0x11f17].map {
                        "\n[_line]\nType=0x\(String($0, radix: 16))\nLineWidth=4\nXpm=\"0 0 1 0\"\n\"1 c #FFD000\"\n[end]"
                    }.joined(),
            byNumbers: [
                "highway=secondary": [
                    given([0x0c, 0x10803], own: 0x10803): ["Lc": Sighting(count: 38), "L11f16": Sighting(count: 30)]
                ],
                "highway=residential": [given([0x0c]): ["Lc": Sighting(count: 10), "L11f17": Sighting(count: 26)]],
                "highway=tertiary": [
                    given([0x0c, 0x10804], own: 0x10804): ["Lc": Sighting(count: 21)],
                    given([0x05]): ["L11f12": Sighting(count: 900)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x0c: 0x11f17, 0x10803: 0x11f16, 0x10804: 0x11f12, 0x05: 0x11f12])
    }

    func testOfNumbersOfTheSameZoomsTheObjectsOwnIsTheFirst() throws {
        let rules = try index(
            polygons: """
                natural=wood [0x50 resolution 22 continue]
                natural=wood [0x51 resolution 22]
                """
        )
        let ported = mapped(
            rules,
            zooms: ["A20": [22: 1, 24: 1], "A21": [18: 1, 24: 1]],
            byNumbers: [
                "natural=wood": [
                    given([0x50, 0x51], own: 0x51): ["A20": Sighting(count: 90), "A21": Sighting(count: 90)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x51: 0x20, 0x50: 0x21])
    }

    func testPicturesAndBlanksOfLinesAreComparedByLength() throws {
        let rules = try index(
            lines: """
                highway=secondary [0x04 resolution 20]
                highway=primary [0x03 resolution 20]
                """
        )
        let ported = measured(
            rules,
            pictures: [0x20],
            blanks: [0x21],
            byNumbers: [
                "highway=secondary": [
                    given([0x04]): [
                        "L20": Sighting(count: 3, extent: 900), "L21": Sighting(count: 10, extent: 1000)
                    ]
                ],
                // Blank here is the look, so 0x21 lies under nothing.
                "highway=primary": [given([0x03]): ["L21": Sighting(count: 10, extent: 5000)]]
            ]
        )
        XCTAssertEqual(ported, [0x04: 0x20, 0x03: 0x21])
    }

    func testABlankNumberUnderPicturesIsNoLookEvenWhereItIsLonger() throws {
        let rules = try index(
            lines: """
                highway=secondary [0x04 resolution 20]
                highway=residential [0x06 resolution 20]
                """
        )
        let ported = measured(
            rules,
            pictures: [0x20, 0x22],
            blanks: [0x21],
            byNumbers: [
                "highway=secondary": [
                    given([0x04]): [
                        "L20": Sighting(count: 9, extent: 150), "L21": Sighting(count: 9, extent: 385)
                    ]
                ],
                "highway=residential": [
                    given([0x06]): [
                        "L22": Sighting(count: 9, extent: 264), "L21": Sighting(count: 9, extent: 100)
                    ]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x04: 0x20, 0x06: 0x22])
    }

    func testAShortLineOfManyPiecesIsNoZoomOfTheMeaning() throws {
        let rules = try index(
            lines: """
                highway=trunk [0x02 resolution 22 continue]
                highway=trunk [0x03 resolution 12-21]
                """
        )
        for (extent, far) in [(50.0, 0x20), (500, 0x21)] {
            let ported = measured(
                rules,
                pictures: [0x20, 0x21],
                zooms: ["L20": [24: 1], "L21": [18: 1]],
                byNumbers: [
                    "highway=trunk": [
                        given([0x02, 0x03], own: 0x03): [
                            "L20": Sighting(count: 10, extent: 1000), "L21": Sighting(count: 100, extent: extent)
                        ]
                    ]
                ]
            )
            XCTAssertEqual(ported, [0x02: 0x20, 0x03: far], "\(extent)")
        }
    }

    func testOfPicturesThatFitAlikeTheLongerIsTaken() throws {
        let rules = try index(lines: "highway=trunk [0x02 resolution 22]\n")
        let ported = measured(
            rules,
            pictures: [0x20, 0x21],
            byNumbers: [
                "highway=trunk": [
                    given([0x02]): [
                        "L20": Sighting(count: 10, extent: 900), "L21": Sighting(count: 10, extent: 800)
                    ]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x02: 0x20])
    }

    func testTheLookOfASharedLineIsWeighedByLength() throws {
        let rules = try index(
            lines: """
                highway=track [0x0a resolution 22]
                highway=raceway [0x0a resolution 22]
                """
        )
        let ported = measured(
            rules,
            pictures: [0x20],
            blanks: [0x21],
            byNumbers: [
                "highway=track": [given([0x0a]): ["L20": Sighting(count: 10, extent: 900)]],
                "highway=raceway": [given([0x0a]): ["L21": Sighting(count: 100, extent: 1000)]]
            ]
        )
        XCTAssertEqual(ported, [0x0a: 0x20])
    }

    func testANumberOfAnotherTagTakesThePictureOfItsObjects() throws {
        let rules = try index(
            lines: """
                junction=roundabout [0x0c resolution 24 continue]
                junction=roundabout [0x10801 resolution 18]
                highway=trunk [0x02 resolution 15]
                """
        )
        let ported = mapped(
            rules,
            zooms: ["Lc": [24: 1], "L3": [18: 1, 24: 1]],
            byNumbers: [
                "highway=trunk": [
                    given([0x0c, 0x10801], own: 0x10801): ["Lc": Sighting(count: 10)],
                    given([0x02]): ["L3": Sighting(count: 300)]
                ]
            ]
        )
        XCTAssertEqual(ported, [0x0c: 0x0c, 0x10801: 0x03, 0x02: 0x03])
    }

    /// 1 of 3 roads of every class is one-way, and lies under the same arrows.
    func testAMarkOnSomeOfAllRoadsIsNoPictureOfAFewOfThem() throws {
        let rules = try index(
            lines: """
                highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
                highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
                """
        )
        let ported = mapped(
            rules,
            byNumbers: [
                "highway=trunk": [given([0x02]): ["L1": Sighting(count: 21), "L10e14": Sighting(count: 22)]],
                "highway=residential": [given([0x06]): ["L6": Sighting(count: 900), "L10e14": Sighting(count: 300)]]
            ]
        )
        XCTAssertEqual(ported, [0x02: 0x01, 0x06: 0x06])
    }

    /// Steps are paths, those with a handrail have a mark over it.
    func testTheSharedPictureOfAllGoesBeforeAMarkOnSomeOfThem() throws {
        let rules = try index(
            lines: """
                highway=steps [0x0f resolution 24]
                highway=path [0x0e resolution 22]
                """
        )
        for (marked, picture) in [(127, 0x0d), (128, 0x11f1a), (160, 0x11f1a)] {
            let ported = mapped(
                rules,
                byNumbers: [
                    "highway=steps": [
                        given([0x0f]): ["Ld": Sighting(count: 160), "L11f1a": Sighting(count: marked)]
                    ],
                    "highway=path": [given([0x0e]): ["Ld": Sighting(count: 5000)]]
                ]
            )
            XCTAssertEqual(ported, [0x0f: picture, 0x0e: 0x0d], "\(marked)")
        }
    }

    /// The map is older: the longest of these roads were of the class below, and have its picture.
    func testALineOnMostOfTheRoadsIsNoMarkOverALongerOne() throws {
        let rules = try index(
            lines: """
                highway=secondary [0x04 road_class=2 road_speed=3 resolution 20]
                highway=tertiary [0x05 road_class=1 road_speed=3 resolution 21]
                """
        )
        for (count, picture) in [(79, 5), (80, 4)] {
            let ported = measured(
                rules,
                pictures: [4, 5],
                byNumbers: [
                    "highway=secondary": [
                        given([4]): [
                            "L4": Sighting(count: count, extent: 60), "L5": Sighting(count: 100, extent: 100)
                        ]
                    ],
                    "highway=tertiary": [given([5]): ["L5": Sighting(count: 5000, extent: 5000)]]
                ]
            )
            XCTAssertEqual(ported[4], picture, "\(count)")
        }
    }

    /// The military airfields are the largest, and their picture is that of all military land.
    func testOfAreasTheNumberTellsAndNotTheGround() throws {
        let rules = try index(
            lines: "",
            polygons: "aeroway=aerodrome [0x07 resolution 20]\nlanduse=military [0x04 resolution 20]\n"
        )
        let ported = measured(
            rules,
            .polygon,
            pictures: [0x04, 0x2d],
            byNumbers: [
                "aeroway=aerodrome": [
                    given([7]): ["A4": Sighting(count: 3, extent: 900), "A2d": Sighting(count: 3, extent: 100)]
                ],
                "landuse=military": [given([4]): ["A4": Sighting(count: 120, extent: 5000)]]
            ]
        )
        XCTAssertEqual(ported, [0x07: 0x2d, 0x04: 0x04])
    }

    /// Of a railway the main track is long and the sidings are many.
    func testOfLinesWithPicturesOfTheirOwnTheLongerIsTaken() throws {
        let rules = try index(lines: "railway=rail [0x14 resolution 22]\n")
        for (main, picture) in [(600.0, 0x12103), (400, 0x12113)] {
            let ported = measured(
                rules,
                pictures: [0x12103, 0x12113],
                byNumbers: [
                    "railway=rail": [
                        given([0x14]): [
                            "L12103": Sighting(count: 200, extent: main), "L12113": Sighting(count: 700, extent: 420)
                        ]
                    ]
                ]
            )
            XCTAssertEqual(ported, [0x14: picture])
        }
    }

    /// Of 2 roads of 1 number the longer has fewer pieces.
    func testOfLinesOverTheSameObjectsTheBetterFittingIsTakenByLengthOrByNumber() throws {
        let rules = try index(
            lines: """
                highway=secondary [0x04 road_class=2 road_speed=3 resolution 20]
                highway=tertiary [0x05 road_class=1 road_speed=3 resolution 21]
                """
        )
        for (extent, picture) in [(79.0, 5), (80, 4)] {
            let ported = measured(
                rules,
                pictures: [4, 5],
                byNumbers: [
                    "highway=secondary": [
                        given([4]): [
                            "L4": Sighting(count: 70, extent: extent), "L5": Sighting(count: 100, extent: 100)
                        ]
                    ],
                    "highway=tertiary": [given([5]): ["L5": Sighting(count: 5000, extent: 5000)]]
                ]
            )
            XCTAssertEqual(ported[4], picture, "\(extent)")
        }
    }

    private func given(_ numbers: Set<Int>, own: Int? = nil, isCertain: Bool = true) -> RuledNumbers {
        RuledNumbers(numbers: numbers, own: own ?? numbers.first, isCertain: isCertain)
    }

    /// Ours to theirs.
    private func mapped(
        _ rules: RuleSetIndex,
        zooms: [String: [Int: Int]] = [:],
        theirs: String? = nil,
        byNumbers: [String: [RuledNumbers: [String: Sighting]]],
        claimed: [String: Int] = [:]
    ) -> [Int: Int] {
        // Of lines without a length each is 1 long.
        let byNumbers = byNumbers.mapValues { shares in
            shares.mapValues { $0.mapValues { Sighting(count: $0.count, extent: max($0.extent, Double($0.count))) } }
        }
        var totals = byNumbers.mapValues { shares in
            shares.values.reduce(into: [String: Int]()) { sum, drawn in
                for (key, seen) in drawn { sum[key, default: 0] += seen.count }
            }
        }
        if !claimed.isEmpty { totals[StylePort.claimedBuilding] = claimed }
        let ported = PortMapping(
            codesByTag: totals,
            rules: rules,
            theirZooms: zooms,
            theirTyp: theirs.map(TypSource.parse),
            byNumbers: byNumbers
        ).ported()
        return Dictionary(uniqueKeysWithValues: ported.map { ($0.ours, $0.theirs) })
    }

    /// Ours to theirs, by lines and areas of these extents.
    private func measured(
        _ rules: RuleSetIndex,
        _ kind: MapElementKind = .line,
        pictures: [Int],
        blanks: [Int] = [],
        zooms: [String: [Int: Int]] = [:],
        byNumbers: [String: [RuledNumbers: [String: Sighting]]]
    ) -> [Int: Int] {
        func section(_ number: Int, _ pixels: String) -> String {
            "[_\(kind)]\nType=0x\(String(number, radix: 16))\n\(pixels)\n[end]\n"
        }
        let typ =
            pictures.map { section($0, "LineWidth=4\nXpm=\"0 0 1 0\"\n\"1 c #FFD000\"") }
            + blanks.map { section($0, "Xpm=\"2 1 2 1\"\n\"a c none\"\n\"b c none\"\n\"ab\"") }
        let totals = byNumbers.mapValues { shares in
            shares.values.reduce(into: [String: Sighting]()) {
                $0.merge($1) { Sighting(count: $0.count + $1.count, extent: $0.extent + $1.extent) }
            }
        }
        let ported = PortMapping(
            codesByTag: totals.mapValues { $0.mapValues(\.count) },
            theirExtents: totals.mapValues { $0.mapValues(\.extent) },
            rules: rules,
            theirZooms: zooms,
            theirTyp: TypSource.parse(typ.joined()),
            byNumbers: byNumbers
        ).ported()
        return Dictionary(uniqueKeysWithValues: ported.map { ($0.ours, $0.theirs) })
    }
}
