import XCTest

@testable import kmap

final class TypElementDecoderTests: XCTestCase {
    private func decode(_ bytes: [UInt8], _ kind: MapElementKind, at offset: Int = 0, length: Int) -> TypElement? {
        TypElementDecoder(data: bytes, kind: kind, offset: offset, codePage: 1251).decode(length: length)
    }

    /// The bits of the scheme do not decide between 1 colour and 2.
    func testTheCountOfColoursIsThatOfTheLength() throws {
        let one = decode([6, 1, 2, 3], .polygon, length: 4), two = decode([0, 1, 2, 3, 4, 5, 6], .polygon, length: 7)
        XCTAssertEqual(one?.colours, ["#030201"])
        XCTAssertEqual(two?.colours, ["#030201", "#060504"])
        XCTAssertEqual([one?.exact, two?.exact], [true, true])
        // A width and no casing.
        let line = decode([6, 0, 1, 2, 3, 5], .line, length: 6)
        XCTAssertEqual(line?.colours, ["#030201", nil])
        XCTAssertEqual([line?.lineWidth, line?.borderWidth], [5, 0])
    }

    func testADrawingOfAnotherLengthIsInexact() throws {
        let bytes = CompiledTyp.bytes
        for (kind, offset, length) in [
            (MapElementKind.polygon, CompiledTyp.polygon, 24), (.line, CompiledTyp.cased, 23)
        ] {
            XCTAssertEqual(decode(bytes, kind, at: offset, length: length)?.exact, true)
            let other = try XCTUnwrap(decode(bytes, kind, at: offset, length: length + 1))
            XCTAssertFalse(other.exact)
            XCTAssertFalse(other.colours.isEmpty, "what was read stays")
        }
    }

    func testADrawingCutShortIsEmptyAndInexact() throws {
        let cut = Array(CompiledTyp.bytes.prefix(CompiledTyp.cased + 6))
        let line = try XCTUnwrap(decode(cut, .line, at: CompiledTyp.cased, length: 23))
        XCTAssertFalse(line.exact)
        XCTAssertTrue(line.colours.isEmpty)
        XCTAssertNil(decode(cut, .line, at: cut.count, length: 1))
        XCTAssertNil(decode(cut, .line, at: -1, length: 1))
    }
}
