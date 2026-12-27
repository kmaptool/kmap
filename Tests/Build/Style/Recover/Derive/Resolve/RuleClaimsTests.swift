import XCTest

@testable import kmap

final class RuleClaimsTests: XCTestCase {
    func testClaimsOnOneRuleLineGatherAndTheSameTextInAnotherFileIsAnotherRule() throws {
        let rules = try MiniRuleBook.load()
        let inLines = try XCTUnwrap(rules.lines(for: "highway=footway", kind: .line)?.first)
        let inPolygons = try XCTUnwrap(rules.lines(for: "highway=footway", kind: .area)?.first)
        let meaning = MiniRuleBook.bucket([inLines], tag: "highway=footway", count: 4)
        var claims = RuleClaims(defaultsOf: [])
        claims.claim(inLines, by: CodeEvidence(kind: .line, type: 0x30), meaning: meaning)
        claims.claim(inLines, by: CodeEvidence(kind: .line, type: 0x31), meaning: meaning)
        claims.claim(inPolygons, by: CodeEvidence(kind: .area, type: 0x30), meaning: meaning)
        XCTAssertEqual(claims.rules.count, 2)
        XCTAssertEqual(claims.rules["lines:" + inLines.text]?.codes.map(\.type), [0x30, 0x31])
        XCTAssertEqual(claims.rules["lines:" + inLines.text]?.codes.first?.weight, 4)
    }

    func testADefaultCodeClaimsTheLinesItAlreadyEmits() throws {
        let rules = try MiniRuleBook.load()
        let path = try XCTUnwrap(rules.lines(for: "highway=path", kind: .line))
        let meaning = MiniRuleBook.bucket(path, tag: "highway=path", count: 10)
        let claims = RuleClaims(defaultsOf: [
            MiniRuleBook.reading(.line, 0x16, foreign: false, ["p": meaning]),
            MiniRuleBook.reading(.line, 0x30, foreign: true, ["p": meaning]),
            MiniRuleBook.reading(.line, 0x02, foreign: false, ["p": meaning])
        ])
        XCTAssertEqual(claims.rules.values.flatMap { $0.codes.map(\.type) }, [0x16])
    }

    func testNarrowingsAdditionsAndVerdictsAreKept() throws {
        let rules = try MiniRuleBook.load()
        let path = try XCTUnwrap(rules.lines(for: "highway=path", kind: .line)?.first)
        var claims = RuleClaims(defaultsOf: [])
        claims.narrow(path)
        claims.add(RuleAddition(tag: "a=b", key: "a", type: 0x30, witnesses: 5, ids: []), kind: .line)
        claims.judge("L30", CodeVerdict(agrees: true, meaning: "a=b"))
        XCTAssertNotNil(claims.narrowed["lines:" + path.text])
        XCTAssertEqual(claims.additions[.line]?.map(\.tag), ["a=b"])
        XCTAssertEqual(claims.verdicts["L30"]?.agrees, true)
    }

    func testTheRulesOfAnUndrawnNumberAreLeftOut() throws {
        let path = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "highway=path [0x16 resolution 22]"))
        let road = try XCTUnwrap(
            DefaultRuleLine(file: "lines", text: "highway=steps [0x16 road_class=0 road_speed=0 resolution 22]")
        )
        let field = try XCTUnwrap(DefaultRuleLine(file: "polygons", text: "landuse=farmland [0x16 resolution 22]"))
        let shop = try XCTUnwrap(DefaultRuleLine(file: "polygons", text: "shop=* [0x08 resolution 22]"))
        var claims = RuleClaims(defaultsOf: [])
        for (line, kind) in [(path, ElementKind.line), (road, .line), (field, .area)] {
            claims.claim(
                line,
                by: CodeEvidence(kind: kind, type: 0x30),
                meaning: MiniRuleBook.bucket([line], tag: "a=b", count: 4)
            )
        }
        claims.narrow(shop)
        let left = claims.leavingOut(.of([.line: [0x16]]))
        XCTAssertEqual(left.rules.keys.sorted(), ["polygons:" + field.text])
        XCTAssertEqual(left.narrowed.count, 1)
        XCTAssertEqual(claims.leavingOut(.of([.area: [0x08]])).narrowed.count, 0)
    }

    func testThePicturesOfATagAreThoseClaimedForItsPoints() throws {
        let line = try XCTUnwrap(DefaultRuleLine(file: "points", text: "amenity=cafe [0x2a0e resolution 24]"))
        let bar = try XCTUnwrap(DefaultRuleLine(file: "points", text: "amenity=bar [0x2a0f resolution 24]"))
        let area = try XCTUnwrap(DefaultRuleLine(file: "polygons", text: "amenity=cafe [0x13 resolution 24]"))
        var claims = RuleClaims(defaultsOf: [])
        for (line, kind, type, tag) in [
            (line, ElementKind.point, 0x2a01, "amenity=cafe"), (bar, .point, 0x2a02, "amenity=bar"),
            (area, .area, 0x13, "amenity=cafe")
        ] {
            claims.claim(
                line,
                by: CodeEvidence(kind: kind, type: type),
                meaning: MiniRuleBook.bucket([line], tag: tag, count: 4)
            )
        }
        for (kind, type) in [(ElementKind.point, 0x2a03), (.line, 0x30)] {
            claims.add(RuleAddition(tag: "shop=toys", key: "shop", type: type, witnesses: 5, ids: []), kind: kind)
        }
        XCTAssertEqual(claims.pictures(of: "shop=toys"), [0x2a03])
        XCTAssertNil(claims.pictures(of: "shop=mall"))
        XCTAssertEqual(claims.pictures(of: "amenity=cafe"), [0x2a01])
    }
}
