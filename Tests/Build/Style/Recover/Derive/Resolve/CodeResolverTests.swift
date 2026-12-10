import XCTest

@testable import kmap

final class CodeResolverTests: DeriveTestCase {
    func testOpenGroundDoesNotTakeTheBuildingsWithIt() {
        var seed: Int64 = 0
        let report = derive([
            "A13": forCode(
                .area,
                0x13,
                seed: &seed,
                [
                    (["building": "yes"], 300),
                    (["building": "yes", "landuse": "military"], 30)
                ]
            ),
            "A36": forCode(.area, 0x36, seed: &seed, [(["landuse": "military"], 15)])
        ])
        XCTAssertTrue(
            report.sheet.contains("+ landuse=military & building!=* [0x36"),
            report.sheet
        )
        XCTAssertTrue(
            report.sheet.contains("+ landuse=military & building!=* [0x04"),
            "our rule keeps the yards, the buildings fall through: " + report.sheet
        )
        XCTAssertFalse(report.sheet.contains("[0x13 resolution 20]"), report.sheet)
    }

    func testAHandfulOfMistaggedBuildingsDoesNotSplitTheWoods() {
        var seed: Int64 = 0
        let report = derive([
            "A13": forCode(
                .area,
                0x13,
                seed: &seed,
                [
                    (["building": "yes"], 300),
                    (["building": "yes", "landuse": "forest"], 3)
                ]
            ),
            "A52": forCode(.area, 0x52, seed: &seed, [(["landuse": "forest"], 200)])
        ])
        XCTAssertTrue(report.sheet.contains("+ landuse=forest [0x52"), report.sheet)
        XCTAssertFalse(report.sheet.contains("building!=*"), report.sheet)
    }

    func testAYardNobodyBuildsOnKeepsAPlainRule() {
        var seed: Int64 = 0
        let report = derive([
            "A25": forCode(.area, 0x25, seed: &seed, [(["power": "substation"], 10)])
        ])
        XCTAssertTrue(report.sheet.contains("+ power=substation [0x25"), report.sheet)
    }

    func testACollidingNumberReAimsAChainItDoesNotOwn() {
        // Their 0x1c draws barracks, kmap's 0x1c farmland: the military rule is re-aimed onto
        // their number, farmland left to other evidence.
        var seed: Int64 = 0
        let report = derive([
            "A1C": forCode(
                .area,
                0x1c,
                seed: &seed,
                [(["landuse": "military"], 10)]
            )
        ])
        XCTAssertTrue(
            report.sheet.contains(
                "+ landuse=military [0x1c resolution 20]"
            ),
            report.sheet
        )
    }

    func testAChainFollowsWhatTheMapActuallyDrew() {
        // Every forest drawn as 0x50: the plain rule stands, and the needle line, whose own code
        // the map never uses, follows the map. On a map drawing 0x57 the witnessed-line guard
        // keeps it.
        var seed: Int64 = 0
        let report = derive([
            "A50": forCode(
                .area,
                0x50,
                seed: &seed,
                [(["landuse": "forest"], 10)]
            )
        ])
        XCTAssertFalse(report.sheet.contains("- landuse=forest [0x50"), report.sheet)
        XCTAssertTrue(
            report.sheet.contains(
                "+ landuse=forest & leaf_type=needleleaved [0x50 resolution 22]"
            ),
            report.sheet
        )
    }

    func testOnlyTheUnwitnessedLinesOfAChainAreReAimed() {
        // Forest under 0x50, which the chain owns, and 0x1c, which it does not: the needle line is
        // re-aimed, the 0x50 line stands.
        var seed: Int64 = 0
        let report = derive([
            "A50": forCode(.area, 0x50, seed: &seed, [(["landuse": "forest"], 10)]),
            "A1C": forCode(.area, 0x1c, seed: &seed, [(["landuse": "forest"], 10)])
        ])
        XCTAssertTrue(
            report.sheet.contains(
                "- landuse=forest & leaf_type=needleleaved [0x57 resolution 22]"
            ),
            report.sheet
        )
        XCTAssertFalse(report.sheet.contains("- landuse=forest [0x50"), report.sheet)
    }

    func testAForeignCodeClaimsTheRuleOfWhatItDraws() throws {
        let rules = try MiniRuleBook.load()
        let path = try XCTUnwrap(rules.lines(for: "highway=path", kind: .line))
        let reading = CodeReading(
            key: "L30",
            code: {
                var code = CodeEvidence(kind: .line, type: 0x30)
                for id in 1...20 { code.sources[Int64(id)] = ["highway": "path"] }
                return code
            }(),
            buckets: ["path": MiniRuleBook.bucket(path, tag: "highway=path", count: 20)],
            meant: 20,
            foreign: true
        )
        var resolver = CodeResolver(readings: [reading], rules: rules, ground: [:])
        let outcome = resolver.resolve(resolver.readings[0])
        XCTAssertEqual(outcome.status, .resolved)
        XCTAssertEqual(resolver.claims.rules.values.flatMap { $0.codes.map(\.type) }, [0x30])
        let verdict = resolver.claims.verdicts[DeriveKeys.code(.line, 0x30)]
        XCTAssertEqual(verdict?.agrees, false, "the rule emits another number")
        XCTAssertTrue(resolver.witnessedSlots.contains("L:lines:" + path[0].text))
    }

    func testACodeSeenOnceStaysASingleWitness() throws {
        let rules = try MiniRuleBook.load()
        let path = try XCTUnwrap(rules.lines(for: "highway=path", kind: .line))
        var code = CodeEvidence(kind: .line, type: 0x30)
        code.sources[1] = ["highway": "path"]
        let reading = CodeReading(
            key: "L30",
            code: code,
            buckets: ["path": MiniRuleBook.bucket(path, tag: "highway=path", count: 1)],
            meant: 1,
            foreign: true
        )
        var resolver = CodeResolver(readings: [reading], rules: rules, ground: [:])
        XCTAssertEqual(resolver.resolve(reading).status, .singleWitness)
        XCTAssertTrue(resolver.claims.rules.isEmpty)
    }
}
