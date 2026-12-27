import XCTest

@testable import kmap

final class TagLedgerTests: PortTestCase {
    func testTheLedgerCountsEachMeaningPerCode() throws {
        var report = RecoveryReport()
        try TagLedger.tally(evidence(witnesses: 7), into: &report)
        XCTAssertEqual(report.codesByTag["highway=path"]?["L30"], 7)
    }

    func testARaisedStopThrowsRatherThanLeavingAPartLedger() {
        let stop = StopFlag()
        stop.raise()
        var report = RecoveryReport()
        XCTAssertThrowsError(try TagLedger.tally(evidence(witnesses: 10000), into: &report, stop: stop)) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertTrue(report.codesByTag.isEmpty)
    }

    func testTheLedgerKeepsWhatDrewTheObjectsOfEachNumber() throws {
        let rules = ObjectNumbers(
            directory: try folder(
                polygons: """
                    natural=water & area_size()>100 [0x3c resolution 18]
                    natural=water [0x41 resolution 22]
                    """
            )
        )
        var code = CodeEvidence(kind: .area, type: 0x32)
        for (id, area) in [500.0, 300, 10, 20, 30].enumerated() {
            code.add(Int64(id), tags: ["natural": "water"], SourceSighting(resolution: 24, extent: area))
        }
        var report = RecoveryReport()
        try TagLedger.tally(Evidence(codes: ["A32": code]), into: &report, numbers: rules)
        let seen = try XCTUnwrap(report.byNumbers["natural=water"])
        let byNumber = Dictionary(uniqueKeysWithValues: seen.map { ($0.key.own, $0.value["A32"]) })
        XCTAssertEqual(byNumber[0x3c]??.count, 2)
        XCTAssertEqual(byNumber[0x3c]??.extent, 800)
        XCTAssertEqual(byNumber[0x41]??.count, 3)
        XCTAssertEqual(byNumber[0x41]??.extent, 60)
    }

