import XCTest

@testable import kmap

final class RuleFilesTests: RuleTestCase {
    private let marker = "# --- kmap: test block"
    private var block: String { "\(marker) ---\ntest=yes [0x10 resolution 24]\n" }

    func testASplicedBlockGoesAheadOfFinalizeOrAtTheEnd() throws {
        try files.write("a=b [0x01]\n<finalize>\nname=* {}\n", to: "points")
        XCTAssertTrue(try files.insertBeforeFinalize(block, marked: marker, into: "points"))
        XCTAssertEqual(try read("points"), "a=b [0x01]\n\n" + block + "\n<finalize>\nname=* {}\n")
        try files.write("a=b [0x01]\n", to: "lines")
        XCTAssertTrue(try files.insertBeforeFinalize(block, marked: marker, into: "lines"))
        XCTAssertEqual(try read("lines"), "a=b [0x01]\n\n" + block)
    }

    func testAnAppendedBlockIsTheLastThingInTheFile() throws {
        try files.write("a=b [0x01]\n<finalize>\nname=* {}\n", to: "points")
        XCTAssertTrue(try files.append(block, marked: marker, to: "points"))
        XCTAssertEqual(try read("points"), "a=b [0x01]\n<finalize>\nname=* {}\n\n" + block)
        XCTAssertFalse(try files.append(block, marked: marker, to: "points"))
    }

    func testABlockAheadOfEveryValueIsSetApartFromTheRuleAbove() throws {
        let every = "# mop up\ntourism=* [0x21 resolution 24]\n"
        for (above, apart) in [("", ""), ("a=b [0x01]\n", "\n"), ("a=b [0x01]\n\n", "")] {
            try files.write(above + every, to: "polygons")
            XCTAssertTrue(try files.insert(block, marked: marker, aheadOfEvery: "tourism", into: "polygons"))
            XCTAssertEqual(try read("polygons"), above + apart + block + "\n" + every)
        }
        try files.write("a=b [0x01]\n<finalize>\n", to: "polygons")
        XCTAssertTrue(try files.insert(block, marked: marker, aheadOfEvery: "tourism", into: "polygons"))
        XCTAssertEqual(try read("polygons"), "a=b [0x01]\n\n" + block + "\n<finalize>\n")
    }

    func testAPrependedBlockIsTheFirstThingInTheFile() throws {
        try files.write("a=b [0x01]\n", to: "points")
        XCTAssertTrue(try files.prepend(block, marked: marker, to: "points"))
        XCTAssertEqual(try read("points"), block + "\na=b [0x01]\n")
    }

    func testAnInsertedBlockStartsTheLineOfItsAnchor() throws {
        for (above, anchor) in [("first=yes [0x01]\n", "  anchor=here [0x02]\n"), ("", "anchor=here [0x02]\n")] {
            try files.write(above + anchor + "last=yes [0x03]\n", to: "points")
            XCTAssertEqual(
                try files.insert(block, marked: marker, beforeLineWith: "anchor=here", into: "points"),
                .added
            )
            let apart = above.isEmpty ? "" : "\n"
            XCTAssertEqual(try read("points"), above + apart + block + "\n" + anchor + "last=yes [0x03]\n")
        }
    }

    func testAMissingAnchorWritesNothingAndSaysSo() throws {
        try files.write("first=yes [0x01]\n", to: "points")
        XCTAssertEqual(
            try files.insert(block, marked: marker, beforeLineWith: "nowhere", into: "points"),
            .missingAnchor
        )
        XCTAssertEqual(try read("points"), "first=yes [0x01]\n")
    }

    func testTheMarkerKeepsEveryPlacementFromRunningTwice() throws {
        try files.write("anchor=* [0x02]\n<finalize>\n", to: "points")
        XCTAssertTrue(try files.insertBeforeFinalize(block, marked: marker, into: "points"))
        let once = try read("points")
        XCTAssertFalse(try files.insertBeforeFinalize(block, marked: marker, into: "points"))
        XCTAssertFalse(try files.prepend(block, marked: marker, to: "points"))
        XCTAssertFalse(try files.insert(block, marked: marker, aheadOfEvery: "anchor", into: "points"))
        XCTAssertEqual(
            try files.insert(block, marked: marker, beforeLineWith: "anchor=", into: "points"),
            .leftAlone
        )
        XCTAssertEqual(try read("points"), once)
    }

    func testAStyleWithoutTheFileIsLeftAlone() throws {
        XCTAssertFalse(try files.insertBeforeFinalize(block, marked: marker, into: "lines"))
        XCTAssertEqual(try files.insert(block, marked: marker, beforeLineWith: "a", into: "lines"), .leftAlone)
        XCTAssertEqual(try files.replace([("a", "b")], in: "lines"), 0)
        XCTAssertFalse(FileTools.exists(files.url("lines")))
    }

    func testAChangeThatDeclinesLeavesTheFileUnwritten() throws {
        try files.write("a=b\n", to: "points")
        let written = try files.amend("points") { text in
            text = "scribbled"
            return false
        }
        XCTAssertFalse(written)
        XCTAssertEqual(try read("points"), "a=b\n")
    }

    func testReplacingCountsTheTextsFoundNotTheirCopies() throws {
        try files.write("a a b", to: "points")
        XCTAssertEqual(try files.replace([("a", "x"), ("b", "y"), ("c", "z")], in: "points"), 2)
        XCTAssertEqual(try read("points"), "x x y")
    }
}
