import XCTest

@testable import kmap

final class MapTypCodesTests: XCTestCase {
    func testEachKindKeepsItsOwnCodes() {
        let typ = TypBinary(
            codePage: 1252,
            familyID: 6324,
            productID: 1,
            polygons: [element(.polygon, type: 0x16), element(.polygon, type: 0x10f, subtype: 0x08)],
            lines: [element(.line, type: 0x16)],
            points: [element(.point, type: 0x2a, subtype: 0x03)],
            drawOrder: []
        )
        let codes = MapTypCodes.of(typ)
        XCTAssertEqual(codes[.area], [0x16, 0x10f08])
        XCTAssertEqual(codes[.line], [0x16])
        XCTAssertEqual(codes[.point], [0x2a03])
    }

    func testAMapWithNoTypPaintsNothing() {
        XCTAssertEqual(MapTypCodes.of(nil), [:])
    }

    private func element(_ kind: MapElementKind, type: Int, subtype: Int = 0) -> TypBinary.Element {
        TypBinary.Element(
            kind: kind,
            type: type,
            subtype: subtype,
            colours: ["#A0D070"],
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
        )
    }
}