    func testTheLedgerTellsWhatIsDrawnCloseUpAndWhatFurtherOut() throws {
        let rules = ObjectNumbers(directory: try folder(points: "shop=* [0x2e00 resolution 24]\n"))
        var code = CodeEvidence(kind: .point, type: 0x100)
        code.add(1, tags: ["shop": "toys"], SourceSighting(resolution: 24, extent: 0))
        for id in Int64(2)...3 { code.add(id, tags: ["shop": "toys"], SourceSighting(resolution: 20, extent: 0)) }
        for id in Int64(4)...7 { code.sources[id] = ["shop": "toys"] }
        let given = RuledNumbers(numbers: [0x2e00], own: 0x2e00, isCertain: true)
        let one = GroundKind(tag: "shop=toys", given: given, rule: 0)
        var report = RecoveryReport()
        report.ground = [.point: [one: GroundCount()]]
        try TagLedger.tally(
            Evidence(codes: ["P100": code], levels: MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20]))),
            into: &report,
            numbers: rules
        )
        let count = try XCTUnwrap(report.ground[.point]?[one])
        XCTAssertEqual([count.near.count, count.far.count, count.present.count], [1, 2, 4])
        let drawn = try XCTUnwrap(report.byRule[.point]?[0]?[0x100])
        XCTAssertEqual([drawn.count, drawn.zooms.count], [7, 3])
        XCTAssertEqual(drawn.zooms, [20: 2, 21: 2, 24: 1])
    }

    func testTheLedgerTellsOfTheRulesThatGoOnApart() throws {
        let rules = ObjectNumbers(
            directory: try folder(points: "shop=toys [0x2e01 resolution 20 continue]\nshop=* [0x2e00 resolution 24]\n")
        )
        var code = CodeEvidence(kind: .point, type: 0x100)
        for id in Int64(1)...3 { code.add(id, tags: ["shop": "toys"], SourceSighting(resolution: 24, extent: 2)) }
        code.add(4, tags: ["shop": "books"], SourceSighting(resolution: 24, extent: 0))
        var report = RecoveryReport()
        try TagLedger.tally(
            Evidence(codes: ["P100": code], levels: MapLevels(closest: ZoomSet([24]), others: ZoomSet([20]))),
            into: &report,
            numbers: rules
        )
        XCTAssertEqual(report.byRule[.point]?.mapValues { $0[0x100]?.count }, [1: 4])
        XCTAssertEqual(
            report.byPassedRule[.point],
            [0: [0x100: ZoomTally(count: 3, zooms: [24: 3], extents: [24: 6])]]
        )
    }

    func testWhatIsSeenOfASquareIsNotOfTheStreets() throws {
        let rules = ObjectNumbers(
            directory: try folder(lines: "highway=pedestrian [0x16 road_class=0 road_speed=0 resolution 22]\n")
        )
        let given = RuledNumbers(numbers: [0x16], own: 0x16, isCertain: true)
        let street = GroundKind(tag: "highway=pedestrian", given: given, rule: 0)
        var square = street
        square.isSquare = true
        for (area, near) in [("yes", [0, 1]), ("no", [1, 0])] {
            var code = CodeEvidence(kind: .line, type: 0x06)
            code.add(
                1,
                tags: ["highway": "pedestrian", "area": area],
                SourceSighting(resolution: 24, extent: 5)
            )
            var report = RecoveryReport()
            report.ground = [.line: [street: GroundCount(), square: GroundCount()]]
            try TagLedger.tally(
                Evidence(codes: ["L6": code], levels: MapLevels(closest: ZoomSet([24]), others: ZoomSet())),
                into: &report,
                numbers: rules
            )
            XCTAssertEqual([street, square].map { report.ground[.line]?[$0]?.near.count }, near)
        }
    }

    /// The river along a border is matched to the border zoomed out.
    func testANumberDrawnCloseUpTellsNothingOfWhatItIsOnlyFurtherOutOn() throws {
        let rules = ObjectNumbers(directory: try folder(lines: "waterway=river [0x1f resolution 20]\n"))
        let given = RuledNumbers(numbers: [0x1f], own: 0x1f, isCertain: true)
        let river = GroundKind(tag: "waterway=river", given: given, rule: 0)
        for (elements, furtherOut, far) in [(0, 0, 1), (9, 0, 0), (9, 9, 0), (9, 10, 1)] {
            var code = CodeEvidence(kind: .line, type: 0x10e01)
            code.elements = elements
            code.furtherOut = furtherOut
            code.add(1, tags: ["waterway": "river"], SourceSighting(resolution: 20, extent: 5))
            code.add(2, tags: ["waterway": "river"], SourceSighting(resolution: 24, extent: 7))
            var report = RecoveryReport()
            report.ground = [.line: [river: GroundCount()]]
            try TagLedger.tally(
                Evidence(codes: ["L10e01": code], levels: MapLevels(closest: ZoomSet([24]), others: ZoomSet([20]))),
                into: &report,
                numbers: rules
            )
            let count = try XCTUnwrap(report.ground[.line]?[river])
            XCTAssertEqual([count.near.count, count.far.count], [1, far])
            let drawn = try XCTUnwrap(report.byRule[.line]?[0]?[0x10e01])
            XCTAssertEqual([drawn.sighting(at: 20), drawn.sighting(at: 24)].map(\.extent), [5, 7])
            XCTAssertEqual(drawn.sighting(at: 19).count, 0)
        }
    }

    /// Whether the 2nd rule draws it depends on a tag that the reading does not have.
    func testAnObjectWhoseNumberIsNotSureTellsNothingOfARule() throws {
        let rules = ObjectNumbers(
            directory: try folder(
                lines:
                    "highway=path & is_closed()=true [0x10 resolution 24]\nhighway=path [0x11 road_class=0 resolution 24]\n"
            )
        )
        var code = CodeEvidence(kind: .line, type: 0x12)
        for id in Int64(1)...5 { code.sources[id] = ["highway": "path"] }
        var report = RecoveryReport()
        try TagLedger.tally(Evidence(codes: ["L12": code]), into: &report, numbers: rules)
        XCTAssertEqual(rules.read(.line, ["highway": "path"]).rule, 1)
        XCTAssertEqual(report.codesByTag, ["highway=path": ["L12": 5]])
        XCTAssertTrue(report.byRule.isEmpty && report.byRoad.isEmpty)
    }

    func testClaimedBuildingsHaveNoNumbersOfTheirOwn() throws {
        let rules = ObjectNumbers(directory: try folder(polygons: "building=* [0x13 resolution 24]\n"))
        var layer = CodeEvidence(kind: .area, type: 0x36), schools = CodeEvidence(kind: .area, type: 0x23)
        var shops = CodeEvidence(kind: .area, type: 0x08)
        for id in 1...40 {
            schools.sources[Int64(id)] = ["amenity": "school", "building": "yes"]
            shops.sources[Int64(100 + id)] = ["shop": "bakery", "building": "yes"]
        }
        layer.sources = schools.sources.merging(shops.sources) { $1 }
        var report = RecoveryReport()
        let found = try TagLedger.tally(
            Evidence(codes: ["A36": layer, "A23": schools, "A8": shops]),
            into: &report,
            claimedBy: ["amenity", "shop"],
            numbers: rules
        )
        XCTAssertEqual(found.code, "A36")
        XCTAssertNil(report.byNumbers[StylePort.claimedBuilding])
        XCTAssertEqual(report.byNumbers.keys.sorted(), ["amenity=school", "shop=bakery"])
    }

    private func evidence(witnesses: Int) -> Evidence {
        var code = CodeEvidence(kind: .line, type: 0x30)
        for id in 1...witnesses { code.sources[Int64(id)] = ["highway": "path"] }
        return Evidence(codes: ["L30": code])
    }

    func testTheNumbersOfARoadAreThoseOfTheRuleThatRoutesIt() throws {
        let rules = ObjectNumbers(
            directory: try folder(
                lines: """
                    junction=roundabout & highway=primary [0x0c road_class=3 road_speed=1 resolution 24 continue]
                    junction=roundabout & highway=primary [0x10802 resolution 19]
                    highway=primary [0x03 road_class=3 road_speed=4 resolution 17]

                    """
            )
        )
        var code = CodeEvidence(kind: .line, type: 0x02)
        for id in Int64(1)...6 { code.sources[id] = ["highway": "primary", "junction": "roundabout"] }
        for id in Int64(7)...9 { code.sources[id] = ["highway": "primary"] }
        code.sources[10] = ["waterway": "river"]
        var report = RecoveryReport()
        try TagLedger.tally(Evidence(codes: ["L2": code]), into: &report, numbers: rules)
        XCTAssertEqual(report.byRoad, [0: [0x02: 6], 2: [0x02: 3]])
        XCTAssertEqual(report.byRule[.line]?.keys.sorted(), [1, 2])
    }
}
