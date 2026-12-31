import XCTest

@testable import kmap

/// A reassignment replaces an exact line. One that differs is not found, and one present twice
/// moves in both places.
final class RuleReassignmentsTests: XCTestCase {
    private var store: URL!

    override func setUpWithError() throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("reassign-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        store = folder.appendingPathComponent("reassignments.txt")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    }

    private func move(
        _ raw: String,
        from: Int,
        to: Int,
        file: String = "points",
        note: String = ""
    ) -> RuleReassignment {
        RuleReassignment(file: file, raw: raw, fromCode: from, toCode: to, note: note)
    }

    func testASingleLineRuleIsRecordedAsItStandsAndWithItsNewType() throws {
        try RuleReassignments.add(
            move(
                "shop=car_wrecker [0x2f0a resolution 24]",
                from: 0x2f0a,
                to: 0x2f03,
                note: "same spanner as car_repair"
            ),
            to: store
        )

        let entry = try XCTUnwrap(RuleReassignments.entries(in: store).first)
        XCTAssertEqual(entry.file, "points")
        XCTAssertEqual(entry.old, ["shop=car_wrecker [0x2f0a resolution 24]"])
        XCTAssertEqual(
            entry.new,
            [
                "shop=car_wrecker [0x2f03 resolution 24]"
                    + "  # kmap: same spanner as car_repair"
            ]
        )
    }

    func testWhatFollowsTheTypeInsideTheBracketsIsCarriedAcross() throws {
        try RuleReassignments.add(
            move("amenity=atm [0x2f06 resolution 24 continue]", from: 0x2f06, to: 0x2f01),
            to: store
        )
        XCTAssertEqual(
            RuleReassignments.entries(in: store).first?.new,
            ["amenity=atm [0x2f01 resolution 24 continue]"]
        )
    }

    /// The line of the type is not unique on its own.
    func testATwoLineRuleIsRecordedWithBothOfItsLines() throws {
        let raw = "cuisine=chinese | cuisine=vietnamese\n    [0x2a04 resolution 22]"
        try RuleReassignments.add(move(raw, from: 0x2a04, to: 0x2a02), to: store)

        let entry = try XCTUnwrap(RuleReassignments.entries(in: store).first)
        XCTAssertEqual(
            entry.old,
            [
                "cuisine=chinese | cuisine=vietnamese",
                "    [0x2a04 resolution 22]"
            ]
        )
        XCTAssertEqual(
            entry.new,
            [
                "cuisine=chinese | cuisine=vietnamese",
                "    [0x2a02 resolution 22]"
            ]
        )
        // The indentation is part of the match.
        XCTAssertTrue(entry.new[1].hasPrefix("    "))
    }

    func testOnlyTheTypeIsSwappedAndNotSomethingThatLooksLikeIt() throws {
        try RuleReassignments.add(
            move(
                "highway=path [0x16 resolution 22]",
                from: 0x16,
                to: 0x17,
                file: "lines"
            ),
            to: store
        )
        XCTAssertEqual(
            RuleReassignments.entries(in: store).first?.new,
            ["highway=path [0x17 resolution 22]"]
        )
    }

    func testAnExtendedTypeKeepsItsWidth() throws {
        try RuleReassignments.add(
            move(
                "highway=track [0x10801 resolution 22]",
                from: 0x10801,
                to: 0x10802,
                file: "lines"
            ),
            to: store
        )
        XCTAssertEqual(
            RuleReassignments.entries(in: store).first?.new,
            ["highway=track [0x10802 resolution 22]"]
        )
    }

    func testTheFileIsInTheSameFormKmapAppliesItsOwnSubstitutionsFrom() throws {
        try RuleReassignments.add(
            move(
                "amenity=bank [0x2f06 resolution 24]",
                from: 0x2f06,
                to: 0x2f01
            ),
            to: store
        )
        let text = RuleReassignments.text(in: store)
        XCTAssertTrue(text.contains("@@ points"), text)
        XCTAssertTrue(text.contains("- amenity=bank [0x2f06 resolution 24]"), text)
        XCTAssertTrue(text.contains("+ amenity=bank [0x2f01 resolution 24]"), text)
        XCTAssertTrue(text.hasPrefix("#"), "it opens with an explanation of itself")
    }

    func testSeveralReassignmentsAccumulate() throws {
        try RuleReassignments.add(move("a=1 [0x01 resolution 24]", from: 1, to: 2), to: store)
        try RuleReassignments.add(move("b=2 [0x03 resolution 24]", from: 3, to: 4), to: store)
        XCTAssertEqual(RuleReassignments.entries(in: store).count, 2)
    }

    /// The second would find nothing.
    func testTheSameRuleCannotBeMovedTwice() throws {
        let rule = move("a=1 [0x01 resolution 24]", from: 1, to: 2)
        try RuleReassignments.add(rule, to: store)
        XCTAssertThrowsError(try RuleReassignments.add(rule, to: store))
        XCTAssertEqual(RuleReassignments.entries(in: store).count, 1)
    }

    func testRemovingOnePutsThatRuleBackAndLeavesTheOthers() throws {
        try RuleReassignments.add(move("a=1 [0x01 resolution 24]", from: 1, to: 2), to: store)
        try RuleReassignments.add(move("b=2 [0x03 resolution 24]", from: 3, to: 4), to: store)

        let first = try XCTUnwrap(RuleReassignments.entries(in: store).first)
        try RuleReassignments.remove(first, from: store)

        let left = RuleReassignments.entries(in: store)
        XCTAssertEqual(left.count, 1)
        XCTAssertEqual(left.first?.old, ["b=2 [0x03 resolution 24]"])
        XCTAssertFalse(
            RuleReassignments.text(in: store).contains("a=1"),
            "nothing of the removed block may be left behind"
        )
    }

    func testRemovingATwoLineBlockTakesBothOfItsLines() throws {
        let raw = "cuisine=chinese\n    [0x2a04 resolution 22]"
        try RuleReassignments.add(move(raw, from: 0x2a04, to: 0x2a02), to: store)
        try RuleReassignments.remove(
            try XCTUnwrap(RuleReassignments.entries(in: store).first),
            from: store
        )
        XCTAssertTrue(RuleReassignments.entries(in: store).isEmpty)
        XCTAssertFalse(RuleReassignments.text(in: store).contains("0x2a04"))
    }

    func testAnEmptyStoreIsEmptyRatherThanAnError() {
        XCTAssertTrue(RuleReassignments.entries(in: store).isEmpty)
        XCTAssertEqual(RuleReassignments.entries(in: store), [])
        XCTAssertEqual(RuleReassignments.text(in: store), "")
    }

    /// Nil where the exact rule was not found.
    private func applied(to text: String) throws -> String? {
        let files = RuleFiles(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("applied-\(UUID().uuidString)")
        )
        try FileManager.default.createDirectory(at: files.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: files.directory) }
        try files.write(text, to: "points")
        let outcome = try SubstitutionApply(RuleReassignments.text(in: store)).apply(to: files)
        return outcome.applied == 1 && outcome.missed.isEmpty ? files.text("points") : nil
    }

