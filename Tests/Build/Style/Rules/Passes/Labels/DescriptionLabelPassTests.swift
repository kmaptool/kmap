import XCTest

@testable import kmap

final class DescriptionLabelPassTests: RuleTestCase {
    private let stock = "a=b [0x01]\n<finalize>\nname=* { name '${name}' }\n"

    /// Set first, it would keep out the height of a summit.
    func testALabelIsAddedToOnceItIsMade() throws {
        for file in RuleFiles.drawing {
            let text = try run(DescriptionLabelPass(cyrillic: true), on: stock, in: file)
            XCTAssertTrue(text.hasPrefix(stock), file)
            XCTAssertTrue(
                text.contains("set mkgmap:label:1='${mkgmap:label:1} (${description:ru})'; set kmap:described=yes")
            )
            XCTAssertTrue(
                text.dropFirst(stock.count).components(separatedBy: "\n").filter { $0.contains("{ set") }
                    .allSatisfy { $0.hasPrefix("mkgmap:label:1=* & kmap:described!=yes & ") }
            )
            XCTAssertEqual(text.contains("natural!=peak & natural!=volcano & natural!=saddle"), file == "points")
            XCTAssertEqual(text.contains("& highway!=* & description"), file == "lines")
        }
    }

    func testAFileWithoutFinalizeGetsOne() throws {
        let text = try run(DescriptionLabelPass(cyrillic: false), on: "a=b [0x01]", in: "points")
        XCTAssertTrue(text.hasPrefix("a=b [0x01]\n<finalize>\n"))
    }

    func testAViewpointIsNotDescribedTwice() throws {
        let text = try run(
            DescriptionLabelPass(cyrillic: false),
            on: "tourism=viewpoint {name '${name} - ${description}' | '${name}'} [0x2c04]",
            in: "points"
        )
        XCTAssertTrue(text.hasPrefix("tourism=viewpoint {name '${name}'} [0x2c04]\n"), text)
    }
}
