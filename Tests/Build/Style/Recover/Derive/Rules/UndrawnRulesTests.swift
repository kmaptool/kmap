import XCTest

@testable import kmap

final class UndrawnRulesTests: PortTestCase {
    func testARuleIsUndrawnByItsNumberOrByItsMeaning() throws {
        let given = RuledNumbers(numbers: [0x55], own: 0x55, isCertain: true)
        let undrawn = UndrawnRules(numbers: [
            .polygon: UndrawnNumbers(
                [
                    GroundKind(tag: "landuse=meadow", given: given): count(0, 9),
                    GroundKind(tag: "natural=grassland", given: given): count(40, 1)
                ],
                .polygon,
                codes: [:],
                close: [0x55]
            )
        ])
        for (rule, kind, isUndrawn) in [
            ("landuse=meadow & area=yes [0x55 resolution 19]", ElementKind.area, true),
            ("landuse=meadow [0x55 resolution 19]", .area, true), ("landuse=meadow", .area, true),
            ("natural=grassland [0x55 resolution 19]", .area, false),
            ("landuse=meadow [0x56 resolution 19]", .area, false),
            ("landuse=meadow [0x55 resolution 19]", .line, false),
            ("meadow=* [0x55 resolution 19]", .area, false)
        ] {
            let line = try XCTUnwrap(
                rule.contains("[")
                    ? DefaultRuleLine(file: "polygons", text: rule)
                    : DefaultRuleLine(file: "polygons", text: rule, continuation: "    [0x55 resolution 19]")
            )
            XCTAssertEqual(undrawn.contains(line, kind), isUndrawn, rule)
        }
    }

