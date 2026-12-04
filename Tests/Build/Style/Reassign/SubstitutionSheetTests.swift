import XCTest

@testable import kmap

final class SubstitutionSheetTests: XCTestCase {
    private let sheet = """
        # prose before anything
        @@ points
        - sport=airport [0x2d0b resolution 24]

        # a bare deletion, then prose, then the next entry
        - amenity=prison [0x3007 resolution 24]
        + amenity=prison [0x661a resolution 24]
        - two=lines [0x10 resolution 24]
        -     [0x11 resolution 22]
        + two=lines [0x12 resolution 24]
        @@ lines
        - highway=path [0x16 resolution 22]
        + highway=path [0x16 resolution 23]
        + highway=path [0x10016 resolution 23 continue]
        """

    func testASheetSavedWithWindowsLineEndingsLosesNothing() {
        // As an editor on Windows saves it.
        let crlf = sheet.replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertEqual(SubstitutionSheet.parse(crlf), SubstitutionSheet.parse(sheet))
        XCTAssertEqual(SubstitutionSheet.parse(crlf).count, 4)
    }

    func testEveryShapeASheetCanTakeReadsAsItsOwnEntry() {
        let entries = SubstitutionSheet.parse(sheet)
        XCTAssertEqual(entries.map(\.file), ["points", "points", "points", "lines"])
        XCTAssertEqual(entries[0].old, ["sport=airport [0x2d0b resolution 24]"])
        XCTAssertEqual(entries[0].new, [], "a - with no + deletes the rule")
        XCTAssertEqual(
            entries[1].old,
            ["amenity=prison [0x3007 resolution 24]"],
            "prose between entries keeps them apart"
        )
        XCTAssertEqual(entries[2].old.count, 2, "adjacent - lines are one two-line anchor")
        XCTAssertEqual(entries[3].new.count, 2, "one - may become several +")
    }

    func testTheListingIsTheApplication() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kmap-sheet-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("reassignments.txt")
        try FileTools.write(sheet, to: file)
        XCTAssertEqual(RuleReassignments.entries(in: file), SubstitutionSheet.parse(sheet))

        try FileTools.write(
            "sport=airport [0x2d0b resolution 24]\namenity=prison [0x3007 resolution 24]\n",
            to: dir.appendingPathComponent("points")
        )
        try FileTools.write("highway=path [0x16 resolution 22]\n", to: dir.appendingPathComponent("lines"))
        let result = try SubstitutionApply(sheet).apply(to: RuleFiles(directory: dir))
        XCTAssertEqual(result.applied, 3)
        XCTAssertEqual(result.missed.count, 1, "the two-line rule is not in this points file")
    }

    func testLinesBeforeAnyFileHeaderAreAnEntryOfNoFile() {
        let stray = "- orphan [0x10 resolution 24]\n+ orphan [0x11 resolution 24]\n@@ points\n- a=b [0x10]\n"
        let entries = SubstitutionSheet.parse(stray)
        XCTAssertEqual(entries.map(\.file), ["", "points"])
        // The applier reports them.
        XCTAssertTrue(entries.contains { $0.file.isEmpty })
    }

    func testAnEntryIsFoundWithItsHeaderAndItsOwnLines() {
        let lines = ["- x", "@@ points", "# a note", "- a", "- b", "+ c", "", "- d", "@@ lines", "- e", "+ f", "+ g"]
        let found = SubstitutionSheet.located(in: lines)
        XCTAssertEqual(found.map(\.entry), SubstitutionSheet.parse(lines.joined(separator: "\n")))
        XCTAssertEqual(found.map(\.header), [nil, 1, 1, 8])
        XCTAssertEqual(found.map(\.lines), [[0], [3, 4, 5], [7], [9, 10, 11]])
        XCTAssertEqual(found.map(\.entry.old), [["x"], ["a", "b"], ["d"], ["e"]])
        XCTAssertEqual(found.map(\.entry.new), [[], ["c"], [], ["f", "g"]])
    }
}
