import XCTest

@testable import kmap

final class ZoomPlanPassTests: XCTestCase {
    private var directory: URL!
    private var log: Log!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zoom-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        log = Log()
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func write(_ file: String, _ text: String) throws {
        try text.write(
            to: directory.appendingPathComponent(file),
            atomically: true,
            encoding: .utf8
        )
    }

    private func read(_ file: String) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(file), encoding: .utf8)
    }

    private func plan(_ windows: [String: ClosedRange<Int>]) -> ZoomPlan {
        var plan = ZoomPlan(id: "test", name: "Test", levelsID: LevelsProfile.smooth.id)
        for (family, rungs) in windows {
            plan.setWindow(
                .init(finest: rungs.lowerBound, coarsest: rungs.upperBound),
                for: ZoomFamily.all.first(where: { $0.id == family })!
            )
        }
        return plan
    }

    private func apply(_ plan: ZoomPlan) throws {
        try ZoomPlanPass(plan: plan, levels: .smooth).apply(to: RuleFiles(directory: directory), log: log)
    }

    // Rung 0 is 24 bits, 1 is 23, 2 is 22, 3 is 21, 4 is 19, 5 is 18, 6 is 17.
    func testOnlyTheNamedFamilyIsRewritten() throws {
        try write(
            "lines",
            """
            # a comment naming highway=path, which is not a rule
            highway=path [0x16 resolution 23]
            highway=track [0x0a resolution 22 continue with_actions]
            highway=primary [0x02 resolution 18]
            railway=rail [0x14 resolution 21]
            """
        )
        try apply(plan(["trails": 0...3]))
        let out = try read("lines")

        XCTAssertTrue(out.contains("highway=path [0x16 resolution 22]"), out)
        XCTAssertTrue(out.contains("highway=track [0x0a resolution 21 continue with_actions]"))
        XCTAssertTrue(out.contains("highway=primary [0x02 resolution 18]"))
        XCTAssertTrue(out.contains("railway=rail [0x14 resolution 21]"))
        XCTAssertTrue(out.contains("# a comment naming highway=path"))
    }

    func testAFamilyKeepsItsInternalSpread() throws {
        try write(
            "lines",
            """
            highway=motorway [0x01 resolution 17]
            highway=primary [0x02 resolution 19]
            highway=service [0x07 resolution 24]
            """
        )
        try apply(plan(["roads": 0...5]))
        let out = try read("lines")
        XCTAssertTrue(out.contains("[0x01 resolution 18]"), out)
        XCTAssertTrue(out.contains("[0x02 resolution 21]"))
        XCTAssertTrue(out.contains("[0x07 resolution 24]"))
    }

    func testACeilingIsWrittenAsARange() throws {
        try write(
            "polygons",
            """
            landuse=forest [0x50 resolution 19 continue]
            natural=scrub [0x4f resolution 19]
            """
        )
        try apply(plan(["woodland": 2...4]))
        let out = try read("polygons")
        XCTAssertTrue(out.contains("[0x50 resolution 19-22 continue]"), out)
        XCTAssertTrue(out.contains("[0x4f resolution 19-22]"))
    }

    /// The closest zoom belongs to another rule.
    func testARangedRuleIsRewrittenAsOneRange() throws {
        try write(
            "polygons",
            """
            landuse=industrial [0x0c resolution 19-23]
            landuse=residential [0x10 resolution 18-23 continue]
            """
        )
        try apply(plan(["landuse": 1...4]))
        var out = try read("polygons")
        XCTAssertTrue(out.contains("[0x0c resolution 21-23]"), out)
        XCTAssertTrue(out.contains("[0x10 resolution 19-23 continue]"), out)

        try write("polygons", "landuse=industrial [0x0c resolution 19-23]\nlanduse=residential [0x10 resolution 18-23]")
        try apply(plan(["landuse": 2...4]))
        out = try read("polygons")
        XCTAssertTrue(out.contains("[0x0c resolution 21-22]"), out)

        try write("polygons", "landuse=industrial [0x0c resolution 19-23]\nlanduse=residential [0x10 resolution 18-23]")
        try apply(plan(["landuse": 0...4]))
        XCTAssertTrue(try read("polygons").contains("[0x0c resolution 21-23]"))

        // The closest zoom belongs to the other rule.
        try write("polygons", "landuse=industrial [0x0c resolution 19-23]\nlanduse=residential [0x10 resolution 18-23]")
        try apply(plan(["landuse": 0...0]))
        out = try read("polygons")
        XCTAssertTrue(out.contains("[0x0c resolution 23-23]"), out)
    }

    /// A bare number goes up to 24.
    func testAWindowOfOneRungKeepsItsCeiling() throws {
        try write("polygons", "landuse=forest [0x50 resolution 19]")
        try apply(plan(["woodland": 1...1]))
        XCTAssertTrue(try read("polygons").contains("[0x50 resolution 23-23]"))
    }

    func testAnOverviewRuleKeepsItsFloorWhereTheFarEndStays() throws {
        try write("polygons", "natural=water & water=lake [0x3c resolution 10]\nnatural=water [0x3c resolution 18]")
        try apply(plan(["water": 1...6]))
        let out = try read("polygons")
        XCTAssertTrue(out.contains("[0x3c resolution 10-23]"), out)
    }

    func testAnOverviewRuleMovesWithItsFamily() throws {
        try write("polygons", "natural=water & water=lake [0x3c resolution 10]\nnatural=water [0x3c resolution 18]")
        try apply(plan(["water": 0...4]))
        let out = try read("polygons")
        XCTAssertTrue(out.contains("water=lake [0x3c resolution 19]"), out)
    }

    func testOnlyAMovedRuleIsCounted() throws {
        try write("polygons", "landuse=forest [0x50 resolution 24]\nlanduse=wood [0x50 resolution 19]")
        try apply(plan(["woodland": 0...2]))
        let said = log.snapshot().map(\.text).filter { $0.contains("rule(s) on rung") }
        XCTAssertEqual(said.count, 1)
        XCTAssertTrue(said.first?.contains("1 rule(s)") == true, "\(said)")
    }

    func testTheLandAndTheSeaStayWhereTheyAre() throws {
        try write(
            "polygons",
            """
            natural=sea {add mkgmap:skipSizeFilter=true; set mkgmap:drawLevel=2} [0x32 resolution 10]
            natural=land [0x27 resolution 17]
            natural=water [0x3c resolution 21]
            natural=scree [0x54 resolution 21]
            """
        )
        try apply(plan(["water": 0...4, "terrain": 0...4]))
        let out = try read("polygons")
        XCTAssertTrue(out.contains("[0x32 resolution 10]"), out)
        XCTAssertTrue(out.contains("natural=land [0x27 resolution 17]"), out)
        XCTAssertTrue(out.contains("natural=water [0x3c resolution 19]"), out)
        XCTAssertTrue(out.contains("natural=scree [0x54 resolution 19]"), out)
    }

    /// They are read after a build has moved the rules.
    func testTheSpreadsBeforeThePlanAreKeptForTheEditor() throws {
        try write("polygons", "landuse=forest [0x50 resolution 19]")
        try apply(plan(["woodland": 1...3]))
        let survey = ZoomSurvey.beforeAnyPlan(at: directory, levels: .smooth)
        XCTAssertEqual(survey.spread(try XCTUnwrap(ZoomFamily.all.first { $0.id == "woodland" }))?.coarsest, 4)
    }

    func testNoCeilingKeepsThePlainForm() throws {
        try write("polygons", "landuse=forest [0x50 resolution 19]")
        try apply(plan(["woodland": 0...3]))
        XCTAssertTrue(try read("polygons").contains("[0x50 resolution 21]"))
    }

    func testAPlanThatSaysNothingTouchesNothing() throws {
        let before = "highway=path [0x16 resolution 23]"
        try write("lines", before)
        try apply(ZoomPlan.asMeasured)
        XCTAssertEqual(
            try read("lines"),
            before,
            "a plan with no windows should not even rewrite the file"
        )
    }

    /// After the plan the trail pass would miss lines or undo the plan.
    func testThePlanMovesTrailsFromWhereABuildWithoutOneDrawsThem() throws {
        try write(
            "lines",
            """
            highway=path [0x0e road_class=0 road_speed=0 resolution 23]  # kmap: not the footway's number
            highway=track [0x0a road_class=0 road_speed=1 resolution 22]
            """
        )
        var choices = StyleChoices()
        choices.zoom = (plan(["trails": 0...4]), .smooth)
        try RulePasses.apply(RulePasses.choices(choices), to: RuleFiles(directory: directory), log: log)
        let out = try read("lines")
        // From 22 by the trail pass, and the window starts at rung 4.
        XCTAssertTrue(out.contains("[0x0e road_class=0 road_speed=0 resolution 19]"), out)
        XCTAssertTrue(out.contains("[0x0a road_class=0 road_speed=1 resolution 19]"), out)
        // The other trail rules are not in this file.
        let missed = log.snapshot().filter { $0.text.contains("rule not found") }.map(\.text)
        XCTAssertFalse(missed.contains { $0.contains("highway=path") || $0.contains("highway=track") }, "\(missed)")
    }

    func testAFamilyThatMatchesNothingIsReported() throws {
        try write("lines", "highway=primary [0x02 resolution 18]")
        try apply(plan(["trails": 0...2]))
        XCTAssertTrue(
            log.snapshot().contains {
                $0.severity == .warn && $0.text.contains("matched no rule")
            },
            "a family that changed nothing has to say so"
        )
    }

    func testMovingWoodlandOnTheStyleOnDisk() async throws {
        let source = try await RealBaseStyle.directory()

        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("zoom-real-\(UUID().uuidString.prefix(8))")
        try FileManager.default.copyItem(at: source, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }

        let before = ZoomSurvey(styleAt: copy, levels: .smooth)
        let woodland = ZoomFamily.all.first(where: { $0.id == "woodland" })!
        let was = try XCTUnwrap(before.spread(woodland), "the style should have woodland in it")
        try XCTSkipUnless(was.coarsest > 0, "woodland is already at the closest rung")

        var plan = ZoomPlan(id: "t", name: "Test", levelsID: LevelsProfile.smooth.id)
        plan.setWindow(
            .init(finest: max(0, was.finest - 1), coarsest: was.coarsest - 1),
            for: woodland
        )
        try ZoomPlanPass(plan: plan, levels: .smooth).apply(to: RuleFiles(directory: copy), log: Log())

        let after = ZoomSurvey(styleAt: copy, levels: .smooth)
        let now = try XCTUnwrap(after.spread(woodland))
        XCTAssertEqual(now.rules, was.rules, "no rule should have been lost")
        XCTAssertEqual(now.coarsest, was.coarsest - 1)

        for family in ZoomFamily.all where family.id != woodland.id {
            XCTAssertEqual(
                after.spread(family),
                before.spread(family),
                "\(family.id) should not have moved"
            )
        }
    }
}

