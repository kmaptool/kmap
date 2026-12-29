import XCTest

@testable import kmap

final class RoadNumberSheetTests: PortTestCase {
    private let rule = "junction=roundabout & highway=primary [0x0c road_class=3 road_speed=1 resolution 24 continue]"

    /// - Parameter drawn: how many roundabouts each of their numbers draws.
    private func sheet(
        _ drawn: [Int: Int],
        undrawn: UndrawnRules = UndrawnRules(),
        ladders: SheetLadders = SheetLadders(),
        already: Set<String> = [],
        others: String = "highway=primary [0x03 road_class=3 road_speed=4 resolution 17]",
        painted: [Int] = [],
        blank: [Int] = [],
        agrees: Bool = false
    ) throws -> [String] {
        let folder = try folder(lines: rule + "\n\(others)\n")
        let pixels = painted.map { ($0, "\"1 c #FFD000\"") } + blank.map { ($0, "\"1 c none\"") }
        let typ = pixels.map { "[_line]\nType=0x\(String($0, radix: 16))\nXpm=\"0 0 1 0\"\n\($1)\n[end]\n" }.joined()
        var report = RecoveryReport()
        report.byRoad = [0: drawn]
        return RoadNumberSheet(
            rules: DefaultRuleBookReader.book(from: folder),
            witnesses: RuleWitnesses(report, ObjectNumbers(directory: folder)),
            undrawn: undrawn,
            ladders: ladders,
            paint: TheirPaint(
                typDefined: [.line: Set(painted + blank)],
                verdicts: [DeriveKeys.code(.line, 0x0c): CodeVerdict(agrees: agrees, meaning: "highway=secondary")]
            ),
            typ: typ.isEmpty ? nil : TypSource.parse(typ)
        ).lines(already: already)
    }

    func testARoundaboutTakesTheNumberThatRoutesItInTheirMap() throws {
        let taken = [
            "@@ lines", "- " + rule,
            "+ junction=roundabout & highway=primary [0x02 road_class=3 road_speed=1 resolution 24 continue]"
        ]
        XCTAssertEqual(try sheet([0x02: 9]), taken)
        XCTAssertEqual(try sheet([0x02: 5]), [], "too few")
        XCTAssertEqual(try sheet([0x0c: 9, 0x02: 8]), [], "the number of the rule")
        XCTAssertEqual(try sheet([0x02: 9], already: [rule]), [])
        XCTAssertEqual(try sheet([0x02: 9], undrawn: .of([.line: [0x0c]])), [])
    }

    func testThePaintOverTheNumberIsTakenAlong() throws {
        let primary = try XCTUnwrap(
            DefaultRuleLine(file: "lines", text: "highway=primary [0x03 road_class=3 road_speed=4 resolution 17]")
        )
        var ladders = SheetLadders()
        ladders.note(primary, on: 0x02, [(0x10e04, [20: 9, 24: 9]), (0x06, [24: 9])], weight: 9)
        XCTAssertEqual(
            try sheet([0x02: 9], ladders: ladders).filter { $0.hasPrefix("+ ") },
            [
                "+ junction=roundabout & highway=primary [0x10e04 resolution 20-24 continue]",
                "+ junction=roundabout & highway=primary [0x02 road_class=3 road_speed=1 resolution 24 continue]"
            ]
        )
    }

    private func number(_ sheet: [String]) -> Int? {
        sheet.last { $0.hasPrefix("+ junction") }
            .flatMap { DefaultRuleLine(file: "lines", text: String($0.dropFirst(2)))?.number }
    }

    func testFewerObjectsTellWhereTheNumberIsAPictureOfAnotherThing() throws {
        for (drawn, agrees, painted, told) in [
            (3, false, [0x0c], 0x02), (2, false, [0x0c], nil), (3, true, [0x0c], nil), (3, false, [], nil)
        ] as [(Int, Bool, [Int], Int?)] {
            XCTAssertEqual(
                number(try sheet([0x02: drawn], painted: painted, agrees: agrees)),
                told,
                "\(drawn) \(agrees)"
            )
        }
        XCTAssertNil(number(try sheet([0x02: 3], blank: [0x0c])), "a blank number shows nothing")
    }

    func testARoadThatIsLeftOutTakesNoPictureOfAnotherThing() throws {
        let others = """
            highway=primary [0x03 road_class=3 road_speed=4 resolution 17]
            highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            highway=service [0x07 road_class=0 road_speed=2 resolution 23]
            """
        let undrawn = UndrawnRules.of([.line: [0x0c]])
        func number(
            _ drawn: [Int: Int] = [:],
            painted: [Int] = [0x0c],
            blank: [Int] = [],
            agrees: Bool = false,
            already: Set<String> = []
        ) throws -> Int? {
            self.number(
                try sheet(
                    drawn,
                    undrawn: undrawn,
                    already: already,
                    others: others,
                    painted: painted,
                    blank: blank,
                    agrees: agrees
                )
            )
        }
        XCTAssertEqual(try number(), 0x03, "the receiver's number of the class")
        XCTAssertEqual(try number(painted: [0x0c, 0x03]), 0x02, "the next class")
        XCTAssertEqual(try number(blank: [0x07]), 0x07, "one that shows nothing goes first")
        XCTAssertEqual(try number([0x05: 6]), 0x05, "that of its objects that are drawn")
        XCTAssertEqual(try number([0x05: 5]), 0x03, "too few")
        XCTAssertNil(try number(agrees: true))
        XCTAssertNil(try number(painted: []))
        XCTAssertNil(try number(painted: [0x0c, 0x02, 0x03, 0x07]), "all numbers are pictures")
        let primary = "highway=primary [0x03 road_class=3 road_speed=4 resolution 17]"
        XCTAssertEqual(try number(already: [primary]), 0x03, "also of a road that is written")
    }

