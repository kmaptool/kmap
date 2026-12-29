import XCTest

@testable import kmap

final class DefaultRuleBookReaderTests: DeriveTestCase {
    func testARuleWithoutATellingTagIsKeptApart() throws {
        try FileTools.write(
            "junction=roundabout & highway=primary [0x10802 resolution 19]\nhighway=primary [0x03 resolution 19]\n"
                + "cuisine~'.*pizza.*'\n    [0x2a resolution 24]\n",
            to: folder.appendingPathComponent("lines")
        )
        let book = DefaultRuleBookReader.book(from: folder)
        XCTAssertEqual(book.unopened(.line).map(\.number), [0x10802, 0x2a])
        XCTAssertEqual(book.allLines(forKind: "lines").map(\.number), [0x03])
        XCTAssertEqual(book.unopened(.area).count, 0)
    }

    /// The sheet would hide them, as the source map has none.
    func testTheMarksOfKmapAreNoRulesOfTheStyle() throws {
        try FileTools.write(
            "kmap:ferrata_end=yes [0x660a resolution 22 continue]\nkmap:repair=* [0x660b resolution 22]\n"
                + "natural=peak [0x6616 resolution 22]\n",
            to: folder.appendingPathComponent("points")
        )
        let book = DefaultRuleBookReader.book(from: folder)
        XCTAssertEqual((book.allLines(forKind: "points") + book.unopened(.point)).map(\.number), [0x6616])
        // New rules go above it: any other rule may have to change itself.
        XCTAssertEqual(book.firstRuleLine(in: "points"), "kmap:ferrata_end=yes [0x660a resolution 22 continue]")
        XCTAssertTrue(book.alreadyEmits(0x660a, kind: .point))
    }
}
