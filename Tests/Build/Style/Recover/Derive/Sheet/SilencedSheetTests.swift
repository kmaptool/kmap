import XCTest

@testable import kmap

final class SilencedSheetTests: DeriveTestCase {
    func testARuleLeftOnANumberTheirMapMeansOtherwiseIsSilenced() {
        var seed: Int64 = 0
        let report = derive(
            [
                "P2f01": forCode(
                    .point,
                    0x2f01,
                    seed: &seed,
                    [(["tourism": "information"], 60)]
                ),
                // 4 of 900 fuel stations claim nothing.
                "P2c01": forCode(
                    .point,
                    0x2c01,
                    seed: &seed,
                    [(["tourism": "hotel"], 2000), (["amenity": "fuel"], 4)]
                )
            ],
            ground: [
                "amenity=fuel": 900, "tourism=hotel": 2400,
                "tourism=information": 100
            ],
            typDefined: [.point: [0x2f01, 0x2c01]]
        )
        XCTAssertTrue(
            report.sheet.contains("# the source map")
                && report.sheet.contains("- amenity=fuel [0x2f01 resolution 24]"),
            "their 0x2f01 is an information board, so our fuel rule draws nothing"
        )
    }

    /// 2 border posts on the number of the police: few, but the map draws them.
    func testARuleWithAnyWitnessOnItsOwnNumberIsNotSilenced() throws {
        try "amenity=police [0x3001 resolution 24]\nbarrier=border_control [0x3006 resolution 20]\n"
            .write(to: folder.appendingPathComponent("points"), atomically: true, encoding: .utf8)
        rules = DefaultRuleBookReader.book(from: folder)
        for (posts, isSilenced) in [(2, false), (0, true)] {
            var seed: Int64 = 0
            let seen = [(["amenity": "police"], 80), (["barrier": "border_control"], posts)]
            let report = derive(
                ["P3006": forCode(.point, 0x3006, seed: &seed, seen)],
                typDefined: [.point: [0x3006]]
            )
            XCTAssertEqual(
                report.sheet.contains("; the rule is left out\n- barrier=border_control"),
                isSilenced,
                report.sheet
            )
        }
    }

    /// The device draws a settlement, so no TYP paints it.
    func testASettlementIsNotSilenced() throws {
        try "place=city [0x0300 resolution 12]\ntourism=hotel [0x2c01 resolution 24]\n"
            .write(to: folder.appendingPathComponent("points"), atomically: true, encoding: .utf8)
        rules = DefaultRuleBookReader.book(from: folder)
        var seed: Int64 = 0
        let report = derive(
            ["P2f01": forCode(.point, 0x2f01, seed: &seed, [(["amenity": "fuel"], 90)])],
            typDefined: [.point: [0x2f01]]
        )
        XCTAssertFalse(report.sheet.contains("does not draw 0x300"), report.sheet)
        XCTAssertTrue(report.sheet.contains("does not draw 0x2c01"), report.sheet)
    }

    func testARuleOnANumberTheirStyleNeverPaintsDrawsNothing() {
        var seed: Int64 = 0
        let report = derive(
            [
                "P2c01": forCode(.point, 0x2c01, seed: &seed, [(["tourism": "hotel"], 90)])
            ],
            typDefined: [.point: [0x2c01]]
        )
        XCTAssertTrue(
            report.sheet.contains("- amenity=fuel [0x2f01 resolution 24]"),
            "their style paints no 0x2f01, so our fuel rule has no picture"
        )
    }

    func testAMapWithoutATypSilencesNothing() {
        var seed: Int64 = 0
        let report = derive([
            "P2c01": forCode(.point, 0x2c01, seed: &seed, [(["tourism": "hotel"], 90)])
        ])
        XCTAssertFalse(report.sheet.contains("# the source map"))
    }

    func testARuleTheirTypWouldRepaintIsSilenced() {
        // Their TYP paints 0x1c, their map uses it for barracks, and no farmland was seen: the
        // farmland rule is deleted.
        var seed: Int64 = 0
        let report = derive(
            [
                "A1C": forCode(
                    .area,
                    0x1c,
                    seed: &seed,
                    [(["landuse": "military"], 10)]
                )
            ],
            typDefined: [.area: [0x1c]]
        )
        XCTAssertTrue(
            report.sheet.contains("- landuse=farmland [0x1c resolution 20]"),
            report.sheet
        )
        XCTAssertFalse(report.sheet.contains("+ landuse=farmland"), report.sheet)
    }

    func testNothingIsSilencedWithoutTheirTypDefiningTheCode() {
        // Without 0x1c in their TYP the receiver draws its own default, and the rule stays.
        var seed: Int64 = 0
        let report = derive([
            "A1C": forCode(
                .area,
                0x1c,
                seed: &seed,
                [(["landuse": "military"], 10)]
            )
        ])
        XCTAssertFalse(report.sheet.contains("- landuse=farmland"), report.sheet)
    }

