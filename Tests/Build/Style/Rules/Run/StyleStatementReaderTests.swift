import XCTest

@testable import kmap

final class StyleStatementReaderTests: PortTestCase {
    func testStatementsAreReadWithTheirActionsAndTypes() throws {
        let read = try statements(
            """
            # a=1 {set b=2} [0x01 resolution 24]
            a=1 & b!='x[1]{2}#3' {set c='${d|def:}}';  # a remark [0x05]
                name '${name}'} [0x10a0b resolution 18-23 continue]
            e=2
                {delete f}
            g=3 [0X2f resolution 24 continue with_actions]
            h=4 [0x03 resolution 24]
            """
        )
        XCTAssertEqual(read.map(\.condition), ["a=1 & b!='x[1]{2}#3'", "e=2", "g=3", "h=4"])
        XCTAssertEqual(read.map(\.code), [0x10a0b, nil, 0x2f, 3])
        XCTAssertEqual(read.map(\.actions.count), [1, 1, 0, 0])
        XCTAssertEqual(read.map(\.goesOn), [true, true, true, false])
        XCTAssertEqual(read.map(\.keepsActions), [false, true, true, false])
        XCTAssertEqual(read[0].tail, " resolution 18-23 continue")
    }

    func testAnIncludeStandsInItsPlaceAndTheEndIsNotRead() throws {
        let root = try folder(
            points: """
                a=1 [0x01 resolution 24]
                include 'lines';
                c=3 [0x03 resolution 24]
                <finalize>
                d=4 {set e=5}
                """
        )
        try "b=2 [0x02 resolution 24]\ninclude 'lines';\n"
            .write(to: root.appendingPathComponent("lines"), atomically: true, encoding: .utf8)
        let read = StyleStatementReader.statements(of: "points", in: root)
        XCTAssertEqual(read.first?.code, 1)
        XCTAssertEqual(read.dropFirst().first?.code, 2)
        XCTAssertEqual(read.last?.code, 3, "an include of itself ends")
    }

    func testAFileThatIsNotThereHasNone() throws {
        XCTAssertTrue(StyleStatementReader.statements(of: "points", in: try folder()).isEmpty)
    }

    func testABrokenFileEndsTheReading() throws {
        for text in ["]", "}", "a=1 {set b=2", "a=1 [0x01", "a=1 'b", "[0x01]", "a=${b"] {
            XCTAssertLessThan(try statements(text).count, 2, text)
        }
    }

    private func statements(_ text: String) throws -> [StyleStatement] {
        StyleStatementReader.statements(of: "points", in: try folder(points: text))
    }
}
