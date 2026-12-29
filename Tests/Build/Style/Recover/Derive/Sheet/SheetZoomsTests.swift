import XCTest

@testable import kmap

final class SheetZoomsTests: PortTestCase {
    private let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20, 18]))

    /// - Parameter seen: the levels that each number is at.
    private func sheet(
        _ rules: String,
        _ sheet: [String] = [],
        seen: [Int: [Int]],
        already: Set<String> = [],
        drawn: [String: [Int: Int]] = [:]
    ) throws -> [String] {
        var dump = ElementDump()
        for (type, levels) in seen {
            for level in levels {
                dump.elements.append(
                    DumpedElement(kind: .point, type: type, from: Int32(dump.cells.count), count: 1)
                )
                dump.cells.append(1)
                dump.resolutions.append(Int16(level))
            }
        }
        let folder = try folder(points: (drawn.isEmpty ? [rules] : drawn.keys.sorted()).joined(separator: "\n") + "\n")
        return SheetZooms(
            rules: DefaultRuleBookReader.book(from: folder),
            numbers: NumberLevels([dump], levels: levels),
            witnesses: try witnesses(drawn, folder)
        )
        .kept(in: sheet, already: already)
    }

    /// - Parameter drawn: by rule, how many of its objects the number 0x01 was seen on at each zoom.
    private func witnesses(_ drawn: [String: [Int: Int]], _ folder: URL) throws -> RuleWitnesses {
        let numbers = ObjectNumbers(directory: folder)
        var report = RecoveryReport()
        for (rule, zooms) in drawn {
            let tag = try XCTUnwrap(rule.split(separator: " ").first).split(separator: "=").map(String.init)
            let read = try XCTUnwrap(numbers.read(.point, [tag[0]: tag[1]]).rule)
            report.byRule[.point, default: [:]][read] = [0x01: ZoomTally(count: 9, zooms: zooms)]
        }
        return RuleWitnesses(report, numbers)
    }

    /// The build paints a mark on a number of its own.
    func testAMarkOfKmapKeepsItsZooms() throws {
        let mark = "kmap:ferrata_end=yes [0x660a resolution 22 continue]", row = "+ \(mark)"
        let seen = [0x660a: [24], 0x02: [24, 22, 20, 18]]
        XCTAssertEqual(try sheet(mark, seen: seen), [])
        XCTAssertEqual(try sheet(mark, ["@@ points", row], seen: seen, already: [mark]), ["@@ points", row])
    }

    func testARuleIsDrawnWhereItsNumberIs() throws {
        for (seen, rules) in [
            ([24, 22, 20, 18], []), ([24, 22, 20], ["a=b [0x01 resolution 20]"]),
            ([22, 20], ["a=b [0x01 resolution 20-23]"]),
            ([24, 20], ["a=b [0x01 resolution 20-21 continue]", "a=b [0x01 resolution 24]"]),
            ([], [])
        ] as [([Int], [String])] {
            XCTAssertEqual(
                try sheet("a=b [0x01 resolution 18]", seen: [0x01: seen, 0x02: [24, 22, 20, 18]]),
                rules.isEmpty ? [] : ["@@ points", "- a=b [0x01 resolution 18]"] + rules.map { "+ " + $0 },
                "\(seen)"
            )
        }
    }

    /// Cities further out on the number of all places.
    func testAFewStraysAreOfTheRuleThatDrawsThem() throws {
        let rules = ["a=b [0x01 resolution 20]", "c=d [0x01 resolution 20]", "e=f [0x01 resolution 20]"]
        let drawn = [
            rules[0]: [24: 160, 23: 3, 22: 3, 21: 3, 20: 3], rules[1]: [24: 40, 23: 3, 22: 3, 21: 3, 20: 3],
            rules[2]: [24: 40, 23: 1, 22: 1, 21: 1, 20: 1], "g=h [0x01 resolution 20]": [24: 2]
        ]
        let seen = [0x01: Array(repeating: 24, count: 400) + [22, 22, 22, 20, 20, 20]]
        XCTAssertEqual(
            try sheet("", seen: seen, drawn: drawn).filter { $0.hasPrefix("+ ") },
            ["+ a=b [0x01 resolution 24]", "+ e=f [0x01 resolution 24]"],
            "the last was hardly seen"
        )
    }

    /// Paths drawn close up, on the number of all streets for walkers.
    func testARuleNotSeenAtAZoomIsThereByItsShareOfTheNumber() throws {
        let path = "a=b [0x01 resolution 20]", street = "c=d [0x01 resolution 20]"
        for (count, others, isThere) in [(39, 0, false), (40, 0, true), (19, 160, false), (20, 160, true)] {
            let seen = [0x01: Array(repeating: 24, count: 200) + Array(repeating: 20, count: count)]
            let drawn = [path: [24: 160], street: [24: others, 20: 2]]
            let rules = try sheet(path, seen: seen, drawn: drawn).filter { $0.hasPrefix("+ a=b") }
            let further = isThere ? ["+ a=b [0x01 resolution 20-21 continue]"] : []
            XCTAssertEqual(rules, further + ["+ a=b [0x01 resolution 24]"], "\(count) \(others)")
        }
        let few = [0x01: Array(repeating: 24, count: 200) + Array(repeating: 20, count: 10)]
        let once = try sheet(path, seen: few, drawn: [path: [24: 160, 21: 1, 20: 1]])
        XCTAssertEqual(once.filter { $0.hasPrefix("+ a=b") }.count, 2, "seen there")
    }

    func testARuleWithNoneOfTheZoomsTakesTheNearest() throws {
        for (rule, seen, moved) in [
            ("resolution 24", [22, 20], "resolution 23-23"), ("resolution 18-19", [24, 22], "resolution 22-22"),
            ("resolution 18-21", [24], "resolution 24")
        ] {
            XCTAssertEqual(
                try sheet("a=b [0x01 \(rule)]", seen: [0x01: seen]).last,
                "+ a=b [0x01 \(moved)]"
            )
        }
    }

    func testARoadLosesNoZoomInTheMiddle() throws {
        let road = "a=b [0x01 road_class=1 road_speed=1 resolution"
        XCTAssertEqual(try sheet("\(road) 18]", seen: [0x01: [24, 20]]).last, "+ \(road) 20]")
        XCTAssertEqual(try sheet("\(road) 24]", seen: [0x01: [20]]), [])
    }

    /// 1 number: farmland close up and housing further out.
    func testARunOfZoomsSeenOnOtherObjectsIsNotOfTheRule() throws {
        let rule = "natural=spring [0x01 resolution 20]", other = "amenity=cafe [0x01 resolution 20]"
        for (mine, others, isOwn) in [(0, 9, false), (1, 9, true), (0, 2, true)] {
            let seen = [rule: [24: 9, 20: mine, 21: mine], other: [20: others, 21: others]]
            let lines = try sheet(rule, seen: [0x01: [24, 20], 0x02: [22]], drawn: seen)
            XCTAssertEqual(
                lines.filter { $0.hasPrefix("+ natural=") },
                (isOwn ? ["+ natural=spring [0x01 resolution 20-21 continue]"] : [])
                    + ["+ natural=spring [0x01 resolution 24]"]
            )
        }
        let few = [rule: [24: 2], other: [20: 9]]
        XCTAssertEqual(
            try sheet(rule, seen: [0x01: [24, 20], 0x02: [22]], drawn: few).filter { $0.hasPrefix("+ natural=") }.count,
            2
        )
    }

    func testTheRulesOfTheSheetAreCutTooAndNoRuleTwice() throws {
        let rule = "a=b [0x01 resolution 18]"
        let entry = [
            "@@ points", "- " + rule, "+ a=b [0x02 resolution 18 continue]", "+ a=b [0x03 resolution 25]",
            "+ a=b [0x01 resolution 18]"
        ]
        XCTAssertEqual(
            try sheet(rule, entry, seen: [0x01: [24], 0x02: [22, 20], 0x03: [18]], already: [rule]),
            [
                "@@ points", "- " + rule, "+ a=b [0x02 resolution 20-23 continue]", "+ a=b [0x03 resolution 25]",
                "+ a=b [0x01 resolution 24]"
            ]
        )
    }
}
