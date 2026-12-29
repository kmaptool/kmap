import XCTest

@testable import kmap

final class SheetWriterTests: DeriveTestCase {
    func testAForeignCodeRewritesItsRule() {
        var seed: Int64 = 0
        let report = derive([
            "A52": forCode(
                .area,
                0x52,
                seed: &seed,
                [(["landuse": "forest"], 10)]
            )
        ])
        XCTAssertEqual(report.outcomes["A52"]?.status, .resolved)
        XCTAssertEqual(
            report.sheet,
            """
            @@ polygons
            - landuse=forest & leaf_type=needleleaved [0x57 resolution 22]
            + landuse=forest & leaf_type=needleleaved [0x52 resolution 22]
            @@ polygons
            - landuse=forest [0x50 resolution 19]
            + landuse=forest [0x52 resolution 19]
            """
        )
    }

    func testALayeredStyleStacksContinueLines() {
        // 2 codes over the same ways are layers; the seed is wound back so both witness the same
        // elements.
        var seed: Int64 = 0
        let casing = forCode(.line, 0x10206, seed: &seed, [(["highway": "residential"], 40)])
        seed = 0
        let fill = forCode(.line, 0x11615, seed: &seed, [(["highway": "residential"], 90)])
        let report = derive(["L10206": casing, "L11615": fill])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
            + highway=residential [0x10206 resolution 22 continue]
            + highway=residential [0x11615 resolution 22 continue]
            + highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
            """,
            "both their strokes are drawn, and the road underneath still routes"
        )
    }

    func testARoadKeepsALineItCanRouteOn() {
        var seed: Int64 = 0
        let report = derive([
            "L11f16": forCode(
                .line,
                0x11f16,
                seed: &seed,
                [(["highway": "trunk"], 500)]
            )
        ])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            + highway=trunk [0x11f16 resolution 15 continue]
            + highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            """
        )
    }

    func testAPlainTypeJustTakesTheRule() {
        var seed: Int64 = 0
        let report = derive([
            "L0d": forCode(
                .line,
                0x0d,
                seed: &seed,
                [(["highway": "trunk"], 500)]
            )
        ])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            + highway=trunk [0x0d road_class=4 road_speed=5 resolution 15]
            """
        )
    }

    func testACodeCoveringAFamilyClaimsBothRules() {
        var seed: Int64 = 0
        let report = derive([
            "L10202": forCode(
                .line,
                0x10202,
                seed: &seed,
                [
                    (["highway": "trunk"], 70),
                    (["highway": "trunk_link"], 20)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L10202"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("- highway=trunk [0x02"))
        XCTAssertTrue(report.sheet.contains("+ highway=trunk [0x10202"))
        XCTAssertTrue(report.sheet.contains("- highway=trunk_link [0x09"))
        XCTAssertTrue(report.sheet.contains("+ highway=trunk_link [0x10202"))
    }

    func testARuleWrittenOverTwoLinesIsStillReAimed() {
        var seed: Int64 = 0
        let report = derive([
            "L11519": forCode(
                .line,
                0x11519,
                seed: &seed,
                [(["railway": "rail"], 40)]
            )
        ])
        XCTAssertEqual(report.outcomes["L11519"]?.status, .resolved)
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - (railway=rail | railway=tram) & !(tunnel=yes)
            -     [0x14 resolution 22]
            + (railway=rail | railway=tram) & !(tunnel=yes)
            +     [0x11519 resolution 22]
            """,
            "both lines in the anchor, both written back — half a rule left behind is"
                + " what mkgmap calls a stack size of zero"
        )
    }

    func testARuleWhoseConditionRepeatsAnchorsNothing() {
        // 2 rules open with the same condition, so no substitution is offered.
        var seed: Int64 = 0
        let report = derive([
            "L1161c": forCode(
                .line,
                0x1161c,
                seed: &seed,
                [(["highway": "corridor"], 30)]
            )
        ])
        XCTAssertFalse(report.sheet.contains("highway=corridor [0x17"))
        XCTAssertFalse(report.sheet.contains("- highway=corridor"))
    }

    func testACodeStandingForTwoMeaningsGetsBothRules() {
        var seed: Int64 = 0
        let report = derive([
            "A1e": forCode(
                .area,
                0x1e,
                seed: &seed,
                [
                    (["historic": "archaeological_site"], 86),
                    (["historic": "ruins"], 70)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["A1e"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("+ historic=archaeological_site [0x1e"))
        XCTAssertTrue(report.sheet.contains("+ historic=ruins [0x1e"))
    }

    func testTwoCodesOverDifferentElementsAreNotLayers() {
        var seed: Int64 = 0
        let report = derive([
            "L11f12": forCode(.line, 0x11f12, seed: &seed, [(["highway": "path"], 30)]),
            "L10e11": forCode(.line, 0x10e11, seed: &seed, [(["highway": "path"], 41)])
        ])
        XCTAssertFalse(report.sheet.contains("continue"))
        XCTAssertTrue(report.sheet.contains("+ highway=path [0x10e11"))
    }

    func testTheRulesOwnCodeIsNotLayeredOverItself() {
        // Their trunks drawn with the plain code the rule emits and with an extended stroke.
        var seed: Int64 = 0
        let plain = forCode(.line, 0x02, seed: &seed, [(["highway": "trunk"], 40)])
        seed -= 40
        let stroke = forCode(.line, 0x11f14, seed: &seed, [(["highway": "trunk"], 40)])
        let report = derive(["L2": plain, "L11f14": stroke])
        let sheet = report.sheet
        XCTAssertTrue(sheet.contains("[0x11f14"), sheet)
        XCTAssertEqual(
            sheet.components(separatedBy: "+ highway=trunk [0x02").count - 1,
            1,
            "the plain code appears once, as the routable line"
        )
    }

    func testARuleOfAnUndrawnNumberIsReAimedAtNothing() throws {
        let forest = try rule("landuse=forest [", .area)
        let claims = [claim(0x52, 1...10, forest)]
        XCTAssertTrue(sheet(forest, .area, claims).contains("+ landuse=forest [0x52 resolution 19]"))
        XCTAssertEqual(sheet(forest, .area, claims, undrawn: .of([.area: [0x50]])), [])
    }

    func testCodesOfTheSameObjectsDoNotSplitARule() throws {
        let gates = try rule("(barrier=gate | barrier=bollard)", .line)
        func codes(_ gate: ClosedRange<Int64>, _ bollard: ClosedRange<Int64>) -> [CodeEvidence] {
            [claim(0x3201, gate, gates, tag: "barrier=gate"), claim(0x3202, bollard, gates, tag: "barrier=bollard")]
        }
        XCTAssertEqual(sheet(gates, .line, codes(1...10, 11...19)).filter { $0.hasPrefix("+ (barrier") }.count, 2)
        let layered = sheet(gates, .line, codes(1...10, 2...10)).filter { $0.hasPrefix("+ (barrier") }
        XCTAssertEqual(layered.count, 2, "\(layered)")
        XCTAssertTrue(layered.allSatisfy { $0.hasPrefix("+ (barrier=gate | barrier=bollard)") }, "\(layered)")
    }

    func testThePictureOfTheRecoveredStyleLeadsItsRule() throws {
        let forest = try rule("landuse=forest [", .area)
        let claims = [claim(0x52, 1...10, forest)]
        let reading = MiniRuleBook.reading(
            .area,
            0x53,
            foreign: true,
            ["a": MiniRuleBook.bucket([forest], tag: "landuse=forest", count: 5, first: 100)]
        )
        let sheet = sheet(
            forest,
            .area,
            claims,
            ported: [PortedCode(ours: 0x50, theirs: 0x53, kind: .polygon, meaning: "landuse=forest", witnesses: 5)],
            readings: [DeriveKeys.code(.area, 0x53): reading]
        )
        XCTAssertEqual(sheet.last, "+ landuse=forest [0x53 resolution 19]")
    }

    func testARuleGoesToWhatDrewTheObjectsOfItsNumber() throws {
        let forest = try rule("landuse=forest [", .area)
        let claims = [claim(0x52, 1...40, forest), claim(0x53, 101...110, forest)]
        XCTAssertEqual(sheet(forest, .area, claims).last, "+ landuse=forest [0x52 resolution 19]")
        // Without any that the strongest claim drew they are the objects of another rule.
        for (strongest, number) in [(3, "0x53"), (0, "0x52")] {
            var witnesses = RuleWitnesses(), drawn = ["A53": Sighting(count: 10)]
            if strongest > 0 { drawn["A52"] = Sighting(count: strongest) }
            witnesses.numbers = NumberWitnesses([
                "landuse=forest": [RuledNumbers(numbers: [0x50], own: 0x50, isCertain: true): drawn]
            ])
            XCTAssertEqual(
                sheet(forest, .area, claims, witnesses: witnesses).last,
                "+ landuse=forest [\(number) resolution 19]"
            )
        }
    }

    /// Few of all objects of the claims, but they are those of the rule or of a road with its number.
    func testTheObjectsOfARuleAndOfARoadTellWithoutTheStrongestClaim() throws {
        let numbers = ObjectNumbers(directory: folder)
        let forest = try rule("landuse=forest [", .area), track = try rule("highway=residential", .line)
        let kept = try XCTUnwrap(numbers.read(.polygon, ["landuse": "forest"]).rule)
        var report = RecoveryReport()
        report.byRule = [.polygon: [kept: [0x53: ZoomTally(count: 10)]]]
        let residential = RuledNumbers(numbers: [0x06], own: 0x06, isCertain: true)
        report.byNumbers = ["highway=residential": [residential: ["L10f03": Sighting(count: 10)]]]
        let witnesses = RuleWitnesses(report, numbers)
        XCTAssertEqual(
            sheet(forest, .area, [claim(0x52, 1...40, forest), claim(0x53, 101...110, forest)], witnesses: witnesses)
                .last,
            "+ landuse=forest [0x53 resolution 19]"
        )
        let road = sheet(
            track,
            .line,
            [claim(0x10f02, 1...40, track), claim(0x10f03, 101...110, track)],
            witnesses: witnesses
        )
        XCTAssertTrue(road.contains("+ highway=residential [0x10f03 resolution 22 continue]"), "\(road)")
    }

    func testOverABareRoadLieTheLayersOfItsPicture() throws {
        // The bare code covers other ways too: its objects are not those of the pictures.
        let trunk = try rule("highway=trunk", .line)
        let typ = drawn(["0x10f01", "0x10f02"], as: "_line")
        let claims = [claim(0x02, 101...140, trunk), claim(0x10f01, 1...30, trunk), claim(0x10f02, 1...25, trunk)]
        XCTAssertEqual(
            sheet(trunk, .line, claims, typ: typ).filter { $0.hasPrefix("+") },
            [
                "+ highway=trunk [0x10f02 resolution 15 continue]", "+ highway=trunk [0x10f01 resolution 15 continue]",
                "+ highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]"
            ]
        )
    }

    func testAPictureGoesBeforeABlankNumberSeenMore() throws {
        let forest = try rule("landuse=forest [", .area)
        let claims = [claim(0x52, 1...40, forest), claim(0x53, 101...130, forest)]
        for (typ, code) in [(nil, "0x52"), (drawn(["0x53"], as: "_polygon"), "0x53")] {
            XCTAssertEqual(
                sheet(forest, .area, claims, zoom: 22, typ: typ).last,
                "+ landuse=forest [\(code) resolution 19-22]"
            )
        }
    }

    /// Too few objects tell of the rule itself, so it ends where its picture does.
    func testAPictureSeenOnlyFurtherOutEndsThere() throws {
        let forest = try rule("landuse=forest [", .area)
        var undrawn = UndrawnRules()
        for (count, own, zoom, end) in [
            (2, 0x52, 21, "0x52 resolution 19-21"), (2, 0x52, 24, "0x52 resolution 19"),
            (2, 0x50, 21, "0x50 resolution 19-21"), (2, 0x50, 24, nil), (20, 0x52, 21, "0x52 resolution 19")
        ] {
            undrawn.rules = .of([(["landuse": "forest"], .of(count))], .area, in: folder)
            XCTAssertEqual(
                sheet(forest, .area, [claim(own, 1...30, forest)], zoom: zoom, undrawn: undrawn)
                    .last { $0.hasPrefix("+") },
                end.map { "+ landuse=forest [\($0)]" },
                "\(count) \(own) \(zoom)"
            )
        }
    }

    func testARuleThatEndsWhereItsPictureDoesStays() throws {
        try FileTools.write("landuse=retail [0x12 resolution 20-23]\n", to: folder.appendingPathComponent("polygons"))
        rules = DefaultRuleBookReader.book(from: folder)
        let retail = try rule("landuse=retail", .area)
        XCTAssertEqual(sheet(retail, .area, [claim(0x12, 1...30, retail)], zoom: 23), [])
        XCTAssertEqual(
            sheet(retail, .area, [claim(0x12, 1...30, retail)], zoom: 21).last,
            "+ landuse=retail [0x12 resolution 20-21]"
        )
        XCTAssertEqual(
            sheet(retail, .area, [claim(0x12, 1...30, retail)], zoom: 24).last,
            "+ landuse=retail [0x12 resolution 20-24]"
        )
    }

    /// Few of the grounds are there close up, by the number of the houses on them.
    func testARuleOfFurtherOutTakesNoZoomWhereMostIsMissing() throws {
        try FileTools.write("landuse=retail [0x12 resolution 20-23]\n", to: folder.appendingPathComponent("polygons"))
        rules = DefaultRuleBookReader.book(from: folder)
        let retail = try rule("landuse=retail", .area)
        for (count, end) in [
            (GroundCount.of(28, absent: 62), nil), (.of(62, absent: 28), "+ landuse=retail [0x13 resolution 20-24]")
        ] {
            var undrawn = UndrawnRules()
            undrawn.rules = .of([(["landuse": "retail"], count)], .area, in: folder)
            XCTAssertEqual(
                sheet(retail, .area, [claim(0x13, 1...63, retail)], zoom: 24, undrawn: undrawn)
                    .last { $0.hasPrefix("+") },
                end
            )
        }
    }

    /// A 2nd icon over the same objects, seen as often.
    func testTheCodeOfTheRuleClosesItUnderAnother() throws {
        let forest = try rule("landuse=forest [", .area)
        XCTAssertEqual(
            sheet(forest, .area, [claim(0x50, 1...9, forest), claim(0x52, 1...9, forest)]).filter { $0.hasPrefix("+") },
            ["+ landuse=forest [0x52 resolution 19 continue]", "+ landuse=forest [0x50 resolution 19]"]
        )
        XCTAssertEqual(
            sheet(forest, .area, [claim(0x50, 1...9, forest), claim(0x52, 11...29, forest)]).last,
            "+ landuse=forest [0x52 resolution 19]",
            "over other objects"
        )
    }

    func testWhatIsDrawnOnlyFurtherOutEndsThere() throws {
        let forest = try rule("landuse=forest [", .area)
        var undrawn = UndrawnRules()
        undrawn.rules = .of([(["landuse": "forest"], .of(absent: 90, far: 30))], .area, in: folder)
        for (own, code) in [(0x52, "0x52"), (0x50, "0x50")] {
            let claims = [claim(own, 1...30, forest), claim(0x53, 41...60, forest)]
            let zooms = [own: [20: 20, 21: 10], 0x53: [21: 5, 24: 15]]
            XCTAssertEqual(
                sheet(forest, .area, claims, zooms: zooms, undrawn: undrawn).filter { $0.hasPrefix("+") },
                ["+ landuse=forest [\(code) resolution 19-21]"]
            )
        }
    }

    /// A road only by the codes left once the zooms are shared.
    func testAlternativesOfDifferentZoomsAreSplit() throws {
        try FileTools.write(
            "landuse=meadow | landuse=grass [0x55 resolution 20]\n",
            to: folder.appendingPathComponent("polygons")
        )
        try FileTools.write(
            "highway=road | highway=bridleway [0x06 road_class=0 road_speed=1 resolution 20]\n",
            to: folder.appendingPathComponent("lines")
        )
        rules = DefaultRuleBookReader.book(from: folder)
        for (first, second, kind, split) in [
            (
                "landuse=meadow", "landuse=grass", ElementKind.area,
                ["+ (landuse=meadow) [0x1c resolution 20]", "+ (landuse=grass) [0x17 resolution 20]"]
            ), ("highway=road", "highway=bridleway", .line, [])
        ] {
            let both = try rule(first, kind)
            let claims = [claim(0x1c, 1...50, both, tag: first), claim(0x17, 101...190, both, tag: second)]
            XCTAssertEqual(
                sheet(both, kind, claims, zooms: [0x1c: [20: 10, 24: 40], 0x17: [24: 90]])
                    .filter { $0.hasPrefix("+ (") },
                split
            )
        }
    }

    /// A number of churches over all amenities.
    func testANumberOfOneKindIsNotThatOfTheFamily() throws {
        try FileTools.write(
            "amenity=* & area!=no\n    [0x23 resolution 24]\n",
            to: folder.appendingPathComponent("polygons")
        )
        rules = DefaultRuleBookReader.book(from: folder)
        let family = try rule("amenity=*", .area), church = "amenity=place_of_worship"
        let claims = [claim(0x52, 1...10, family, tag: church)]
        for (banks, isWhole) in [(2, true), (3, false)] {
            var undrawn = UndrawnRules()
            undrawn.rules = .of(
                [(["amenity": "place_of_worship"], .of(10)), (["amenity": "bank"], .of(banks))],
                .area,
                in: folder
            )
            let anchor = ["@@ polygons", "- amenity=* & area!=no", "-     [0x23 resolution 24]"]
            XCTAssertEqual(
                sheet(family, .area, claims, undrawn: undrawn),
                anchor
                    + (isWhole
                        ? ["+ amenity=* & area!=no", "+     [0x52 resolution 24]"]
                        : [
                            "+ (\(church)) & area!=no", "+     [0x52 resolution 24]", "+ amenity=* & area!=no",
                            "+     [0x23 resolution 24]"
                        ])
            )
        }
    }

    func testAFamilyRuleThatGoesOnIsWithoutTheKindsThatHaveTheirOwn() throws {
        try FileTools.write("amenity=* [0x23 resolution 24 continue]\n", to: folder.appendingPathComponent("polygons"))
        rules = DefaultRuleBookReader.book(from: folder)
        let family = try rule("amenity=*", .area), church = "amenity=place_of_worship"
        var undrawn = UndrawnRules()
        undrawn.rules = .of(
            [(["amenity": "place_of_worship"], .of(10)), (["amenity": "bank"], .of(3))],
            .area,
            in: folder
        )
        XCTAssertEqual(
            sheet(family, .area, [claim(0x52, 1...10, family, tag: church)], undrawn: undrawn),
            [
                "@@ polygons", "- amenity=* [0x23 resolution 24 continue]",
                "+ (\(church)) [0x52 resolution 24 continue]",
                "+ amenity=* & amenity!=place_of_worship [0x23 resolution 24 continue]"
            ]
        )
    }

    /// Streets are many and short.
    func testARoadHasTheStrokeOfMostOfItsLength() throws {
        let trunk = try rule("highway=trunk", .line)
        for (length, stroke) in [(90.0, 0x10e14), (900, 0x10e15)] {
            var report = RecoveryReport()
            report.byRule = [
                .line: [
                    0: [
                        0x10e14: ZoomTally(count: 40, zooms: [24: 40], extents: [24: 100]),
                        0x10e15: ZoomTally(count: 20, zooms: [24: 20], extents: [24: length])
                    ]
                ]
            ]
            let claims = [claim(0x10e14, 1...40, trunk), claim(0x10e15, 101...120, trunk)]
            let written = sheet(
                trunk,
                .line,
                claims,
                zooms: [0x10e14: [24: 40], 0x10e15: [24: 20]],
                witnesses: RuleWitnesses(report, ObjectNumbers(directory: folder))
            )
            XCTAssertEqual(
                written.filter { $0.contains(String(stroke, radix: 16)) }.count,
                1,
                "\(length) \(written)"
            )
            XCTAssertEqual(written.filter { $0.contains("0x10e1") }.count, 1)
        }
    }

    /// Gravel is longer than asphalt, and asphalt is in more pieces.
    func testUnderAStrokeARoadHasTheNumberOfMostOfItsObjects() throws {
        let trunk = try rule("highway=trunk", .line)
        for (roads, number) in [
            ([0x10e14: 12, 0x0b: 6], "0x0b"), ([0x10e14: 13, 0x0b: 6], "0x02"), ([0x10e14: 8, 0x0b: 5], "0x02"),
            ([:], "0x02")
        ] as [([Int: Int], String)] {
            for zooms in [[20: 40, 24: 40], [20: 40]] {
                var report = RecoveryReport()
                report.byRoad = [0: roads]
                let written = sheet(
                    trunk,
                    .line,
                    [claim(0x10e14, 1...40, trunk)],
                    zooms: [0x10e14: zooms],
                    witnesses: RuleWitnesses(report, ObjectNumbers(directory: folder))
                )
                XCTAssertEqual(
                    written.last,
                    "+ highway=trunk [\(number) road_class=4 road_speed=5 resolution 15]",
                    "\(written)"
                )
                XCTAssertTrue(written.contains { $0.contains("0x10e14") })
            }
        }
    }

    func testARoadIsRoutedByTheNumberOfMostOfItsObjects() throws {
        let trunk = try rule("highway=trunk", .line)
        let name = try XCTUnwrap(RuleName(trunk))
        func witnesses(_ drawn: [Int: Int]) throws -> RuleWitnesses {
            var report = RecoveryReport()
            report.byRule = [.line: [0: drawn.mapValues { ZoomTally(count: $0, zooms: [24: $0]) }]]
            let numbers = ObjectNumbers(directory: folder)
            XCTAssertEqual(numbers.name(of: 0, .line), name)
            return RuleWitnesses(report, numbers)
        }
        let road = "[0x02 road_class=4 road_speed=5 resolution 15]", typ = drawn(["0x10f02"], as: "_line")
        for (drawn, rules) in [
            // The commonest number is of another road, and the number of these is not claimed.
            ([0x0b: 30, 0x07: 5], ["[0x0b road_class=4 road_speed=5 resolution 15]"]),
            ([0x0b: 5, 0x07: 5], ["[0x07 road_class=4 road_speed=5 resolution 15]"]),
            ([0x0b: 30, 0x07: 30], ["[0x07 road_class=4 road_speed=5 resolution 15]"]),
            (
                [0x0b: 30, 0x10f02: 20],
                ["[0x10f02 resolution 15 continue]", "[0x0b road_class=4 road_speed=5 resolution 15]"]
            ),
            ([0x0b: 30, 0x10f02: 14], ["[0x0b road_class=4 road_speed=5 resolution 15]"]),
            ([0x02: 30, 0x10f02: 20], ["[0x10f02 resolution 15 continue]", road]),
            ([0x0b: 4, 0x10f02: 4], ["[0x10f02 resolution 15 continue]", road])
        ] as [([Int: Int], [String])] {
            let claimed = drawn.keys.filter { $0 != 0x0b && $0 != 0x02 }.map { claim($0, 1...20, trunk) }
            XCTAssertEqual(
                sheet(trunk, .line, claimed, typ: typ, witnesses: try witnesses(drawn)).filter { $0.hasPrefix("+") },
                rules.map { "+ highway=trunk " + $0 },
                "\(drawn)"
            )
        }
    }

    func testARoadWhoseNumberIsClaimedKeepsItsClaims() throws {
        let trunk = try rule("highway=trunk", .line)
        var report = RecoveryReport()
        report.byRule = [.line: [0: [0x0b: ZoomTally(count: 30), 0x10f02: ZoomTally(count: 20)]]]
        let claims = [claim(0x0b, 1...30, trunk), claim(0x10f02, 101...120, trunk)]
        XCTAssertEqual(
            sheet(trunk, .line, claims, witnesses: RuleWitnesses(report, ObjectNumbers(directory: folder)))
                .filter { $0.hasPrefix("+") },
            ["+ highway=trunk [0x0b road_class=4 road_speed=5 resolution 15]"]
        )
    }

    /// Cycleways, drawn further out too, among the paths that are cycleways to kmap.
    func testANumberOfFewObjectsOfARoadIsNoStrokeOfIt() throws {
        let trunk = try rule("highway=trunk", .line)
        for (count, isStroke) in [(14, false), (15, true)] {
            var report = RecoveryReport()
            let few = ZoomTally(count: count, zooms: [22: count, 24: count])
            report.byRule = [.line: [0: [0x0b: ZoomTally(count: 30, zooms: [24: 30]), 0x04: few]]]
            let entry = sheet(
                trunk,
                .line,
                [claim(0x04, 1...20, trunk)],
                zooms: [0x04: [22: 20, 24: 20]],
                witnesses: RuleWitnesses(report, ObjectNumbers(directory: folder))
            )
            XCTAssertEqual(entry.contains { $0.contains("[0x04 ") }, isStroke, "\(entry)")
        }
    }

    /// Small woods are drawn close up only, large ones at all zooms: these are most of the ground, or not.
    func testAPictureOfFewObjectsTakesNoZoomWhereTheRestIsNotDrawn() throws {
        let forest = try rule("landuse=forest [", .area), numbers = ObjectNumbers(directory: folder)
        let read = try XCTUnwrap(numbers.read(.polygon, ["landuse": "forest"]).rule)
        for (ground, isStroke) in [(50.0, false), (900.0, true)] {
            var report = RecoveryReport()
            report.byRule[.polygon] = [
                read: [
                    0x52: ZoomTally(count: 90, zooms: [24: 90], extents: [24: 900]),
                    0x53: ZoomTally(count: 20, zooms: [20: 20, 24: 20], extents: [20: ground, 24: ground])
                ]
            ]
            let entry = sheet(
                forest,
                .area,
                [claim(0x52, 1...90, forest), claim(0x53, 101...120, forest)],
                zooms: [0x52: [24: 90], 0x53: [20: 20, 24: 20]],
                witnesses: RuleWitnesses(report, numbers)
            )
            XCTAssertEqual(entry.contains { $0.hasPrefix("+ ") && $0.contains("[0x53 ") }, isStroke, "\(entry)")
        }
    }

    /// Large woods have a picture of their own further out. Areas are compared by count or ground, not by length.
    func testThePictureOfTheZoomCloserUpStaysWhileItIsNotOfFew() throws {
        let forest = try rule("landuse=forest [", .area), numbers = ObjectNumbers(directory: folder)
        let read = try XCTUnwrap(numbers.read(.polygon, ["landuse": "forest"]).rule)
        let close = [21: 12, 22: 150, 24: 1900], further = [20: 200, 21: 330, 22: 343]
        var report = RecoveryReport()
        report.byRule[.polygon] = [
            read: [
                0x52: ZoomTally(count: 1900, zooms: close, extents: [21: 5, 22: 70, 24: 120]),
                0x53: ZoomTally(count: 343, zooms: further, extents: [20: 60, 21: 80, 22: 27])
            ]
        ]
        let entry = sheet(
            forest,
            .area,
            [claim(0x52, 1...1900, forest), claim(0x53, 2001...2343, forest)],
            zooms: [0x52: close, 0x53: further],
            witnesses: RuleWitnesses(report, numbers)
        )
        XCTAssertEqual(
            entry.filter { $0.hasPrefix("+") },
            [
                "+ landuse=forest [0x53 resolution 20-21 continue]", "+ landuse=forest [0x52 resolution 22-24]"
            ]
        )
    }

    /// A border of a region is that of its districts too, and their picture is chosen for its number.
    func testAPictureBesideTheNumberOfTheRuleDoesNotLeadIt() throws {
        let forest = try rule("landuse=forest [", .area)
        let reading = MiniRuleBook.reading(
            .area,
            0x53,
            foreign: false,
            ["a": MiniRuleBook.bucket([forest], tag: "landuse=forest", count: 11, first: 1)]
        )
        for (isBeside, last) in [(false, 0x53), (true, 0x52)] {
            let sheet = sheet(
                forest,
                .area,
                [claim(0x52, 1...10, forest)],
                ported: [PortedCode(ours: 0x50, theirs: 0x53, kind: .polygon, meaning: "landuse=forest", witnesses: 5)],
                readings: [DeriveKeys.code(.area, 0x53): reading],
                beside: isBeside ? 0x53 : nil
            )
            XCTAssertEqual(sheet.last, "+ landuse=forest [0x\(String(last, radix: 16)) resolution 19]")
        }
    }

    /// Fewer objects are recognized further out.
    func testARoadWithTheNumberOfMostKeepsItsStrokesOfOtherZooms() throws {
        let trunk = try rule("highway=trunk", .line)
        var report = RecoveryReport()
        report.byRule = [
            .line: [
                0: [
                    0x0b: ZoomTally(count: 90, zooms: [24: 90]), 0x10f02: ZoomTally(count: 90, zooms: [24: 90]),
                    0x10f03: ZoomTally(count: 30, zooms: [22: 30]), 0x10f04: ZoomTally(count: 40, zooms: [24: 40])
                ]
            ]
        ]
        let claims = [claim(0x10f02, 1...90, trunk), claim(0x10f03, 1...30, trunk), claim(0x10f04, 1...40, trunk)]
        XCTAssertEqual(
            sheet(
                trunk,
                .line,
                claims,
                zooms: [0x10f02: [24: 90], 0x10f03: [22: 30], 0x10f04: [24: 40]],
                witnesses: RuleWitnesses(report, ObjectNumbers(directory: folder))
            )
            .filter { $0.hasPrefix("+") },
            [
                "+ highway=trunk [0x10f03 resolution 22-22 continue]",
                "+ highway=trunk [0x10f02 resolution 24-24 continue]",
                "+ highway=trunk [0x0b road_class=4 road_speed=5 resolution 15]"
            ]
        )
    }

    private func drawn(_ codes: [String], as kind: String) -> TypSource {
        let row = "\"" + String(repeating: "!", count: 32) + "\"\n"
        return TypSource.parse(
            codes.map {
                "[\(kind)]\nType=\($0)\nXpm=\"32 2 2 1\"\n\"! c #FF0000\"\n\"  c none\"\n\(row)\(row)[end]\n"
            }.joined()
        )
    }

    private func rule(_ condition: String, _ kind: ElementKind) throws -> DefaultRuleLine {
        let all = rules.allLines(forKind: DefaultRuleBook.file(for: kind)) + rules.unopened(kind)
        return try XCTUnwrap(all.first { $0.text.hasPrefix(condition) })
    }

    private func claim(
        _ type: Int,
        _ ids: ClosedRange<Int64>,
        _ rule: DefaultRuleLine,
        tag: String? = nil
    ) -> CodeEvidence {
        var code = CodeEvidence(kind: rule.file == "lines" ? .line : .area, type: type)
        let pair = (tag ?? String(rule.text.prefix { $0 != " " })).split(separator: "=").map(String.init)
        for id in ids { code.sources[id] = [pair[0]: pair[1]] }
        return code
    }

    private func sheet(
        _ rule: DefaultRuleLine,
        _ kind: ElementKind,
        _ codes: [CodeEvidence],
        zoom: Int? = nil,
        zooms: [Int: [Int: Int]] = [:],
        typ: TypSource? = nil,
        witnesses: RuleWitnesses = RuleWitnesses(),
        ported: [PortedCode] = [],
        readings: [String: CodeReading] = [:],
        undrawn: UndrawnRules = UndrawnRules(),
        beside: Int? = nil
    ) -> [String] {
        var claims = RuleClaims(defaultsOf: [])
        if let beside { claims.setBeside(beside, rule) }
        for code in codes {
            var meaning = MeaningBucket(lines: [rule])
            meaning.ids = Set(code.sources.keys)
            if let zoom { meaning.resolutions = [zoom: meaning.ids.count] }
            if let seen = zooms[code.type] { meaning.resolutions = seen }
            for tags in code.sources.values {
                for (key, value) in tags { meaning.tags[key + "=" + value, default: 0] += 1 }
            }
            claims.claim(rule, by: code, meaning: meaning)
        }
        var writer = SheetWriter(
            claims: claims,
            witnessed: WitnessedRules(),
            typDefined: [:],
            typ: typ,
            witnesses: witnesses,
            ported: ported,
            readings: readings,
            undrawn: undrawn,
            closest: [24],
            rules: rules
        )
        return writer.write()
    }

    /// Wi-Fi that the map draws as cafes, where the number of the rule is a telephone.
    func testARuleIsSilencedByWhatDrewItsObjects() throws {
        let wifi = "internet_access=wlan [0x2f12 resolution 24 continue]"
        try FileTools.write(wifi + "\n", to: folder.appendingPathComponent("points"))
        var report = RecoveryReport()
        report.byPassedRule = [.point: [0: [0x2a0e: ZoomTally(count: 6)]]]
        let witnesses = RuleWitnesses(report, ObjectNumbers(directory: folder))
        for (witnesses, isSilenced) in [(witnesses, true), (RuleWitnesses(), false)] {
            var writer = SheetWriter(
                claims: RuleClaims(defaultsOf: []),
                witnessed: WitnessedRules(),
                typDefined: [.point: [0x2f12]],
                witnesses: witnesses,
                rules: DefaultRuleBookReader.book(from: folder)
            )
            XCTAssertEqual(writer.write().contains("- " + wifi), isSilenced)
        }
    }

    /// Main railways have 1 picture at all zooms, sidings another close up.
    func testAPictureDoesNotTakeTheZoomsOfThatOfOtherObjects() throws {
        var seed: Int64 = 0
        var main = forCode(.line, 0x12103, seed: &seed, [(["railway": "rail"], 40)])
        for id in main.sources.keys {
            var seen = SourceSighting(resolution: 24)
            seen.add(SourceSighting(resolution: 20))
            main.sightings[id] = seen
        }
        main.resolutions = [20: 40, 24: 40]
        var sidings = forCode(.line, 0x12113, seed: &seed, [(["railway": "rail"], 90)])
        for id in sidings.sources.keys { sidings.sightings[id] = SourceSighting(resolution: 24) }
        sidings.resolutions = [24: 90]
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20]))
        var report = RecoveryReport()
        let evidence = Evidence(codes: ["L12103": main, "L12113": sidings], levels: levels)
        try StyleDerivation(evidence: evidence, rules: rules).derive(into: &report)
        let strokes = report.sheet.components(separatedBy: "\n").filter { $0.contains("0x12103") }
        XCTAssertEqual(strokes.count, 1, report.sheet)
        XCTAssertFalse(strokes.contains { $0.contains("-24") }, report.sheet)
    }

    /// Their number of farmland close up is that of woods further out.
    func testTheZoomsOfOtherObjectsAreNotOfTheRule() throws {
        var dump = ElementDump()
        for (type, level) in [(0x1c, 24), (0x1c, 20), (0x50, 22)] {
            dump.elements.append(DumpedElement(kind: .area, type: type, from: Int32(dump.cells.count), count: 1))
            dump.cells.append(1)
            dump.resolutions.append(Int16(level))
        }
        let numbers = ObjectNumbers(directory: folder)
        let farmland = try XCTUnwrap(numbers.read(.polygon, ["landuse": "farmland"]).rule)
        let military = try XCTUnwrap(numbers.read(.polygon, ["landuse": "military"]).rule)
        var report = RecoveryReport()
        report.byRule[.polygon] = [
            farmland: [0x1c: ZoomTally(count: 9, zooms: [24: 9])],
            military: [0x1c: ZoomTally(count: 9, zooms: [20: 9, 21: 9])]
        ]
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20]))
        for (witnesses, zooms) in [(RuleWitnesses(), 2), (RuleWitnesses(report, numbers), 1)] {
            var writer = SheetWriter(
                claims: RuleClaims(defaultsOf: []),
                witnessed: WitnessedRules(),
                typDefined: [:],
                witnesses: witnesses,
                numbers: NumberLevels([dump], levels: levels),
                rules: rules
            )
            let sheet = writer.write()
            XCTAssertEqual(sheet.count { $0.hasPrefix("+ landuse=farmland [0x1c") }, zooms, "\(sheet)")
        }
    }
}
