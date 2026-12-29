import XCTest

@testable import kmap

final class TypSourceHeaderTests: XCTestCase {
    private func element(
        _ kind: MapElementKind,
        type: Int,
        subtype: Int = 0,
        colours: [String?] = ["#A0D070"],
        bitmap: [[Int]]? = nil,
        bitmapHeight: Int = 0,
        dayImage: TypPointImage? = nil,
        nightImage: TypPointImage? = nil,
        labels: [(language: Int, text: String)] = [],
        fontStyle: String? = nil,
        dayLabelColour: String? = nil,
        lineWidth: Int? = nil,
        borderWidth: Int? = nil,
        usesOrientation: Bool = false,
        exact: Bool = true
    ) -> TypElement {
        TypElement(
            kind: kind,
            type: type,
            subtype: subtype,
            colours: colours,
            bitmap: bitmap,
            bitmapHeight: bitmapHeight,
            dayImage: dayImage,
            nightImage: nightImage,
            labels: labels,
            fontStyle: fontStyle,
            dayLabelColour: dayLabelColour,
            nightLabelColour: nil,
            lineWidth: lineWidth,
            borderWidth: borderWidth,
            usesOrientation: usesOrientation,
            exact: exact
        )
    }

    private func binary(
        _ elements: [TypElement],
        drawOrder: [(code: Int, level: Int)] = [],
        codePage: Int = 1252
    ) -> TypBinary {
        TypBinary(
            codePage: codePage,
            familyID: 6324,
            productID: 1,
            polygons: elements.filter { $0.kind == .polygon },
            lines: elements.filter { $0.kind == .line },
            points: elements.filter { $0.kind == .point },
            drawOrder: drawOrder
        )
    }

    private func roundTrip(_ typ: TypBinary) -> TypSource {
        TypSource.parse(TypDecompiler.source(typ))
    }

    func testTheIdentityBlockSurvives() {
        let source = roundTrip(binary([element(.polygon, type: 0x16)], codePage: 1251))
        XCTAssertEqual(source.familyID, 6324)
        XCTAssertEqual(source.productID, 1)
        XCTAssertEqual(source.codePage, 1251)
    }

    /// The receiver draws a missing type its own way.
    func testTheHeaderNamesWhatWasLeftOut() {
        let text = TypDecompiler.source(
            binary([
                element(.polygon, type: 0x16, colours: ["#A0D070"]),
                element(.line, type: 0x104, subtype: 5, colours: [], exact: false)
            ])
        )
        XCTAssertTrue(text.contains("1 element(s) had nothing readable"), text)
        XCTAssertTrue(text.contains("line 0x10405"), text)
    }

    func testTheHeaderSaysHowMuchOfTheFileWasUnderstood() {
        let clean = TypDecompiler.source(binary([element(.polygon, type: 0x16)]))
        XCTAssertTrue(clean.contains("Every one of the 1 elements"), clean)

        let partial = TypDecompiler.source(
            binary([
                element(.polygon, type: 0x16),
                element(.line, type: 0x104, subtype: 6, colours: ["#333333"], exact: false)
            ])
        )
        XCTAssertTrue(partial.contains("1 of 2 elements"), partial)
        XCTAssertTrue(partial.contains("NOT FULLY DECODED"))
    }

    func testTheOriginIsNamedInTheHeaderSoAnOldCopyStillSaysWhereItCameFrom() {
        let text = TypDecompiler.source(
            binary([element(.polygon, type: 0x16)]),
            origin: "STYLE.TYP"
        )
        XCTAssertTrue(text.contains("STYLE.TYP"), text)
    }

    /// 0 is mkgmap's default and no page. Without UTF-8 declared, mkgmap would look for a charset
    /// `cp0` and stop.
    func testCodePageZeroStillSaysUTF8() {
        XCTAssertFalse(TypEncoder.keepsBytes(codePage: 0))
        let text = TypDecompiler.source(binary([element(.polygon, type: 0x16)], codePage: 0))
        XCTAssertTrue(text.lowercased().contains("coding: utf-8"))
    }
}