    func testARoadIsDrawnForItsRouting() throws {
        let undrawn = UndrawnRules.of([.line: [0x02]])
        for (rule, isUndrawn) in [("[0x02 resolution 15]", true), ("[0x02 road_class=4 resolution 15]", false)] {
            let line = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "highway=trunk " + rule))
            XCTAssertEqual(undrawn.contains(line, .line), isUndrawn, rule)
            XCTAssertTrue(undrawn.isLeftOut(line, .line), rule)
        }
    }

    func testARuleIsJudgedByItsOwnObjects() throws {
        // Named peaks are drawn, most peaks are not.
        let (lines, undrawn) = try judged(
            "natural=peak & name=* [0x6616 resolution 22]\nnatural=peak [0x6616 resolution 24]",
            [(["natural": "peak", "name": "a"], .of(9)), (["natural": "peak"], .of(absent: 40))],
            undrawn: [0x6616]
        )
        XCTAssertEqual(lines.map { undrawn.contains($0, .point) }, [false, true])
    }

    func testARuleWithFewObjectsIsJudgedByItsNumber() throws {
        for number in [0x6616, 0x6617] {
            let (lines, undrawn) = try judged(
                "natural=peak [0x6616 resolution 24]",
                [(["natural": "peak"], .of(absent: 2))],
                undrawn: [number]
            )
            XCTAssertEqual(undrawn.contains(lines[0], .point), number == 0x6616)
        }
    }

    func testAnObjectDrawnForAnotherTagDoesNotSaveTheRule() throws {
        let climbing = ["sport": "climbing"], sight = ["sport": "climbing", "tourism": "attraction"]
        for (pure, isUndrawn, spared) in [
            (GroundCount.of(absent: 3), true, ["tourism=attraction"]), (.of(absent: 2), false, ["tourism=attraction"]),
            (.of(3, absent: 3), false, ["tourism=attraction"])
        ] {
            let (lines, undrawn) = try judged(
                "sport=climbing [0x2c0e resolution 24]",
                [(climbing, pure), (sight, .of(5))]
            )
            XCTAssertEqual(undrawn.contains(lines[0], .point), isUndrawn)
            XCTAssertEqual(undrawn.drawnOtherwise(by: lines[0], .point), spared)
        }
    }

    func testOneDrawnAlternativeSavesTheRuleAndTheOthersAreTold() throws {
        let (lines, undrawn) = try judged(
            "amenity=cafe | amenity=bar | amenity=pub [0x2a00 resolution 24]",
            [
                (["amenity": "cafe"], .of(9)), (["amenity": "bar"], .of(1, absent: 80)),
                (["amenity": "pub"], .of(absent: 2))
            ]
        )
        XCTAssertFalse(undrawn.contains(lines[0], .point))
        XCTAssertEqual(undrawn.leftOut(of: lines[0], .point), ["amenity=bar"])
    }

    func testOfAFamilyOnlyWhatIsDrawnNowhereIsLeftOut() throws {
        let (lines, undrawn) = try judged(
            "shop=* & name=* [0x2e00 resolution 24]",
            [
                (["shop": "toys", "name": "a"], .of(9)), (["shop": "boat", "name": "a"], .of(1, absent: 80)),
                (["shop": "tea", "name": "a"], .of(absent: 3)), (["shop": "ice", "name": "a"], .of(absent: 2))
            ]
        )
        XCTAssertEqual(undrawn.leftOut(of: lines[0], .point), ["shop=tea"])
    }

    func testKindsWithFewObjectsAreJudgedTogether() throws {
        for (tea, leftOut) in [(GroundCount.of(absent: 2), ["shop=ice", "shop=tea"]), (.of(2), [])] {
            let (lines, undrawn) = try judged(
                "shop=* & name=* [0x2e00 resolution 24]",
                [
                    (["shop": "toys", "name": "a"], .of(9)), (["shop": "ice", "name": "a"], .of(absent: 2)),
                    (["shop": "tea", "name": "a"], tea), (["shop": "pets", "name": "a"], .of(1))
                ]
            )
            XCTAssertEqual(undrawn.leftOut(of: lines[0], .point), leftOut)
        }
    }

    func testTheDrawnObjectsOfAFamilyAreCountedByKind() throws {
        let (lines, undrawn) = try judged(
            "shop=* & name=* [0x2e00 resolution 24]\namenity=bar [0x2f00 resolution 24]",
            [
                (["shop": "toys", "name": "a"], .of(9, near: 11)),
                (["shop": "ice", "name": "a"], .of(absent: 4, far: 2)),
                (["amenity": "cafe", "shop": "tea", "name": "a"], .of(3)), (["amenity": "bar"], .of(3))
            ]
        )
        let family = try XCTUnwrap(lines.first { RuleNarrowing.wildcardHead(of: $0.text) != nil })
        XCTAssertEqual(undrawn.drawnKinds(of: family, .point)["shop=toys"], 11)
        XCTAssertEqual(undrawn.drawnKinds(of: family, .point)["shop=ice"], 0)
        XCTAssertNil(undrawn.drawnKinds(of: family, .point)["amenity=cafe"])
        XCTAssertTrue(
            undrawn.drawnKinds(
                of: try XCTUnwrap(lines.first { RuleNarrowing.wildcardHead(of: $0.text) == nil }),
                .point
            ).isEmpty
        )
        XCTAssertTrue(undrawn.drawnKinds(of: family, .line).isEmpty)
    }

    func testARoadLeavesNothingOut() throws {
        for (levels, leftOut) in [("resolution 22", ["highway=byway"]), ("road_class=0 road_speed=1 resolution 22", [])]
        {
            let (lines, undrawn) = try judged(
                "highway=track | highway=byway [0x0a \(levels)]",
                [(["highway": "track"], .of(9)), (["highway": "byway"], .of(absent: 9))]
            )
            XCTAssertEqual(undrawn.leftOut(of: lines[0], .point), leftOut)
        }
    }

    func testARuleEndsFurtherOutByItsObjectsOrByItsNumber() throws {
        for (count, ends) in [
            (GroundCount.of(absent: 9, far: 5), true as Bool?), (.of(9, absent: 9, far: 5), false),
            (.of(absent: 9), false),
            (.of(absent: 1, far: 5), nil)
        ] {
            let (lines, undrawn) = try judged("natural=peak [0x6616 resolution 18]", [(["natural": "peak"], count)])
            XCTAssertEqual(undrawn.endsFurtherOut(lines[0], .point), ends)
            let given = RuledNumbers(numbers: [0x6616], own: 0x6616, isCertain: true)
            let byNumber = UndrawnNumbers(
                [GroundKind(tag: "natural=peak", given: given): count],
                .point,
                codes: [:],
                close: [0x6616]
            )
            XCTAssertEqual(UndrawnRules(numbers: [.point: byNumber]).endsFurtherOut(lines[0], .point), ends)
        }
    }

    func testTheObjectsWithoutARuleAreCounted() throws {
        for (count, all) in [(GroundCount.of(9, absent: 2), 11 as Int?), (.of(1, absent: 9), 10), (.of(2), nil)] {
            let (_, undrawn) = try judged(
                "natural=peak [0x6616 resolution 24]",
                [(["leisure": "swimming_pool"], count)]
            )
            XCTAssertEqual(undrawn.count(withoutRule: "leisure=swimming_pool", .point), all)
            XCTAssertNil(undrawn.count(withoutRule: "leisure=swimming_pool", .area))
        }
    }

    func testOnlyARuleOfFurtherOutIsLeftOutClosest() throws {
        for (levels, isLeftOut) in [
            ("resolution 20-23", true), ("resolution 20", false), ("road_class=0 road_speed=1 resolution 20-23", false)
        ] {
            let (lines, undrawn) = try judged(
                "natural=peak [0x6616 \(levels)]",
                [(["natural": "peak"], .of(2, absent: 9))]
            )
            XCTAssertEqual(undrawn.isLeftOutClosest(lines[0], .point), isLeftOut, levels)
        }
    }

    private func judged(
        _ rules: String,
        _ objects: [([String: String], GroundCount)],
        undrawn numbers: Set<Int> = []
    ) throws -> (lines: [DefaultRuleLine], undrawn: UndrawnRules) {
        let folder = try folder(points: rules + "\n")
        var undrawn = UndrawnRules.of([.point: numbers])
        undrawn.rules = .of(objects, .point, in: folder)
        let book = DefaultRuleBookReader.book(from: folder)
        return (book.allLines(forKind: "points") + book.unopened(.point), undrawn)
    }

    private func count(_ present: Int, _ absent: Int) -> GroundCount {
        var count = GroundCount()
        count.add(Sighting(count: present, extent: Double(present)), isDrawn: true)
        count.add(Sighting(count: absent, extent: Double(absent)), isDrawn: false)
        return count
    }
}
