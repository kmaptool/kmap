import XCTest

@testable import kmap

final class TypSourceTests: XCTestCase {
    /// A polygon outside `[_drawOrder]` is not drawn.
    func testAPolygonMissingFromTheDrawOrderIsReported() {
        let source = TypSource.parse(
            """
            [_drawOrder]
            Type=0x016,2
            [end]
            [_polygon]
            Type=0x16
            Xpm="0 0 1 0"
            "a c #A0D070"
            [end]
            [_polygon]
            Type=0x50
            Xpm="0 0 1 0"
            "a c #204020"
            [end]
            """
        )
        XCTAssertEqual(source.drawOrder.map(\.code), [0x16])
        XCTAssertEqual(source.polygonsMissingFromDrawOrder, [0x50])
    }

    func testBrokenSourceParsesToSomethingRatherThanFalling() {
        let bad = [
            "",
            "[_point]",
            "[_point]\nType=0x2a00\n",  // no [end]
            "[_point]\nType=not a number\n[end]",
            "[_point]\nType=0x2a00\nXpm=\"999999 999999 99 9\"\n[end]",  // sizes that are not sizes
            "[_point]\nType=0x2a00\nXpm=\"4 4 2 1\"\n\"! c #FF0000\"\n\"##\"\n[end]",  // short rows
            "[_polygon]\nType=0x01\nXpm=\"0 0 -1 -1\"\n[end]",
            "[_polygon]\nType=0x01\nXpm=\"4 -1 1 1\"\n\"! c #FF0000\"\n[end]",  // a negative height
            "[_point]\nType=0x2a00\nXpm=\"0 0 1 9223372036854775807\"\n\"a c #FF0000\"\n[end]",  // chars a pixel
            "[_line]\nType=0x01\nXpm=\"2 2 1 1\"\n\"! c none\"\n\"!!!!!!!!!!!!\"\n[end]",  // long rows
            String(repeating: "[_point]\n", count: 500)
        ]
        for text in bad {
            let source = TypSource.parse(text)
            XCTAssertEqual(source.text, text)
            for section in MapElementKind.allCases.flatMap({ source.sections($0) }) {
                _ = section.picture?.pixels()
                _ = section.colourSlots
                _ = section.patternIsBlank
            }
        }
    }
}
