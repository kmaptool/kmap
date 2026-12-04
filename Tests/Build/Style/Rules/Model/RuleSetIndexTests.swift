import XCTest

@testable import kmap

/// A dropped rule fails in silence: the style editor would offer a type on bad information.
final class RuleSetIndexTests: XCTestCase {
    private func index(
        points: String = "",
        lines: String = "",
        polygons: String = "",
        includes: [String: String] = [:],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> RuleSetIndex {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ruleset-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }

        for (name, text) in [("points", points), ("lines", lines), ("polygons", polygons)]
        where !text.isEmpty {
            try FileTools.write(text, to: dir.appendingPathComponent(name))
        }
        for (name, text) in includes {
            let url = dir.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try FileTools.write(text, to: url)
        }
        let result = RuleSetIndex.read(styleDirectory: dir)
        return try XCTUnwrap(result, "nothing parsed", file: file, line: line)
    }

    func testARuleWrittenOnOneLineIsFiledUnderTheCodeItEmits() throws {
        let index = try index(points: "amenity=bank [0x2f06 resolution 24]\n")
        let meaning = try XCTUnwrap(index.meaning(.point, 0x2f06))
        XCTAssertEqual(meaning.tags, ["amenity=bank"])
    }

    /// As the restaurant block of mkgmap.
    func testAConditionOnTheLineAboveItsTypeIsStillItsCondition() throws {
        let index = try index(
            points: """
                amenity=restaurant & cuisine!=*
                    [0x2a00 resolution 22]
                cuisine=chinese | cuisine=vietnamese
                    [0x2a04 resolution 22]
                """
        )
        XCTAssertEqual(index.meaning(.point, 0x2a00)?.tags, ["amenity=restaurant"])
        XCTAssertEqual(
            index.meaning(.point, 0x2a04)?.tags,
            ["cuisine=chinese", "cuisine=vietnamese"]
        )
    }

    func testAnActionBlockDoesNotBecomeTheCondition() throws {
        let index = try index(
            points: """
                amenity=cafe & internet_access=*
                    {name 'Internet(${internet_access})'} [0x2f12 resolution 22 continue]
                """
        )
        XCTAssertEqual(index.meaning(.point, 0x2f12)?.tags, ["amenity=cafe"])
    }

    /// As the contours are written.
    func testAnActionBlockBetweenAConditionAndItsTypeDoesNotEraseTheCondition() throws {
        let index = try index(
            lines: """
                contour=elevation & contour_ext=elevation_minor
                \t{ name '${ele|conv:m=>ft}'; }
                \t[0x20 resolution 23]
                """
        )
        XCTAssertEqual(
            index.meaning(.line, 0x20)?.tags,
            ["contour=elevation", "contour_ext=elevation_minor"]
        )
    }

    func testAConditionBrokenAcrossLinesIsJoinedRatherThanTruncated() throws {
        let index = try index(
            points: """
                shop=bakery |
                shop=organic [0x2e02 resolution 24]
                """
        )
        XCTAssertEqual(index.meaning(.point, 0x2e02)?.tags, ["shop=bakery", "shop=organic"])
    }

    func testEveryLineOfALongConditionIsKept() throws {
        let index = try index(points: "shop=a |\n    shop=b |\n    shop=c\n    {name 'x'} [0x2e02 resolution 24]")
        XCTAssertEqual(index.meaning(.point, 0x2e02)?.tags, ["shop=a", "shop=b", "shop=c"])
    }

    func testTheFinalizerSectionEmitsNothing() throws {
        let index = try index(
            points: """
                amenity=bank [0x2f06 resolution 24]
                <finalize>
                name=* {name '${name}'} [0x9999 resolution 24]
                """
        )
        XCTAssertNotNil(index.meaning(.point, 0x2f06))
        XCTAssertNil(
            index.meaning(.point, 0x9999),
            "the finalizer runs on elements that already matched and emits no types"
        )
    }

    func testACommentedOutRuleIsNotARule() throws {
        let index = try index(
            points: """
                # amenity=bank [0x2f06 resolution 24]
                amenity=atm [0x2f07 resolution 24]
                """
        )
        XCTAssertNil(index.meaning(.point, 0x2f06))
        XCTAssertNotNil(index.meaning(.point, 0x2f07))
    }

    func testATrailingCommentIsNotPartOfTheCondition() throws {
        let index = try index(
            points:
                "amenity=bank [0x2f06 resolution 24]  # kmap: same key as atm\n"
        )
        XCTAssertEqual(index.meaning(.point, 0x2f06)?.conditions, ["amenity=bank"])
    }

    /// As the contours come.
    func testAnIncludedFileContributesItsTypes() throws {
        let index = try index(
            lines: "include 'inc/contour_lines';\nhighway=path [0x16 resolution 22]\n",
            includes: [
                "inc/contour_lines":
                    "contour=elevation & contour_ext=elevation_minor [0x20 resolution 24]\n"
            ]
        )
        XCTAssertNotNil(index.meaning(.line, 0x16))
        XCTAssertNotNil(index.meaning(.line, 0x20), "contour types come in through the include")
    }