    func testTheRecordedTextIsFoundInTheRuleFileAndSwapsOnlyThatRule() throws {
        let points = """
            amenity=atm [0x2f06 resolution 24 continue]
            amenity=bank [0x2f06 resolution 24]
            amenity=pharmacy [0x2e0d resolution 24]
            """
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("rules-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try points.write(
            to: dir.appendingPathComponent("points"),
            atomically: true,
            encoding: .utf8
        )

        let index = try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))
        let bank = try XCTUnwrap(
            index.meaning(.point, 0x2f06)?.rules
                .first { $0.condition == "amenity=bank" }
        )

        try RuleReassignments.add(
            move(bank.raw, from: 0x2f06, to: 0x2f01, note: "banks apart from cash machines"),
            to: store
        )

        let after = try XCTUnwrap(try applied(to: points), "the recorded text was not found")
        XCTAssertTrue(after.contains("amenity=bank [0x2f01 resolution 24]"), after)
        XCTAssertTrue(
            after.contains("amenity=atm [0x2f06 resolution 24 continue]"),
            "the other rule on the same code must be left where it was"
        )
        XCTAssertTrue(after.contains("amenity=pharmacy [0x2e0d resolution 24]"))
        XCTAssertEqual(
            after.components(separatedBy: "\n").count,
            points.components(separatedBy: "\n").count
        )
    }

    func testATwoLineRuleIsSwappedWholeWithoutDisturbingItsNeighbours() throws {
        let points = """
            amenity=restaurant & cuisine!=*
                [0x2a00 resolution 22]
            cuisine=chinese | cuisine=vietnamese
                [0x2a04 resolution 22]
            """
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("rules-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try points.write(
            to: dir.appendingPathComponent("points"),
            atomically: true,
            encoding: .utf8
        )

        let index = try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))
        let chinese = try XCTUnwrap(index.meaning(.point, 0x2a04)?.rules.first)
        try RuleReassignments.add(move(chinese.raw, from: 0x2a04, to: 0x2a02), to: store)

        let after = try XCTUnwrap(try applied(to: points))
        XCTAssertTrue(after.contains("cuisine=chinese | cuisine=vietnamese\n    [0x2a02"), after)
        XCTAssertTrue(
            after.contains("amenity=restaurant & cuisine!=*\n    [0x2a00 resolution 22]"),
            "the restaurant rule above it must be untouched"
        )
    }

    func testAReassignmentBuiltFromTheRealRuleSetMatchesTheRealFile() throws {
        let dir = try RealBaseStyle.preparedDirectory()
        let points = dir.appendingPathComponent("points")

        let text = try String(contentsOf: points, encoding: .utf8)
        let index = try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))
        let bank = try XCTUnwrap(
            index.meaning(.point, 0x2f06)?.rules
                .first { $0.condition.contains("amenity=bank") }
        )

        try RuleReassignments.add(move(bank.raw, from: 0x2f06, to: 0x2f01), to: store)
        let entry = try XCTUnwrap(RuleReassignments.entries(in: store).first)

        XCTAssertEqual(
            RuleText.occurrences(
                of: entry.old.joined(separator: "\n"),
                in: text
            ),
            1
        )
        let after = try XCTUnwrap(try applied(to: text))
        XCTAssertNotEqual(after, text)
        XCTAssertEqual(
            after.components(separatedBy: "\n").count,
            text.components(separatedBy: "\n").count,
            "a reassignment adds and removes no lines"
        )
    }

    func testTheFingerprintChangesWithTheContents() throws {
        XCTAssertEqual(RuleReassignments.fingerprint(in: store), "")

        try RuleReassignments.add(move("a=1 [0x01 resolution 24]", from: 1, to: 2), to: store)
        let one = RuleReassignments.fingerprint(in: store)
        XCTAssertFalse(one.isEmpty)

        try RuleReassignments.add(move("b=2 [0x03 resolution 24]", from: 3, to: 4), to: store)
        XCTAssertNotEqual(RuleReassignments.fingerprint(in: store), one)
    }

    func testTheFingerprintIsTheSameForTheSameContents() throws {
        try RuleReassignments.add(move("a=1 [0x01 resolution 24]", from: 1, to: 2), to: store)
        let before = RuleReassignments.fingerprint(in: store)
        XCTAssertEqual(RuleReassignments.fingerprint(in: store), before)
    }

    func testMovingToADifferentTypeGivesADifferentFingerprint() throws {
        try RuleReassignments.add(move("a=1 [0x01 resolution 24]", from: 1, to: 2), to: store)
        let toTwo = RuleReassignments.fingerprint(in: store)

        try FileManager.default.removeItem(at: store)
        try RuleReassignments.add(move("a=1 [0x01 resolution 24]", from: 1, to: 3), to: store)
        XCTAssertNotEqual(RuleReassignments.fingerprint(in: store), toTwo)
    }

    func testUndoingOneLeavesTheCommentsWritten() throws {
        try RuleReassignments.add(move("shop=car_wrecker [0x2f0a resolution 24]", from: 0x2f0a, to: 0x2f03), to: store)
        try RuleReassignments.add(move("shop=bicycle [0x2f13 resolution 24]", from: 0x2f13, to: 0x2f03), to: store)
        var text = try String(contentsOf: store, encoding: .utf8)
        text += "# my own note, kept\n"
        try FileTools.write(text, to: store)

        let first = try XCTUnwrap(RuleReassignments.entries(in: store).first)
        try RuleReassignments.remove(first, from: store)
        let after = try String(contentsOf: store, encoding: .utf8)
        XCTAssertTrue(after.contains("# my own note, kept"))
        XCTAssertFalse(after.contains("car_wrecker"))
        XCTAssertEqual(RuleReassignments.entries(in: store).map(\.old), [["shop=bicycle [0x2f13 resolution 24]"]])
    }

    func testUndoingOneOfABlocksEntriesLeavesTheOthers() throws {
        let text =
            "# my reassignments"
            + "\n@@ points\n- shop=car [0x2f07 resolution 24]\n+ shop=car [0x2f03 resolution 24]\n"
            + "- shop=bicycle [0x2f13 resolution 24]\n+ shop=bicycle [0x2f03 resolution 24]\n"
        try FileTools.write(text, to: store)
        let entries = RuleReassignments.entries(in: store)
        XCTAssertEqual(entries.count, 2)

        try RuleReassignments.remove(entries[1], from: store)
        XCTAssertEqual(RuleReassignments.entries(in: store), [entries[0]])
        try FileTools.write(text, to: store)
        try RuleReassignments.remove(entries[0], from: store)
        XCTAssertEqual(RuleReassignments.entries(in: store), [entries[1]])
    }

    func testUndoingTheLastOneLeavesTheCommentsWritten() throws {
        try RuleReassignments.add(move("shop=bicycle [0x2f13 resolution 24]", from: 0x2f13, to: 0x2f03), to: store)
        try FileTools.write(RuleReassignments.text(in: store) + "# my own note, kept\n", to: store)

        try RuleReassignments.remove(try XCTUnwrap(RuleReassignments.entries(in: store).first), from: store)

        XCTAssertTrue(RuleReassignments.entries(in: store).isEmpty)
        XCTAssertEqual(RuleReassignments.fingerprint(in: store), "")
        XCTAssertTrue(RuleReassignments.text(in: store).contains("# my own note, kept"))
    }

    func testWindowsLineEndsStayWindowsLineEnds() throws {
        try FileTools.write(
            "# mine\r\n@@ points\r\n- a=1 [0x01 resolution 24]\r\n+ a=1 [0x02 resolution 24]\r\n",
            to: store
        )
        try RuleReassignments.add(move("b=2 [0x03 resolution 24]", from: 3, to: 4), to: store)
        XCTAssertEqual(RuleReassignments.entries(in: store).count, 2)
        func assertWindowsLineEnds() throws {
            let text = String(decoding: try Data(contentsOf: store), as: UTF8.self)
            XCTAssertFalse(text.replacingOccurrences(of: "\r\n", with: "").contains("\n"), "no bare line end")
            XCTAssertTrue(text.hasSuffix("\r\n"))
        }
        try assertWindowsLineEnds()
        try RuleReassignments.remove(try XCTUnwrap(RuleReassignments.entries(in: store).first), from: store)
        try assertWindowsLineEnds()
        XCTAssertEqual(RuleReassignments.entries(in: store).map(\.old), [["b=2 [0x03 resolution 24]"]])
    }

    func testAFileThatIsNotUTF8IsLeftAsItIs() throws {
        let bytes: [UInt8] = Array("# mine\n@@ points\n- a=\"".utf8) + [0xE9] + Array("\" [0x01 resolution 24]\n".utf8)
        try Data(bytes).write(to: store)
        XCTAssertThrowsError(try RuleReassignments.add(move("b=2 [0x03 resolution 24]", from: 3, to: 4), to: store))
        XCTAssertEqual([UInt8](try Data(contentsOf: store)), bytes)
    }

    func testALineOfAnotherRuleFileIsAnotherRule() throws {
        for file in ["points", "polygons"] {
            try RuleReassignments.add(
                move("leisure=park [0x17 resolution 20]", from: 0x17, to: 0x18, file: file),
                to: store
            )
        }
        XCTAssertEqual(RuleReassignments.entries(in: store).map(\.file), ["points", "polygons"])
    }

    /// As 2 kmaps may.
    func testRulesMovedAtOnceAreAllKept() throws {
        let store = try XCTUnwrap(store)
        let rules = (0..<12).map { move("shop=s\($0) [0x2f0a resolution 24]", from: 0x2f0a, to: 0x2f03) }
        DispatchQueue.concurrentPerform(iterations: rules.count) { number in
            do { try RuleReassignments.add(rules[number], to: store) } catch { XCTFail("\(error)") }
        }
        XCTAssertEqual(RuleReassignments.entries(in: store).count, rules.count)
    }

    func testRulesTakenOutAtOnceAreAllGone() throws {
        let store = try XCTUnwrap(store)
        for number in 0..<12 {
            try RuleReassignments.add(
                move("shop=s\(number) [0x2f0a resolution 24]", from: 0x2f0a, to: 0x2f03),
                to: store
            )
        }
        let entries = RuleReassignments.entries(in: store)
        DispatchQueue.concurrentPerform(iterations: entries.count - 1) { number in
            do { try RuleReassignments.remove(entries[number], from: store) } catch { XCTFail("\(error)") }
        }
        XCTAssertEqual(RuleReassignments.entries(in: store), [entries[entries.count - 1]])
    }
}
