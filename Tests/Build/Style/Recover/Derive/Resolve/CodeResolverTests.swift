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

    /// On a small map too few open ones are seen to tell by.
    func testTheNumberOfAllBuildingsTakesNoRuleOfOpenGround() throws {
        try FileTools.write(
            "tourism=* & area!=no [0x21 resolution 24]\nbuilding=* & building!=no [0x13 resolution 24]\n",
            to: folder.appendingPathComponent("polygons")
        )
        func sheet(_ hotels: Int, _ buildings: [(tags: [String: String], count: Int)]) -> String {
            var seed: Int64 = 0
            let drawn = [(tags: ["building": "yes", "tourism": "hotel"], count: 11)] + buildings
            return derive(
                [
                    "A\(String(hotels, radix: 16))": forCode(.area, hotels, seed: &seed, drawn),
                    "A21": forCode(.area, 0x21, seed: &seed, [(["tourism": "artwork"], 3)])
                ],
                typDefined: [:]
            ).sheet
        }
        let plain = [(tags: ["building": "yes"], count: 300)]
        XCTAssertFalse(sheet(0x13, plain).contains("+ tourism=* & area!=no [0x13"), sheet(0x13, plain))
        XCTAssertTrue(sheet(0x40, []).contains("+ tourism=* & area!=no [0x40"), sheet(0x40, []))
        // The buildings themselves go along with their number.
        let moved = sheet(0x1d, plain)
        XCTAssertTrue(moved.contains("+ building=* & building!=no [0x1d"), moved)
        XCTAssertFalse(moved.contains("+ tourism=* & area!=no [0x1d"), moved)
    }

    /// Shops with an icon by their kind. A few pets with that of the bars are no evidence of the bars.
    func testAKindThatTheNumberOfItsRuleHardlyDrawsHasItsOwn() throws {
        try FileTools.write(
            "shop=* [0x2e0c resolution 24]\namenity=bar [0x2e02 resolution 24]\n",
            to: folder.appendingPathComponent("points")
        )
        for (alcohol, kiosk, isOwn) in [(0, 0, true), (4, 0, true), (39, 0, true), (40, 0, false), (39, 40, false)] {
            var seed: Int64 = 0
            let sheet = derive(
                [
                    "P2e0c": forCode(
                        .point,
                        0x2e0c,
                        seed: &seed,
                        [
                            (["shop": "pet"], 58), (["shop": "books"], 300), (["shop": "alcohol"], alcohol),
                            (["shop": "kiosk"], kiosk)
                        ]
                    ),
                    "P2e02": forCode(
                        .point,
                        0x2e02,
                        seed: &seed,
                        [(["shop": "alcohol"], 200), (["shop": "kiosk"], kiosk * 5), (["shop": "pet"], 3)]
                    )
                ],
                typDefined: [:]
            ).sheet
            XCTAssertEqual(sheet.contains("+ shop=alcohol [0x2e02"), isOwn, "\(alcohol) \(kiosk) \(sheet)")
            XCTAssertFalse(sheet.contains("shop=pet [0x2e02"), sheet)
        }
    }

    /// Of 2 bars nothing is known, though they are a quarter.
    func testAKindOfFewObjectsIsNotOfTheNumberOfItsRule() throws {
        try FileTools.write(
            "shop=* [0x2e0c resolution 24]\namenity=bar [0x2e02 resolution 24]\n",
            to: folder.appendingPathComponent("points")
        )
        for (own, isOwn) in [(2, true), (3, false)] {
            var seed: Int64 = 0
            let books = (tags: ["shop": "books"], count: 9), alcohol = ["shop": "alcohol"]
            let sheet = derive(
                [
                    "P2e0c": forCode(.point, 0x2e0c, seed: &seed, [books, (alcohol, own)]),
                    "P2e02": forCode(.point, 0x2e02, seed: &seed, [(alcohol, 8)])
                ],
                typDefined: [:]
            ).sheet
            XCTAssertEqual(sheet.contains("+ shop=alcohol [0x2e02"), isOwn, "\(own) \(sheet)")
        }
    }

    /// It is routed by its number.
    func testARoadIsNotSplitByKinds() throws {
        try FileTools.write(
            """
            highway=trunk | highway=trunk_link [0x02 road_class=4 road_speed=5 resolution 15]
            highway=primary [0x03 road_class=3 road_speed=4 resolution 18]

            """,
            to: folder.appendingPathComponent("lines")
        )
        for (links, isSplit) in [(3, false), (0, true)] {
            var seed: Int64 = 0
            let sheet = derive(
                [
                    "L2": forCode(
                        .line,
                        0x02,
                        seed: &seed,
                        [(["highway": "trunk"], 40), (["highway": "trunk_link"], links)]
                    ),
                    "L3": forCode(
                        .line,
                        0x03,
                        seed: &seed,
                        [(["highway": "trunk_link"], 60), (["highway": "primary"], 90)]
                    )
                ],
                typDefined: [:]
            ).sheet
            XCTAssertEqual(sheet.contains("0x03"), isSplit, "\(links) \(sheet)")
        }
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

    /// The label of a school's grounds lies on the building beside it.
    func testAHandfulOfManyEarnsNoRuleBesideARealOne() {
        for (many, isRule) in [(150_000, false), (100, true)] {
            var seed: Int64 = 0
            let report = derive(
                [
                    "P2c05": forCode(
                        .point,
                        0x2c05,
                        seed: &seed,
                        [(["amenity": "school"], 60), (["building": "yes"], 31)]
                    )
                ],
                ground: ["amenity=school": 60, "building=yes": many]
            )
            XCTAssertTrue(report.sheet.contains("+ amenity=school & kmap:dup_venue!=yes [0x2c05"), report.sheet)
            XCTAssertEqual(
                report.sheet.contains("+ building=yes & mkgmap:area2poi!=true [0x2c05"),
                isRule,
                report.sheet
            )
        }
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
        let reached = ReachedRules(claimed: [:], witnessed: resolver.witnessed)
        XCTAssertTrue(reached.contains(path[0], .line))
        XCTAssertFalse(reached.isPainted(path[0], .line), "with another number")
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

    /// Most of its objects, or a share where each alternative may have a number. A road is routed by it.
    func testARuleKeepsItsNumberOnlyWhereItDrewAShare() throws {
        let folder = try scratchFolder()
        for (file, rule) in [
            ("lines", "highway=residential [0x06 road_class=0 road_speed=2 resolution 22]\n"),
            ("polygons", "landuse=forest [0x50 resolution 19]\nlanduse=grass | landuse=meadow [0x2a resolution 19]\n"),
            ("points", "")
        ] {
            try FileTools.write(rule, to: folder.appendingPathComponent(file))
        }
        let rules = DefaultRuleBookReader.book(from: folder)
        for (tag, kind, own, kept, claimed) in [
            ("landuse=forest", ElementKind.area, 0x50, 49, [0x52]), ("landuse=forest", .area, 0x50, 50, []),
            ("landuse=grass", .area, 0x2a, 9, [0x52]), ("landuse=grass", .area, 0x2a, 10, []),
            ("highway=residential", .line, 0x06, 3, [])
        ] {
            let line = try XCTUnwrap(rules.lines(for: tag, kind: kind)),
                pair = tag.split(separator: "=").map(String.init)
            func reading(_ type: Int, _ count: Int, first: Int64) -> CodeReading {
                var code = CodeEvidence(kind: kind, type: type)
                for id in first..<first + Int64(count) { code.sources[id] = [pair[0]: pair[1]] }
                return CodeReading(
                    key: Evidence.key(kind, type),
                    code: code,
                    buckets: ["f": MiniRuleBook.bucket(line, tag: tag, count: count, first: first)],
                    meant: count,
                    foreign: false
                )
            }
            var witnesses = RuleWitnesses()
            witnesses.numbers = NumberWitnesses([
                tag: [
                    RuledNumbers(numbers: [own], own: own, isCertain: true): [
                        Evidence.key(kind, own): Sighting(count: kept), Evidence.key(kind, 0x52): Sighting(count: 50)
                    ]
                ]
            ])
            var resolver = CodeResolver(
                readings: [reading(own, kept, first: 1), reading(0x52, 50, first: 100)],
                rules: rules,
                ground: [:],
                witnesses: witnesses
            )
            for entry in resolver.readings { _ = resolver.resolve(entry) }
            let codes = resolver.claims.rules.values.flatMap { $0.codes.map(\.type) }
            XCTAssertEqual(codes.filter { $0 != own }, claimed, "\(tag) \(kept)")
        }
    }

    /// A way of a national border is of 2 districts too, and is drawn as both. A flow is drawn over all
    /// streams, on a number that kmap has for steps.
    func testANumberBesideThatOfTheRuleIsNotInItsPlace() throws {
        let folder = try scratchFolder()
        let rows = "boundary=national [0x1e resolution 12]\nboundary=district [0x1c resolution 20]\n"
        for (file, rule) in [("lines", rows), ("polygons", ""), ("points", "")] {
            try FileTools.write(rule, to: folder.appendingPathComponent(file))
        }
        let rules = DefaultRuleBookReader.book(from: folder), lines = rules.allLines(forKind: "lines")
        let line = try XCTUnwrap(lines.first { $0.emits(0x1e) }),
            district = try XCTUnwrap(lines.first { $0.emits(0x1c) })
        let tags = ["boundary": "national"]
        for (own, other, isLevel, claimed) in [
            (1...20, 1...21, true, []), (1...20, 1...21, false, [0x1c]), (1...20, 1...10, false, []),
            (1...20, 1...11, false, [0x1c]), (1...20, 21...41, true, [0x1c]), (1...3, 1...50, true, [0x1c]),
            (1...20, 21...25, true, [])
        ] {
            func reading(_ type: Int, _ ids: ClosedRange<Int>) -> CodeReading {
                var code = CodeEvidence(kind: .line, type: type)
                for id in ids { code.sources[Int64(id)] = tags }
                var bucket = MeaningBucket(lines: [line])
                bucket.tags = ["boundary=national": ids.count]
                bucket.ids = Set(ids.map(Int64.init))
                var buckets = ["line@\(line.text)": bucket]
                if type == 0x1c, isLevel {
                    var own = MeaningBucket(lines: [district])
                    own.tags = ["boundary=district": 9]
                    own.ids = Set(101...109)
                    buckets["line@\(district.text)"] = own
                    for id in own.ids { code.sources[id] = ["boundary": "district"] }
                }
                return CodeReading(
                    key: Evidence.key(.line, type),
                    code: code,
                    buckets: buckets,
                    meant: code.sources.count,
                    foreign: false
                )
            }
            var witnesses = RuleWitnesses()
            witnesses.numbers = NumberWitnesses([
                "boundary=national": [
                    RuledNumbers(numbers: [0x1e], own: 0x1e, isCertain: true): [
                        "L1e": Sighting(count: own.count), "L1c": Sighting(count: other.count)
                    ]
                ]
            ])
            var resolver = CodeResolver(
                readings: [reading(0x1e, own), reading(0x1c, other)],
                rules: rules,
                ground: [:],
                witnesses: witnesses
            )
            for entry in resolver.readings { _ = resolver.resolve(entry) }
            let codes = resolver.claims.rules.values.flatMap { $0.codes.map(\.type) }.filter { $0 != 0x1e }
                .dropFirst(isLevel ? 1 : 0)
            XCTAssertEqual(Array(codes), claimed, "\(own) \(other) \(isLevel)")
            XCTAssertEqual(
                [0x1c, 0x1e].map { resolver.claims.isBeside($0, line) },
                [claimed.isEmpty && other.overlaps(own), false],
                "\(own) \(other) \(isLevel)"
            )
        }
    }
}