    func testARoadThatIsLeftOutHasNoStrokes() throws {
        let primary = try XCTUnwrap(
            DefaultRuleLine(file: "lines", text: "highway=primary [0x03 road_class=3 road_speed=4 resolution 17]")
        )
        var ladders = SheetLadders()
        ladders.note(primary, on: 0x03, [(0x10e04, [20: 9, 24: 9])], weight: 9)
        let sheet = try sheet([:], undrawn: .of([.line: [0x0c]]), ladders: ladders, painted: [0x0c])
        XCTAssertEqual(sheet.filter { $0.hasPrefix("+ ") }.count, 1, "\(sheet)")
        XCTAssertEqual(number(sheet), 0x03)
    }

    func testSquaresThatAreLeftOutAreRoutedUnseen() throws {
        let street = "highway=pedestrian {set a=b} [0x16 road_class=0 road_speed=0 resolution 22 continue with_actions]"
        let unseen = "highway=service [0x07 road_class=0 road_speed=2 resolution 23]"
        func sheet(
            _ squares: GroundCount,
            streets: GroundCount = .of(60),
            painted: [Int] = [0x16],
            already: [String] = []
        ) throws -> [String] {
            let folder = try folder(lines: "\(street)\n\(unseen)\n")
            let pixels = painted.map { ($0, "\"1 c #FFD000\"") } + [(0x07, "\"1 c none\"")]
            let typ = pixels.map { "[_line]\nType=0x\(String($0, radix: 16))\nXpm=\"0 0 1 0\"\n\($1)\n[end]\n" }
            let pedestrian = ["highway": "pedestrian"]
            return RoadNumberSheet(
                rules: DefaultRuleBookReader.book(from: folder),
                witnesses: RuleWitnesses(),
                undrawn: UndrawnRules(
                    rules: .of([(pedestrian, streets)], squares: [(pedestrian, squares)], .line, in: folder)
                ),
                ladders: SheetLadders(),
                typ: TypSource.parse(typ.joined())
            ).withoutSquares(in: already)
        }
        func rule(_ area: String, _ number: String, _ ending: String = "resolution 22 continue with_actions]") -> String
        {
            "+ highway=pedestrian & area\(area) {set a=b} [\(number) road_class=0 road_speed=0 \(ending)"
        }
        let split = ["@@ lines", "- " + street, rule("=yes", "0x07"), rule("!=yes", "0x16")]
        XCTAssertEqual(try sheet(.of(14, absent: 104)), split)
        XCTAssertEqual(try sheet(.of(104, absent: 14)), [])
        XCTAssertEqual(try sheet(.of(absent: 9), streets: .of(absent: 90)), [], "no street of it is drawn")
        XCTAssertEqual(
            try sheet(.of(absent: 9), painted: []).filter { $0.contains("area") },
            [],
            "a number without a picture stays, so there is nothing to split"
        )
        let own = ["@@ lines", "- " + street, "+ " + street.replacingOccurrences(of: "0x16", with: "0x06"), "@@ points"]
        XCTAssertEqual(
            try sheet(.of(absent: 9), already: own),
            ["@@ lines", "- " + street, rule("=yes", "0x07"), rule("!=yes", "0x06"), "@@ points"]
        )
    }

    /// mkgmap makes no area of a way that a rule for lines ends.
    func testSquaresGoOnToTheRulesForTheirAreas() throws {
        let street = "highway=pedestrian [0x16 road_class=0 road_speed=0 resolution 22]"
        let folder = try folder(lines: street + "\nhighway=service [0x07 road_class=0 road_speed=2 resolution 23]\n")
        let pedestrian = ["highway": "pedestrian"]
        let sheet = RoadNumberSheet(
            rules: DefaultRuleBookReader.book(from: folder),
            witnesses: RuleWitnesses(),
            undrawn: UndrawnRules(
                rules: .of([(pedestrian, .of(60))], squares: [(pedestrian, .of(absent: 9))], .line, in: folder)
            ),
            ladders: SheetLadders(),
            typ: TypSource.parse("[_line]\nType=0x16\nXpm=\"0 0 1 0\"\n\"1 c #FFD000\"\n[end]\n")
        )
        for (rows, goesOn) in [
            (["@@ polygons", "+ highway=pedestrian [0x3e resolution 23]"], true),
            (["@@ polygons", "+ highway=pedestrian [0x3e resolution 25]"], false),
            (["@@ polygons", "- highway=pedestrian [0x3e resolution 23]"], false),
            (["@@ polygons", "+ highway=platform [0x3e resolution 23]"], false),
            (["@@ points", "+ highway=pedestrian [0x3e resolution 23]"], false)
        ] {
            let square = sheet.withoutSquares(in: rows).first { $0.contains("area=yes") }
            XCTAssertEqual(square?.hasSuffix(" resolution 22 continue]"), goesOn, "\(rows) \(square ?? "")")
        }
        let going = ["a=b [0x16 resolution 22 continue with_actions]"]
        XCTAssertEqual(SheetRuleText.goingOn(going), going)
    }
}
