import XCTest

@testable import kmap

final class TypDecompilerTests: XCTestCase {
    /// The compiled TYPs of `LocalTestMaps`, which are not in the repository. Skipped without them.
    private func compiledTyps() throws -> [LocalTestMapTyp] {
        let listed = (LocalTestMaps.load()?.typ ?? []).filter {
            FileTools.exists(URL(fileURLWithPath: $0.path))
        }
        try XCTSkipUnless(!listed.isEmpty, "no compiled TYP listed for this machine")
        return listed
    }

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

    func testACompiledFileSurvivesDecompilingAndBeingReadBack() throws {
        for expected in try compiledTyps() {
            let url = URL(fileURLWithPath: expected.path)
            let name = url.lastPathComponent
            let typ = try TypBinaryReader.read(url)
            let source = TypSource.parse(TypDecompiler.source(typ, origin: name))

            XCTAssertEqual(source.familyID, typ.familyID, name)
            XCTAssertEqual(source.codePage, typ.codePage, name)

            // An element without a picture is left out: the compiler refuses a section without an
            // Xpm.
            for kind in MapElementKind.allCases {
                let usable = Set(typ.elements(kind).filter(TypDecompiler.isUsable).map(\.code))
                XCTAssertEqual(source.codes(kind), usable, "\(name): \(kind.rawValue) codes")
            }
            for element in typ.all where !TypDecompiler.isUsable(element) {
                XCTAssertFalse(
                    element.exact,
                    "\(name): \(TypeMeaning.hex(element.code)) decoded cleanly and "
                        + "was still left out"
                )
            }

            // A polygon outside the draw order is not drawn. Some files have such polygons, but no
            // more may appear.
            let ordered = Set(typ.drawOrder.map(\.code))
            for code in source.polygonsMissingFromDrawOrder {
                XCTAssertFalse(
                    ordered.contains(code),
                    "\(name): \(TypeMeaning.hex(code)) lost its draw order"
                )
            }

            // Otherwise the pixels have wrong colours.
            for section in source.sections {
                guard let picture = section.picture else { continue }
                XCTAssertEqual(
                    picture.palette.count,
                    picture.declaredColours,
                    "\(name) \(section.hex)"
                )
                XCTAssertEqual(picture.rows.count, picture.height, "\(name) \(section.hex)")
            }
        }
    }

    /// A polygon missing from the draw order is not drawn. Levels are renumbered from 1, as only
    /// the order matters.
    func testTheDrawOrderArrivesWholeWithItsLevelsInOrder() {
        let source = roundTrip(
            binary(
                [element(.polygon, type: 0x16), element(.polygon, type: 0x51)],
                drawOrder: [(0x51, 4), (0x16, 9)]
            )
        )
        XCTAssertEqual(source.drawOrder.map(\.code), [0x51, 0x16])
        XCTAssertEqual(source.drawOrder.map(\.level), [1, 2], "renumbered, order kept")
        XCTAssertEqual(source.polygonsMissingFromDrawOrder, [])
    }

    func testAnExtendedTypeInTheDrawOrderKeepsItsSubtype() {
        let source = roundTrip(binary([], drawOrder: [(0x10409, 2), (0x10405, 2)]))
        XCTAssertEqual(Set(source.drawOrder.map(\.code)), [0x10409, 0x10405])
    }

    /// The compiler refuses a section without an Xpm.
    func testAnElementWithNothingToDrawWithIsLeftOutEntirely() {
        let text = TypDecompiler.source(
            binary([
                element(.polygon, type: 0x16, colours: ["#A0D070"]),
                element(.line, type: 0x104, subtype: 5, colours: [], exact: false)
            ])
        )

        let source = TypSource.parse(text)
        XCTAssertNotNil(source.section(.polygon, 0x16), "the readable one stays")
        XCTAssertNil(source.section(.line, 0x10405), "the unreadable one goes")
        XCTAssertFalse(text.contains("#FF00FF"), "nothing is invented for it")
    }

    /// So that a file can be compared with an earlier copy.
    func testDecompilingTwiceGivesTheSameText() {
        let typ = binary(
            [
                element(.polygon, type: 0x16, colours: ["#A0D070", "#204020"]),
                element(.line, type: 0x23, lineWidth: 2)
            ],
            drawOrder: [(0x16, 1)]
        )
        XCTAssertEqual(TypDecompiler.source(typ), TypDecompiler.source(typ))
    }

    /// Labels in a page without a table, as Baltic, keep their bytes under the CodePage line,
    /// without UTF-8 declared.
    func testLabelsInAPageKmapCannotReadKeepTheirBytes() throws {
        let baltic = CodePageDecoder.decodeLenient([0xC0, 0xE0], codePage: 1257)
        let typ = binary([element(.polygon, type: 0x16, labels: [(language: 4, text: baltic)])], codePage: 1257)
        let text = TypDecompiler.source(typ)
        XCTAssertFalse(text.lowercased().contains("coding: utf-8"), text)
        let bytes = [UInt8](TypEncoder.bytes(of: text, codePage: 1257))
        XCTAssertNotNil(bytes.firstRange(of: [0xC0, 0xE0]), "the label's own bytes")
        XCTAssertTrue(TypText(decoding: bytes).byteForByte, "and read back so")
    }

    /// What kmap writes in a decompiled TYP is ASCII, so it fits any page.
    func testWhatKmapWritesIsASCII() {
        let typ = binary([element(.polygon, type: 0x16), element(.line, type: 0x01)], codePage: 1257)
        let text = TypDecompiler.source(typ)
        XCTAssertTrue(text.unicodeScalars.allSatisfy(\.isASCII), text)
    }

    func testAnIconWithoutASizeIsLeftOut() {
        let empty = TypPointImage(width: 0, height: 5, palette: ["#112233"], pixels: [])
        XCTAssertFalse(TypDecompiler.isUsable(element(.point, type: 0x2a, colours: [], dayImage: empty)))
        XCTAssertTrue(TypDecompiler.isUsable(element(.line, type: 0x2a, colours: [], bitmap: [[0]])))
    }
}
