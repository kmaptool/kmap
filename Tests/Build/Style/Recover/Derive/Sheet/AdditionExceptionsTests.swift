import XCTest

@testable import kmap

final class AdditionExceptionsTests: DeriveTestCase {
    private typealias Objects = (type: Int, tags: [String: String], ids: Range<Int64>)

    /// The kinds that new rules for a tag leave to the rule for forests.
    private func kinds(
        _ objects: [Objects],
        for tags: [String] = ["leisure=resort"],
        type: Int = 0x25,
        kind: ElementKind = .area,
        at zooms: ZoomBand = ZoomBand(low: 19, high: 24),
        sheet: [String] = []
    ) throws -> [[String]] {
        var codes: [String: CodeEvidence] = [:]
        for (type, tags, ids) in objects {
            for id in ids {
                codes[Evidence.key(.area, type), default: CodeEvidence(kind: .area, type: type)].sources[id] = tags
            }
        }
        var report = RecoveryReport()
        let readings = try CodeReader(rules: rules).read(Evidence(codes: codes), into: &report)
        let additions = tags.map { tag in
            RuleAddition(tag: tag, key: DeriveKeys.key(of: tag), type: type, witnesses: 9, ids: [])
        }
        return AdditionExceptions(
            readings: Dictionary(uniqueKeysWithValues: readings.map { ($0.key, $0) }),
            sheet: SheetEntries(sheet)
        ).kinds(for: additions, at: additions.map { _ in zooms }, kind)
    }

    private let both = ["leisure": "resort", "landuse": "forest"]

    func testAKindThatARuleOfOursDrawsIsLeftToIt() throws {
        XCTAssertEqual(try kinds([(0x50, both, 1..<4)]), [["landuse=forest"]])
        XCTAssertEqual(try kinds([(0x50, both, 1..<3)]), [[]], "too few")
        XCTAssertEqual(try kinds([(0x50, ["landuse": "forest"], 1..<9)]), [[]], "without the tag")
        XCTAssertEqual(try kinds([(0x50, ["leisure": "park", "landuse": "forest"], 1..<9)]), [[]])
        XCTAssertEqual(try kinds([(0x50, both, 1..<4)], kind: .line), [[]])
    }

    /// A new rule for open ground may be of a tag that a rule of ours has.
    func testTheTagOfTheNewRuleItselfIsNoKind() throws {
        XCTAssertEqual(try kinds([(0x50, ["landuse": "forest"], 1..<9)], for: ["landuse=forest"]), [[]])
    }

    /// The rules that go on, and the 1st that does not.
    func testARuleOfOursHasTheNumbersOfItsLayers() throws {
        let beach = "natural=beach [0x10 resolution 24 continue]\nnatural=beach [0x11 resolution 20]\n"
        try FileTools.write(
            beach + "natural=beach [0x12 resolution 20]\n",
            to: folder.appendingPathComponent("polygons")
        )
        rules = DefaultRuleBookReader.book(from: folder)
        for (type, left) in [(0x10, ["natural=beach"]), (0x11, ["natural=beach"]), (0x12, [])] {
            XCTAssertEqual(try kinds([(type, ["leisure": "resort", "natural": "beach"], 1..<4)]), [left])
        }
    }

    func testTheRulesOfAKindReachAsFarOutAsAnyOfThem() throws {
        let far = "natural=beach [0x10 resolution 18-20 continue]\n", near = "natural=beach [0x10 resolution 21]\n"
        for (text, left) in [(far + near, ["natural=beach"]), (near, [])] {
            try FileTools.write(text, to: folder.appendingPathComponent("polygons"))
            rules = DefaultRuleBookReader.book(from: folder)
            let resorts: Objects = (0x10, ["leisure": "resort", "natural": "beach"], 1..<4)
            XCTAssertEqual(try kinds([resorts], type: 0x10, at: ZoomBand(low: 18, high: 24)), [left])
        }
    }

    func testAKindWithTheNewNumberTooIsNot() throws {
        XCTAssertEqual(try kinds([(0x50, both, 1..<9), (0x25, both, 1..<5)]), [[]], "half of them")
        XCTAssertEqual(try kinds([(0x50, both, 1..<9), (0x25, both, 1..<4)]), [["landuse=forest"]])
        XCTAssertEqual(try kinds([(0x25, both, 1..<9)]), [[]])
        XCTAssertEqual(try kinds([(0x33, both, 1..<9)]), [[]], "drawn neither way")
        XCTAssertEqual(try kinds([(0x50, both, 1..<9), (0x33, both, 1..<9)]), [["landuse=forest"]], "with another")
    }

    /// Reeds have the number of the wetlands: the rule for wetlands draws them, further out too.
    func testAKindWhoseRuleHasTheSameNumberIsLeftToIt() throws {
        XCTAssertEqual(try kinds([(0x50, both, 1..<4)], type: 0x50), [["landuse=forest"]])
        let moved = [
            "@@ polygons", "- landuse=forest [0x50 resolution 19]", "+ landuse=forest [0x25 resolution 19]"
        ]
        XCTAssertEqual(try kinds([(0x25, both, 1..<4)], sheet: moved), [["landuse=forest"]])
        XCTAssertEqual(try kinds([(0x50, both, 1..<4)], sheet: moved), [[]])
    }

    /// Sanatoriums, which the rule of ours draws close up alone. The zooms of another number do not matter.
    func testAKindWhoseRuleEndsBeforeTheNewOneIsNot() throws {
        for (type, zooms, left) in [
            (0x50, ZoomBand(low: 18, high: 24), []), (0x50, ZoomBand(low: 19, high: 24), ["landuse=forest"]),
            (0x50, ZoomBand(low: 20, high: 24), ["landuse=forest"]),
            // The new rule would take them from the closest zooms.
            (0x50, ZoomBand(low: 18, high: 23), ["landuse=forest"]),
            (0x25, ZoomBand(low: 18, high: 24), ["landuse=forest"])
        ] {
            XCTAssertEqual(try kinds([(0x50, both, 1..<4)], type: type, at: zooms), [left], "\(type) \(zooms)")
        }
        let layers = [
            "@@ polygons", "- landuse=forest [0x50 resolution 19]",
            "+ landuse=forest [0x50 resolution 16-18 continue]", "+ landuse=forest [0x50 resolution 19]"
        ]
        let further = ZoomBand(low: 18, high: 24)
        XCTAssertEqual(try kinds([(0x50, both, 1..<4)], type: 0x50, at: further, sheet: layers), [["landuse=forest"]])
    }

    func testEachNewRuleHasItsOwnKinds() throws {
        let farms = ["leisure": "garden", "landuse": "farmland"],
            military = ["leisure": "garden", "landuse": "military"]
        let objects: [Objects] = [(0x50, both, 1..<4), (0x1c, farms, 10..<14), (0x04, military, 20..<24)]
        XCTAssertEqual(
            try kinds(objects, for: ["leisure=garden", "sport=golf", "leisure=resort", "leisure=*"]),
            [["landuse=farmland", "landuse=military"], [], ["landuse=forest"], ["landuse=*"]]
        )
    }
}