    func testARuleOfAnUndrawnNumberIsSilencedThoughTheirTypPaintsIt() throws {
        var witnessed = WitnessedRules()
        for line in rules.lines(for: "landuse=farmland", kind: .area) ?? [] {
            witnessed.insert(line, .area, isOwnNumber: true)
        }
        let sheet = SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: witnessed),
            typDefined: [.area: [0x1c, 0x04, 0x50, 0x57, 0x13]],
            undrawn: .of([.area: [0x1c]]),
            rules: rules
        ).lines().filter { $0.hasPrefix("- ") }
        XCTAssertTrue(sheet.contains("- landuse=farmland [0x1c resolution 20]"))
        XCTAssertFalse(sheet.contains("- landuse=military [0x04 resolution 20]"))
    }

    func testOfRulesThatNoTellingTagOpensTheUndrawnAndTheUnseenAreSilenced() throws {
        try FileTools.write(
            """
            cuisine=pizza [0x2a0a resolution 24]
            cuisine=ice_cream [0x2a0b resolution 24]
            cuisine=fish [0x2a0c resolution 24]
            cuisine=grill [0x2a0d resolution 24]
            """,
            to: folder.appendingPathComponent("points")
        )
        let sheet = SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
            typDefined: [.point: [0x2a0a, 0x2a0b]],
            undrawn: .of([.point: [0x2a0a]]),
            readings: [DeriveKeys.code(.point, 0x2a0c): MiniRuleBook.reading(.point, 0x2a0c, foreign: false, [:])],
            rules: DefaultRuleBookReader.book(from: folder)
        ).lines().filter { $0.contains("cuisine") }
        XCTAssertEqual(
            sheet,
            [
                "- cuisine=pizza [0x2a0a resolution 24]", "+ cuisine=pizza [0x2a0a resolution 25]",
                "- cuisine=grill [0x2a0d resolution 24]"
            ]
        )
    }

    /// Wi-Fi, where their number is a telephone.
    func testARuleThatNoTellingTagOpensIsSilencedWhereItsObjectsHaveOtherNumbers() throws {
        let wifi = [
            "internet_access=wlan [0x2f12 resolution 24 continue]",
            "internet_access=wifi [0x2f12 resolution 24 continue]"
        ]
        try FileTools.write(
            (wifi + [
                "climbing=crag [0x2f12 resolution 24 continue]", "internet_access=yes [0x2f13 resolution 24 continue]",
                "cuisine=pizza [0x2a0a resolution 24]"
            ])
            .joined(separator: "\n"),
            to: folder.appendingPathComponent("points")
        )
        let numbers = ObjectNumbers(directory: folder)
        for (drawn, isSilenced) in [
            ([0x2f12: 1, 0x2a0e: 6], true), ([0x2f12: 2, 0x2a0e: 6], false), ([0x2f12: 7], false), ([0x2a0e: 1], false),
            ([0x2a0e: 3], true), ([:], false)
        ] as [([Int: Int], Bool)] {
            var report = RecoveryReport()
            report.byPassedRule = [
                .point: [0: drawn.mapValues { ZoomTally(count: $0) }, 1: [0x2a0e: ZoomTally(count: 1)]]
            ]
            report.byRule = [.point: [4: drawn.mapValues { ZoomTally(count: $0) }]]
            let sheet = SilencedSheet(
                claims: RuleClaims(defaultsOf: []),
                reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
                typDefined: [.point: [0x2f12, 0x2f13]],
                witnesses: RuleWitnesses(report, numbers),
                rules: DefaultRuleBookReader.book(from: folder)
            ).lines().filter { $0.hasPrefix("- ") && $0.contains("0x2f1") }
            XCTAssertEqual(
                sheet,
                isSilenced ? wifi.map { "- " + $0 } : [],
                "\(drawn)"
            )
        }
    }

    /// Without it the general rules would draw the objects.
    func testASilencedRuleStaysAndDrawsNowhere() throws {
        try FileTools.write(
            """
            landuse=military {set a=b} [0x2d resolution 18-22 continue with_actions]
            highway=steps
                [0x2c resolution 24]
            """,
            to: folder.appendingPathComponent("lines")
        )
        let sheet = SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
            typDefined: [.line: [0x2c]],
            undrawn: .of([.line: [0x2c, 0x2d]]),
            rules: DefaultRuleBookReader.book(from: folder)
        ).lines().filter { !$0.hasPrefix("#") }
        XCTAssertEqual(
            Array(sheet.prefix(8)),
            [
                "@@ lines", "- highway=steps", "-     [0x2c resolution 24]", "+ highway=steps & is_closed()=false",
                "+     [0x2c resolution 25]", "@@ lines",
                "- landuse=military {set a=b} [0x2d resolution 18-22 continue with_actions]",
                "+ landuse=military {set a=b} [0x2d resolution 25 continue with_actions]"
            ]
        )
    }

    func testARoadOfAnUndrawnNumberStaysToBeRouted() {
        let sheet = SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
            typDefined: [.line: [0x02, 0x09, 0x06, 0x14, 0x16, 0x17, 0x2b, 0x3200]],
            undrawn: .of([.line: [0x02]]),
            rules: rules
        ).lines()
        XCTAssertFalse(sheet.contains { $0.contains("highway=trunk ") }, sheet.joined(separator: "\n"))
    }

    func testARuleThatGoesOnKeepsItsActionsWhereNothingIsKnownOfIt() throws {
        try FileTools.write(
            "natural=scrub {set a=b} [0x2c resolution 22 continue with_actions]\nnatural=heath [0x2d resolution 22]",
            to: folder.appendingPathComponent("polygons")
        )
        let sheet = SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
            typDefined: [.area: [0x01]],
            rules: DefaultRuleBookReader.book(from: folder)
        ).lines().filter { $0.contains("natural=scrub") || $0.contains("natural=heath") }
        XCTAssertEqual(
            sheet,
            [
                "- natural=heath [0x2d resolution 22]",
                "- natural=scrub {set a=b} [0x2c resolution 22 continue with_actions]",
                "+ natural=scrub {set a=b} [0x2c resolution 25 continue with_actions]"
            ]
        )
    }

    func testAnUndrawnRuleLeavesWhatIsDrawnForAnotherTagToTheRulesBelow() throws {
        try FileTools.write("sport=climbing [0x2c0e resolution 24]\n", to: folder.appendingPathComponent("points"))
        let undrawn = UndrawnRules(
            rules: .of(
                [(["sport": "climbing"], .of(absent: 3)), (["sport": "climbing", "tourism": "attraction"], .of(5))],
                .point,
                in: folder
            )
        )
        let sheet = SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
            typDefined: [.point: [0x2c0e]],
            undrawn: undrawn,
            rules: DefaultRuleBookReader.book(from: folder)
        ).lines()
        XCTAssertTrue(sheet.contains("+ sport=climbing & tourism!=attraction [0x2c0e resolution 25]"), "\(sheet)")
    }

    private func silenced(
        _ lines: [String],
        after sheet: [String] = [],
        undrawn: UndrawnRules = UndrawnRules()
    ) throws -> ArraySlice<String> {
        try FileTools.write(lines.joined(separator: "\n") + "\n", to: folder.appendingPathComponent("lines"))
        return SilencedSheet(
            claims: RuleClaims(defaultsOf: []),
            reached: ReachedRules(claimed: [:], witnessed: WitnessedRules()),
            typDefined: [.line: [0x01]],
            undrawn: undrawn,
            rules: DefaultRuleBookReader.book(from: folder)
        ).lines(after: sheet).prefix { $0 != "@@ polygons" }
    }

    private let road = "junction=roundabout & highway=primary [0x0c road_class=3 road_speed=1 resolution 24 continue]"
    private let paint = "junction=roundabout & highway=primary [0x10802 resolution 19]"

    /// Without it the rule of the class below would make the roundabout a road once more.
    func testWhatEndsTheReadingOfARoadIsTheRoadFurtherOut() throws {
        let sheet = try silenced([road, paint])
        XCTAssertEqual(
            sheet.suffix(3),
            [
                "# the source map does not draw 0x10802; the rule is set to the number of the road", "- " + paint,
                "+ junction=roundabout & highway=primary [0x0000c resolution 19-23]"
            ]
        )
        let moved = "+ junction=roundabout & highway=primary [0x02 road_class=3 road_speed=1 resolution 21 continue]"
        XCTAssertEqual(
            try silenced([road, paint], after: ["@@ lines", "- " + road, moved]).last,
            "+ junction=roundabout & highway=primary [0x00002 resolution 19-20]"
        )
        XCTAssertEqual(
            try silenced([road, paint], undrawn: .of([.line: [0x0c]])).last,
            "+ junction=roundabout & highway=primary [0x10802 resolution 25]",
            "a road that is left out"
        )
        XCTAssertEqual(
            try silenced([road, paint], undrawn: .of([.line: [0x10802]])).last,
            "+ junction=roundabout & highway=primary [0x10802 resolution 25]",
            "what their map leaves out stays so"
        )
    }

    func testARuleIsNoRoadBehindOneThatEndsTheReadingOrThatIsNoRoad() throws {
        let plain = "junction=roundabout & highway=primary [0x10e01 resolution 24 continue]"
        for lines in [
            [paint], [road.replacingOccurrences(of: " continue", with: ""), paint], [plain, paint],
            [road.replacingOccurrences(of: "primary", with: "trunk"), paint]
        ] { XCTAssertEqual(try silenced(lines).last, "- " + paint, "\(lines)") }
    }
}