    func testOneCodeCarriesEveryTagThatReachesIt() throws {
        let index = try index(
            points: """
                shop=convenience [0x2e02 resolution 24]
                shop=bakery [0x2e02 resolution 24]
                amenity=supermarket [0x2e02 resolution 24]
                """
        )
        let meaning = try XCTUnwrap(index.meaning(.point, 0x2e02))
        XCTAssertEqual(meaning.tags, ["shop=convenience", "shop=bakery", "amenity=supermarket"])
        XCTAssertEqual(meaning.conditions.count, 3)
    }

    func testARuleKeepsTheExactTextItHasInTheFile() throws {
        let text = "amenity=bank [0x2f06 resolution 24]\n"
        let index = try index(points: text)
        let rule = try XCTUnwrap(index.meaning(.point, 0x2f06)?.rules.first)
        XCTAssertEqual(rule.raw, "amenity=bank [0x2f06 resolution 24]")
        XCTAssertTrue(text.contains(rule.raw))
        XCTAssertEqual(rule.tail, "resolution 24")
    }

    func testATwoLineRuleKeepsBothOfItsLines() throws {
        let text = "cuisine=chinese | cuisine=vietnamese\n    [0x2a04 resolution 22]\n"
        let index = try index(points: text)
        let rule = try XCTUnwrap(index.meaning(.point, 0x2a04)?.rules.first)
        XCTAssertEqual(
            rule.raw,
            "cuisine=chinese | cuisine=vietnamese\n    [0x2a04 resolution 22]"
        )
        XCTAssertTrue(text.contains(rule.raw))
    }

    func testAThreeLineRuleKeepsItsActionBlockInTheMiddle() throws {
        let text =
            "contour=elevation & contour_ext=elevation_minor\n"
            + "\t{ name '${ele|conv:m=>ft}'; }\n\t[0x20 resolution 23]\n"
        let index = try index(lines: text)
        let rule = try XCTUnwrap(index.meaning(.line, 0x20)?.rules.first)
        XCTAssertEqual(rule.raw.components(separatedBy: "\n").count, 3)
        XCTAssertTrue(text.contains(rule.raw))
        XCTAssertTrue(rule.raw.contains("conv:m=>ft"), "the action block is part of the rule")
    }

    /// It has the zoom.
    func testTheTailAfterTheCodeIsKept() throws {
        let index = try index(
            points:
                "amenity=atm [0x2f06 resolution 24 continue with_actions]\n"
        )
        XCTAssertEqual(
            index.meaning(.point, 0x2f06)?.rules.first?.tail,
            "resolution 24 continue with_actions"
        )
    }

    func testACodeIsWrittenTheWayTheRuleFilesWriteIt() {
        XCTAssertEqual(TypeMeaning.hex(0x16), "0x16")
        XCTAssertEqual(TypeMeaning.hex(0x2f06), "0x2f06")
    }

    func testTheMaterializedStyleParsesIntoTheTypesTheMapActuallyUses() throws {
        let dir = try RealBaseStyle.preparedDirectory()
        let index = try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))

        XCTAssertGreaterThan(index.codes(.point).count, 100)
        XCTAssertGreaterThan(index.codes(.line).count, 30)
        XCTAssertGreaterThan(index.codes(.polygon).count, 40)

        XCTAssertEqual(index.meaning(.point, 0x2a00)?.tags.first, "amenity=restaurant")
        XCTAssertTrue(
            index.meaning(.line, 0x20)?.tags.isEmpty == false,
            "contour lines must come through the include"
        )

        for meaning in index.byKind.values.flatMap(\.values) {
            XCTAssertFalse(
                meaning.conditions.isEmpty,
                "\(meaning.kind) \(TypeMeaning.hex(meaning.code)) has no rule text"
            )
        }
    }

    func testEveryRuleSpanIsFoundExactlyOnceInItsOwnFile() throws {
        let dir = try RealBaseStyle.preparedDirectory()
        let index = try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))

        for kind in MapElementKind.allCases {
            let url = dir.appendingPathComponent(kind.ruleFile)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }

            for meaning in index.byKind[kind, default: [:]].values {
                for rule in meaning.rules {
                    // Contours are in an include.
                    guard text.contains(rule.condition) else { continue }
                    let found = RuleText.occurrences(of: rule.raw, in: text)
                    XCTAssertGreaterThan(
                        found,
                        0,
                        "\(kind) \(TypeMeaning.hex(meaning.code)): span not found in "
                            + kind.ruleFile
                    )
                    // A reassignment refuses a rule that is there twice.
                    if found > 1 {
                        XCTAssertTrue(
                            rule.raw.contains("nature_reserve"),
                            "\(kind) \(TypeMeaning.hex(meaning.code)): unexpected duplicate — "
                                + truncate(rule.raw, to: 70)
                        )
                    }
                }
            }
        }
    }
}
