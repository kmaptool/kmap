import XCTest

@testable import kmap

final class TypElementTests: XCTestCase {
    /// mkgmap reads a type above 0xff as a type and a subtype, so the zeros at the end of an
    /// extended type stay.
    func testHowATypeAndSubtypeCombineIntoTheWrittenCode() {
        func code(_ kind: MapElementKind, _ type: Int, _ subtype: Int) -> Int {
            TypElement(
                kind: kind,
                type: type,
                subtype: subtype,
                colours: [],
                bitmap: nil,
                bitmapHeight: 0,
                dayImage: nil,
                nightImage: nil,
                labels: [],
                fontStyle: nil,
                dayLabelColour: nil,
                nightLabelColour: nil,
                lineWidth: nil,
                borderWidth: nil,
                usesOrientation: false,
                exact: true
            ).code
        }
        XCTAssertEqual(code(.polygon, 0x16, 0), 0x16, "a plain type stays as it is")
        XCTAssertEqual(code(.point, 0x2a, 0), 0x2a00, "a point always folds its subtype in")
        XCTAssertEqual(code(.line, 0x108, 1), 0x10801, "an extended type folds its subtype in")
        XCTAssertEqual(
            code(.polygon, 0x101, 0),
            0x10100,
            "an extended type with no subtype keeps its trailing zeros"
        )
    }
}
