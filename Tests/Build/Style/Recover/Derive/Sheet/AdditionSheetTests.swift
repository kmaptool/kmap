import XCTest

@testable import kmap

final class AdditionSheetTests: DeriveTestCase {
    func testAnAddedRuleRunsToTheFinestZoom() {
        var code = CodeEvidence(kind: .area, type: 0x25)
        for id in Int64(1)...Int64(6) {
            code.sources[id] = ["power": "plant"]
            code.sightings[id] = SourceSighting(resolution: 22)
        }
        code.resolutions = [22: 6, 23: 6, 24: 6]
        code.elements = 6
        let report = derive(["A25": code])
        XCTAssertTrue(report.sheet.contains("power=plant [0x25 resolution 22-24]"), report.sheet)
    }

    /// The fill of a town, drawn zoomed out alone.
    func testAnAddedRuleEndsWhereItsPictureDoes() {
        var seed: Int64 = 0
        var code = forCode(.area, 0x25, seed: &seed, [(["power": "plant"], 6)])
        for id in code.sources.keys { code.sightings[id] = SourceSighting(resolution: 19) }
        code.sightings.values.indices.prefix(3).forEach {
            code.sightings.values[$0].add(SourceSighting(resolution: 21))
        }
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([23, 21, 19]))
        var report = RecoveryReport()
        XCTAssertNoThrow(
            try StyleDerivation(evidence: Evidence(codes: ["A25": code], levels: levels), rules: rules)
                .derive(into: &report)
        )
        XCTAssertTrue(report.sheet.contains("power=plant [0x25 resolution 19-22]"), report.sheet)
    }

    /// Retaining walls, recognized close up alone.
    func testAnAddedRuleIsDrawnWhereItsOwnNumberIs() {
        var dump = ElementDump()
        for level in [24, 22, 20] {
            dump.elements.append(DumpedElement(kind: .area, type: 0x25, from: Int32(dump.cells.count), count: 2))
            dump.cells += [GarminGrid.pack(latUnit: 0, lonUnit: 0), GarminGrid.pack(latUnit: 9, lonUnit: 9)]
            dump.resolutions.append(Int16(level))
        }
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20, 18]))
        for (others, zooms) in [(1, "20-24"), (6, "24-24")] {
            var seed: Int64 = 0
            var code = forCode(
                .area,
                0x25,
                seed: &seed,
                [(["power": "plant"], 6), (["man_made": "works"], others)]
            )
            for id in code.sources.keys { code.sightings[id] = SourceSighting(resolution: 24) }
            var report = RecoveryReport()
            var derivation = StyleDerivation(evidence: Evidence(codes: ["A25": code], levels: levels), rules: rules)
            derivation.levels = NumberLevels([dump], levels: levels)
            XCTAssertNoThrow(try derivation.derive(into: &report))
            XCTAssertTrue(report.sheet.contains("power=plant [0x25 resolution \(zooms)]"), report.sheet)
        }
    }

    func testAMeaningWithNoRuleAtAllGetsOneWritten() {
        var seed: Int64 = 0
        let report = derive([
            "L11518": forCode(
                .line,
                0x11518,
                seed: &seed,
                [(["natural": "ridge"], 277)]
            )
        ])
        XCTAssertEqual(report.outcomes["L11518"]?.status, .resolved)
        XCTAssertTrue(
            report.sheet.contains("+ natural=ridge [0x11518 resolution"),
            "the rule is written from the meaning the witnesses agree on"
        )
        let rows = report.sheet.split(separator: "\n").map(String.init)
        XCTAssertEqual(rows.first, "@@ lines")
        XCTAssertEqual(rows[1], "- highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]")
        XCTAssertEqual(rows.last, "+ highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]")
    }

    func testANewRuleIsNotAnchoredOnALineTheSheetRewrites() {
        var seed: Int64 = 0
        let report = derive([
            // This code takes the fixture's first rule, so the addition must anchor elsewhere.
            "L11517": forCode(.line, 0x11517, seed: &seed, [(["highway": "trunk"], 60)]),
            "L11518": forCode(.line, 0x11518, seed: &seed, [(["natural": "ridge"], 277)])
        ])
        XCTAssertTrue(report.sheet.contains("+ natural=ridge [0x11518 resolution"))
        let anchors = report.sheet.split(separator: "\n").filter { $0.hasPrefix("- ") }
        XCTAssertEqual(
            Set(anchors).count,
            anchors.count,
            "no line is named by two substitutions"
        )
    }

    func testAFamilyWeHaveNoRuleForGetsOneFamilyRule() {
        var seed: Int64 = 0
        let report = derive([
            "L12207": forCode(
                .line,
                0x12207,
                seed: &seed,
                [
                    (["building": "yes"], 763),
                    (["building": "house"], 110),
                    (["building": "residential"], 52)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L12207"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("+ building=* [0x12207"), report.sheet)
        XCTAssertFalse(report.sheet.contains("+ building=yes [0x12207"), report.sheet)
    }

    func testTwoCodesOverTheSameNewMeaningAreLayeredAdditions() {
        var seed: Int64 = 0
        let base = forCode(.line, 0x13, seed: &seed, [(["man_made": "pier"], 131)])
        seed = 0  // the same elements, seen under the other code
        let stroke = forCode(.line, 0x11f11, seed: &seed, [(["man_made": "pier"], 131)])
        let report = derive(["L13": base, "L11f11": stroke])
        let lines = report.sheet.components(separatedBy: "\n").filter { $0.hasPrefix("+ man_made=pier") }
        XCTAssertEqual(lines.count, 2, "sheet:\n\(report.sheet)")
        guard lines.count == 2 else { return }
        XCTAssertTrue(lines[0].hasSuffix("continue]"), "the first of two layers continues: \(lines)")
        XCTAssertFalse(lines[1].contains("continue"))
        XCTAssertTrue(lines[0].contains("[0x13 "), "ties broken by type, lowest first: \(lines)")
    }

    func testAFamilyRuleAnswersForTagsWithNoRuleOfTheirOwn() {
        // A foreign code drawing buildings re-aims the `building=*` family rule rather than adding
        // a duplicate.
        var seed: Int64 = 0
        let report = derive([
            "A99": forCode(
                .area,
                0x99,
                seed: &seed,
                [(["building": "yes"], 10)]
            )
        ])
        XCTAssertTrue(
            report.sheet.contains(
                "+ building=* & building!=no [0x99 resolution 24]"
            ),
            report.sheet
        )
        XCTAssertFalse(
            report.sheet.contains(
                "their style draws building=yes, ours had"
                    + " no rule"
            ),
            report.sheet
        )
    }

    func testALineAdditionOverAnAreaKeepsLooking() {
        var seed: Int64 = 0
        let report = derive([
            "L12207": forCode(
                .line,
                0x12207,
                seed: &seed,
                [
                    (["building": "yes"], 400),
                    (["building": "house"], 90),
                    (["building": "shed"], 40)
                ]
            )
        ])
        // Banded where the evidence has the zooms, `continue` either way; hand-built evidence
        // records none, so the typical zoom stays.
        XCTAssertTrue(
            report.sheet.contains("+ building=* [0x12207 resolution 22 continue]"),
            report.sheet
        )
    }

    func testMembersOfAKeyWithoutRulesBecomeOneFamily() throws {
        let rules = try MiniRuleBook.load()
        let families = AdditionSheet.families(
            of: [
                addition("shop=bakery", 0x2e01, 9), addition("shop=books", 0x2e01, 8), addition("shop=toys", 0x2e01, 7)
            ],
            kind: .point,
            rules: rules
        )
        XCTAssertEqual(families.map(\.tag), ["shop=*"])
        XCTAssertEqual(families.first?.witnesses, 24)
    }

    func testAKeyOurRulesNameStaysMemberByMember() throws {
        let rules = try MiniRuleBook.load()
        let kept = AdditionSheet.families(
            of: [
                addition("amenity=bank", 0x2f06, 9), addition("amenity=atm", 0x2f06, 8),
                addition("amenity=cafe", 0x2f06, 7)
            ],
            kind: .point,
            rules: rules
        )
        XCTAssertEqual(kept.map(\.tag), ["amenity=bank", "amenity=atm", "amenity=cafe"])
    }

    func testAnAdditionIsWrittenAboveTheFirstRule() throws {
        let rules = try MiniRuleBook.load()
        var claims = RuleClaims(defaultsOf: [])
        claims.add(addition("leisure=park", 0x20, 6), kind: .area)
        var writer = SheetWriter(claims: claims, witnessed: WitnessedRules(), typDefined: [:], rules: rules)
        let sheet = writer.write()
        XCTAssertEqual(sheet.first, "@@ polygons")
        XCTAssertTrue(sheet.contains { $0.hasPrefix("+ leisure=park [0x20 resolution ") }, "\(sheet)")
        XCTAssertEqual(sheet.last, "+ highway=footway [0x16 resolution 23]")
    }

    private func addition(_ tag: String, _ type: Int, _ witnesses: Int) -> RuleAddition {
        RuleAddition(
            tag: tag,
            key: String(tag.split(separator: "=")[0]),
            type: type,
            witnesses: witnesses,
            ids: [Int64(witnesses)]
        )
    }

    /// The new rules stand above those of the build that end the points of areas.
    func testANewPointIsForAreasOnlyWhereTheirMapHasIt() {
        var claims = RuleClaims(defaultsOf: [])
        claims.add(addition("man_made=works", 0x11a0a, 6), kind: .point)
        claims.add(addition("building=school", 0x2c05, 6), kind: .point)
        claims.add(addition("man_made=pier", 0x2c06, 6), kind: .point)
        claims.add(addition("man_made=mast", 0x2c07, 6), kind: .point)
        claims.add(addition("leisure=park", 0x20, 6), kind: .area)
        let points = AreaPoints.of([
            "man_made=works": (0x11a0a, 1, 9), "building=school": (0x2c05, 8, 9)
        ])
        let split = AreaPoints.of(["man_made=pier": (0x2c06, 6, 13)], "name", having: 6)
        let other = AreaPoints.of(["man_made=mast": (0x2c07, 7, 13)], "ref", having: 6, isOther: true)
        let sheet = AdditionSheet(claims: claims, claimed: [:], areaPoints: points + split + other, rules: rules)
            .lines()
        XCTAssertTrue(sheet.contains { $0.hasPrefix("+ man_made=works & mkgmap:area2poi!=true [0x11a0a ") }, "\(sheet)")
        XCTAssertTrue(sheet.contains { $0.hasPrefix("+ building=school & kmap:dup_venue!=yes [0x2c05 ") }, "\(sheet)")
        for (tag, second) in [("man_made=pier", "name=*"), ("man_made=mast", "ref!=*")] {
            let rule = "+ \(tag) & (mkgmap:area2poi!=true | \(second)) & kmap:dup_venue!=yes ["
            XCTAssertTrue(sheet.contains { $0.hasPrefix(rule) }, "\(sheet)")
        }
        XCTAssertTrue(sheet.contains { $0.hasPrefix("+ leisure=park [0x20 ") }, "\(sheet)")
    }

    /// A point by the house number alone is labelled with it, and with no name.
    func testAPointOfHouseNumbersIsLabelledByThem() {
        var claims = RuleClaims(defaultsOf: [])
        claims.add(addition("building=yes", 0x6402, 6), kind: .point)
        let points = AreaPoints.of(["building=yes": (0x6402, 6, 13)], "addr:housenumber", having: 6)
        let sheet = AdditionSheet(claims: claims, claimed: [:], areaPoints: points, rules: rules).lines()
        let rule =
            "+ building=yes & (mkgmap:area2poi!=true | addr:housenumber=*) & kmap:dup_venue!=yes"
            + " { name '${addr:housenumber}' } [0x6402 "
        XCTAssertTrue(sheet.contains { $0.hasPrefix(rule) }, "\(sheet)")
    }

    /// Hotels with a house number and an icon of their own, or with the number alone.
    func testANewPointBesideThatOfAnotherRuleGoesOn() throws {
        let hotel = try XCTUnwrap(rules.allLines(forKind: "points").first { $0.text.hasPrefix("tourism=hotel") })
        for (areas, end) in [([[0x2b01, 0x6402]], "resolution 24 continue]"), ([[0x6402]], "resolution 24]")] {
            var claims = RuleClaims(defaultsOf: []), tally = AreaTally()
            for numbers in areas + areas + areas { tally.add(numbers) }
            claims.add(addition("building=yes", 0x6402, 6), kind: .point)
            claims.claim(
                hotel,
                by: CodeEvidence(kind: .point, type: 0x2b01),
                meaning: MiniRuleBook.bucket([hotel], tag: "tourism=hotel", count: 5)
            )
            let points = AreaPoints(areas: ["tourism=hotel": tally], having: ["tourism=hotel": ["building": tally]])
            let sheet = AdditionSheet(claims: claims, claimed: [:], areaPoints: points, rules: rules).lines()
            let rule = sheet.first { $0.hasPrefix("+ building=yes ") }
            XCTAssertEqual(rule?.hasSuffix(end), true, "\(sheet)")
        }
    }

    /// Beaches that are resorts too.
    func testANewRuleLeavesTheKindsThatOursDraw() {
        for type in [0x50, 0x52] {
            var seed: Int64 = 0
            let resorts: [(tags: [String: String], count: Int)] = [(["leisure": "beach_resort"], 6)]
            let woods: [(tags: [String: String], count: Int)] = [
                (["leisure": "beach_resort", "landuse": "forest"], 4), (["landuse": "forest"], 9)
            ]
            let report = derive([
                "A25": forCode(.area, 0x25, seed: &seed, resorts),
                Evidence.key(.area, type): forCode(.area, type, seed: &seed, woods)
            ])
            XCTAssertTrue(
                report.sheet.contains("+ leisure=beach_resort & landuse!=forest [0x25 resolution "),
                report.sheet
            )
        }
    }

    /// The rule for `building=yes`, whose nodes tell that some kinds are left out.
    private func buildings(_ points: AreaPoints, leaving kinds: [String] = ["tourism=hotel"]) throws -> String? {
        var codes: [String: CodeEvidence] = [:], report = RecoveryReport()
        var claims = RuleClaims(defaultsOf: [])
        claims.add(addition("building=yes", 0x6402, 6), kind: .point)
        for kind in kinds {
            let line = try XCTUnwrap(rules.lines(for: kind, kind: .point)?.first), type = try XCTUnwrap(line.number)
            var code = CodeEvidence(kind: .point, type: type)
            for id in Int64(1)..<5 {
                code.sources[id] = [DeriveKeys.key(of: kind): String(kind.split(separator: "=")[1]), "building": "yes"]
            }
            codes[DeriveKeys.code(.point, type)] = code
            claims.claim(line, by: code, meaning: MiniRuleBook.bucket([line], tag: kind, count: 5))
        }
        let readings = try CodeReader(rules: rules).read(Evidence(codes: codes), into: &report)
        let exceptions = AdditionExceptions(
            readings: Dictionary(uniqueKeysWithValues: readings.map { ($0.key, $0) }),
            sheet: SheetEntries([])
        )
        return AdditionSheet(
            claims: claims,
            claimed: [:],
            areaPoints: points,
            exceptions: exceptions,
            rules: rules
        ).lines().first { $0.hasPrefix("+ building=yes ") }
    }

    /// Nodes tell of the kinds. An area keeps its point, whether the rule goes on or not, but for those
    /// of a kind whose areas have none.
    func testAreasKeepTheNewPointOfAKindThatIsLeftOut() throws {
        for (areas, hotels, condition) in [
            ([[Int]](), [[Int]](), "tourism!=hotel & mkgmap:area2poi!=true ["),
            ([[0x6402]], [[0x6402]], "(mkgmap:area2poi=true | tourism!=hotel) & kmap:dup_venue!=yes ["),
            ([[0x2c01, 0x6402]], [[0x2c01, 0x6402]], "(mkgmap:area2poi=true | tourism!=hotel) & kmap:dup_venue!=yes ["),
            ([[0x6402]], [], "(mkgmap:area2poi=true | tourism!=hotel) & kmap:dup_venue!=yes ["),
            ([[0x6402]], [[0x2c01]], "tourism!=hotel & kmap:dup_venue!=yes [")
        ] {
            var all = AreaTally(), own = AreaTally()
            for numbers in areas + areas + areas { all.add(numbers) }
            for numbers in hotels + hotels + hotels { own.add(numbers) }
            let rule = try buildings(
                AreaPoints(
                    areas: ["tourism=hotel": own, "building=yes": all],
                    having: ["tourism=hotel": ["building": own]]
                )
            )
            XCTAssertEqual(rule?.hasPrefix("+ building=yes & " + condition), true, rule ?? "")
        }
    }

    func testEachOfSeveralKindsThatAreLeftOutIsToldByItself() throws {
        let kinds = ["amenity=fuel", "tourism=hotel"]
        for (bare, condition) in [
            ([], "(mkgmap:area2poi=true | amenity!=fuel & tourism!=hotel) & "),
            (["amenity=fuel"], "amenity!=fuel & (mkgmap:area2poi=true | tourism!=hotel) & "),
            (["tourism=hotel"], "tourism!=hotel & (mkgmap:area2poi=true | amenity!=fuel) & "),
            (kinds, "amenity!=fuel & tourism!=hotel & ")
        ] as [([String], String)] {
            var points = AreaPoints.of(["building=yes": (0x6402, 9, 9)])
            for kind in kinds {
                points += .of([kind: (0x6402, bare.contains(kind) ? 0 : 3, 3)], "building", having: 3)
            }
            let rule = try buildings(points, leaving: kinds)
            XCTAssertEqual(rule?.hasPrefix("+ building=yes & \(condition)kmap:dup_venue!=yes ["), true, rule ?? "")
        }
    }

    /// Hotels without a number have no point of it, and the second tag has that already.
    func testASecondTagTellsOfTheKindsLeftOutToo() throws {
        var hotels = AreaTally()
        for _ in 0..<5 { hotels.add([0x2c01]) }
        let numbered = AreaPoints.of(["building=yes": (0x6402, 6, 13)], "addr:housenumber", having: 6)
        let rule = try buildings(
            numbered + AreaPoints(areas: ["tourism=hotel": hotels], having: ["tourism=hotel": ["building": hotels]])
        )
        let condition = "(mkgmap:area2poi=true | tourism!=hotel) & (mkgmap:area2poi!=true | addr:housenumber=*) & "
        XCTAssertEqual(rule?.hasPrefix("+ building=yes & " + condition), true, rule ?? "")
    }

    func testVenuesWithoutPointsForTheirAreasAreHeldBack() throws {
        func sheet(_ pointless: [String]) -> [String] {
            let points = AreaPoints.of(Dictionary(uniqueKeysWithValues: pointless.map { ($0, (0x2c05, 0, 5)) }))
            return AdditionSheet(claims: RuleClaims(defaultsOf: []), claimed: [:], areaPoints: points, rules: rules)
                .lines()
        }
        XCTAssertEqual(sheet([]), [])
        XCTAssertEqual(
            sheet(["amenity=school", "shop=mall"]),
            [
                "@@ points", "- amenity=fuel [0x2f01 resolution 24]",
                "# the source map has no points for these areas",
                "+ mkgmap:area2poi=true & (amenity=school | shop=mall) [0x2c00 resolution 25]",
                "+ amenity=fuel [0x2f01 resolution 24]"
            ]
        )
    }

    /// By the rules of ours: a new one has a condition of its own.
    func testOtherAreasWithAPointKeepIt() throws {
        var seed: Int64 = 0
        let nodes = forCode(.point, 0x640e, seed: &seed, [(["leisure": "playground"], 6)])
        let bays = forCode(.point, 0x6503, seed: &seed, [(["natural": "bay"], 6)])
        var claims = RuleClaims(defaultsOf: [])
        let pitches = forCode(.point, 0x2c08, seed: &seed, [(["leisure": "pitch"], 6)])
        for (tag, code) in [("leisure=playground", nodes), ("natural=bay", bays), ("leisure=pitch", pitches)] {
            let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: "\(tag) [0x2c0f resolution 24]"))
            claims.claim(line, by: code, meaning: MeaningBucket(lines: [line], tags: [tag: 6]))
        }
        claims.add(addition("landuse=quarry", 0x640c, 6), kind: .point)
        let points =
            AreaPoints.of(["leisure=playground": (0x640e, 5, 6), "landuse=quarry": (0x640c, 6, 6)])
            + .of(["natural=bay": (0x6503, 6, 13)], "name", having: 6)
            + .of(["leisure=pitch": (0x2c08, 7, 13)], "barrier", having: 6, isOther: true)
        let sheet = AdditionSheet(claims: claims, claimed: [:], areaPoints: points, rules: rules).lines()
        let venues = "amenity!=* & shop!=* & tourism!=* & office!=* & healthcare!=*"
        XCTAssertEqual(
            Array(sheet.suffix(5)),
            [
                "# the source map has points for these areas too", "@@ points",
                "- mkgmap:area2poi=true & \(venues) { deletealltags }",
                "+ mkgmap:area2poi=true & (leisure=pitch & barrier!=* | leisure=playground | natural=bay & name=*)"
                    + " { set kmap:area_point=yes }",
                "+ kmap:area_point!=yes & mkgmap:area2poi=true & \(venues) { deletealltags }"
            ]
        )
        XCTAssertEqual(SheetZooms(rules: rules, numbers: NumberLevels()).kept(in: sheet, already: []), sheet)
    }

    func testVenuesWithAPointForSomeOfTheirAreasAreHeldBackByTheSecondTag() {
        let points =
            AreaPoints.of(["amenity=school": (0x2c05, 6, 13)], "name", having: 6)
            + .of(["shop=mall": (0x2e04, 7, 13)], "ref", having: 6, isOther: true)
        var claims = RuleClaims(defaultsOf: [])
        claims.add(addition("amenity=school", 0x2c05, 6), kind: .point)
        let sheet = AdditionSheet(claims: claims, claimed: [:], areaPoints: points, rules: rules).lines()
        XCTAssertTrue(
            sheet.contains(
                "+ mkgmap:area2poi=true & (amenity=school & name!=* | shop=mall & ref=*) [0x2c00 resolution 25]"
            ),
            "\(sheet)"
        )
    }
}