extension ZoomPlanPassTests {
    func testANarrowerFamilysRulesStayWhenItsNeighbourMoves() throws {
        try write(
            "lines",
            """
            highway=path [0x16 resolution 23]
            highway=primary [0x02 resolution 19]
            """
        )
        try write(
            "points",
            """
            place=city [0x01 resolution 18]
            amenity=cafe [0x2a14 resolution 24]
            """
        )
        var asked = ZoomPlan(id: "t", name: "T", levelsID: LevelsProfile.smooth.id)
        asked.setWindow(.init(finest: 0, coarsest: 6), for: ZoomFamily.all.first(where: { $0.id == "roads" })!)
        asked.setWindow(.init(finest: 0, coarsest: 2), for: ZoomFamily.all.first(where: { $0.id == "pois" })!)
        try ZoomPlanPass(plan: asked, levels: .smooth).apply(to: RuleFiles(directory: directory), log: log)

        let lines = try read("lines")
        XCTAssertTrue(
            lines.contains("highway=path [0x16 resolution 23]"),
            "the trail belongs to the trails, however the roads move"
        )
        XCTAssertTrue(lines.contains("highway=primary [0x02 resolution 17]"), lines)
        let points = try read("points")
        XCTAssertTrue(
            points.contains("place=city [0x01 resolution 18]"),
            "the town name belongs to the place names, however the POIs move"
        )
        XCTAssertTrue(points.contains("amenity=cafe [0x2a14 resolution 22]"), points)
    }
}
