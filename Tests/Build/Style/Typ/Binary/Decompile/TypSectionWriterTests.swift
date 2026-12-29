import XCTest

@testable import kmap

final class TypSectionWriterTests: XCTestCase {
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

    func testAPlainTypeIsWrittenAsTwoDigits() {
        let source = roundTrip(binary([element(.polygon, type: 0x16)]))
        XCTAssertNotNil(source.section(.polygon, 0x16))
    }

    /// Also a subtype of 0: `Type=0x2a00`.
    func testAPointFoldsItsSubtypeIn() {
        let image = TypPointImage(
            width: 1,
            height: 1,
            palette: ["#FF0000"],
            pixels: [[0]]
        )
        let source = roundTrip(binary([element(.point, type: 0x2a, dayImage: image)]))
        XCTAssertNotNil(source.section(.point, 0x2a00))
    }

    /// The compiler takes a type above 0xff for a pair of type and subtype.
    func testAnExtendedTypeWithNoSubtypeKeepsItsTrailingZeros() {
        let source = roundTrip(binary([element(.polygon, type: 0x101, subtype: 0)]))
        XCTAssertNotNil(source.section(.polygon, 0x10100))
        XCTAssertNil(source.section(.polygon, 0x101))
    }

    func testAnExtendedTypeCarriesItsSubtype() {
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x108,
                    subtype: 1,
                    lineWidth: 1
                )
            ])
        )
        XCTAssertNotNil(source.section(.line, 0x10801))
    }

    func testSolidDayAndNightColoursComeBackInOrder() throws {
        let source = roundTrip(
            binary([
                element(
                    .polygon,
                    type: 0x16,
                    colours: ["#A0D070", "#204020"]
                )
            ])
        )
        XCTAssertEqual(
            try XCTUnwrap(source.section(.polygon, 0x16)).colours,
            ["#A0D070", "#204020"]
        )
    }

    /// In a solid Xpm the compiler counts `none` as a colour, which shifts the slots after it.
    func testATransparentSlotIsDroppedFromASolidElementRatherThanWrittenAsNone() throws {
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x15,
                    colours: ["#1864D0", nil],
                    lineWidth: 1,
                    borderWidth: 0
                )
            ])
        )
        let section = try XCTUnwrap(source.section(.line, 0x15))
        XCTAssertEqual(section.colours, ["#1864D0"], "one colour, not a colour and a none")
        XCTAssertEqual(section.lineWidth, 1)
    }

    /// With a border 2 colours are fill and casing, not day and night.
    func testAZeroBorderIsNotWritten() throws {
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x15,
                    colours: ["#1864D0", "#000000"],
                    lineWidth: 2,
                    borderWidth: 0
                )
            ])
        )
        XCTAssertNil(try XCTUnwrap(source.section(.line, 0x15)).borderWidth)
    }

    func testARealBorderIsWritten() throws {
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x07,
                    colours: ["#D0D4D0", "#404040"],
                    lineWidth: 1,
                    borderWidth: 1
                )
            ])
        )
        let section = try XCTUnwrap(source.section(.line, 0x07))
        XCTAssertEqual(section.lineWidth, 1)
        XCTAssertEqual(section.borderWidth, 1)
    }

    func testAPolygonPatternComesBackAsThirtyTwoRows() throws {
        let rows = (0..<32).map { y in (0..<32).map { x in (x + y) % 2 } }
        let source = roundTrip(
            binary([
                element(
                    .polygon,
                    type: 0x51,
                    colours: ["#789400", nil],
                    bitmap: rows,
                    bitmapHeight: 32
                )
            ])
        )
        let picture = try XCTUnwrap(source.section(.polygon, 0x51)?.picture)
        XCTAssertEqual(picture.width, 32)
        XCTAssertEqual(picture.height, 32)
        XCTAssertEqual(picture.pixels()?.first ?? [], (0..<32).map { $0 % 2 == 0 ? "#789400" : nil })
    }

    /// A line pattern is 32 pixels long, with a row for each pixel of the width.
    func testALinePatternKeepsItsThickness() throws {
        let rows = [Array(repeating: 0, count: 32), Array(repeating: 1, count: 32)]
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x23,
                    colours: ["#789400", nil],
                    bitmap: rows,
                    bitmapHeight: 2,
                    usesOrientation: true
                )
            ])
        )
        let section = try XCTUnwrap(source.section(.line, 0x23))
        XCTAssertTrue(section.usesOrientation)
        XCTAssertEqual(section.picture?.height, 2)
        XCTAssertEqual(section.picture?.pixels()?[1].first ?? "x", String?.none)
    }

    func testATrueColourIconWithNoPaletteIsLeftOutWithTheNote() throws {
        // A colour count of 0 is 1 RGB per pixel, which the text form does not have. The compiler
        // refuses a point section without an Xpm.
        let image = TypPointImage(width: 2, height: 2, palette: [], pixels: [[0, 0], [0, 0]])
        let source = roundTrip(binary([element(.point, type: 0x2b, colours: [], dayImage: image)]))
        XCTAssertNil(source.section(.point, 0x2b00))
        XCTAssertTrue(source.text.contains("left out"), "the header says what was dropped")
    }

    func testAPointIconKeepsItsSizeAndPalette() throws {
        let image = TypPointImage(
            width: 3,
            height: 2,
            palette: ["#F80000", nil, "#FFFFFF"],
            pixels: [[0, 1, 2], [2, 1, 0]]
        )
        let source = roundTrip(
            binary([
                element(
                    .point,
                    type: 0x2a,
                    subtype: 0,
                    colours: [],
                    dayImage: image
                )
            ])
        )
        let picture = try XCTUnwrap(source.section(.point, 0x2a00)?.picture)
        XCTAssertEqual(picture.width, 3)
        XCTAssertEqual(picture.height, 2)
        XCTAssertEqual(
            picture.pixels() ?? [],
            [["#F80000", nil, "#FFFFFF"], ["#FFFFFF", nil, "#F80000"]]
        )
    }

    func testANightIconIsWrittenSeparately() throws {
        let day = TypPointImage(width: 1, height: 1, palette: ["#FFFFFF"], pixels: [[0]])
        let night = TypPointImage(width: 1, height: 1, palette: ["#000000"], pixels: [[0]])
        let source = roundTrip(
            binary([
                element(
                    .point,
                    type: 0x2a,
                    colours: [],
                    dayImage: day,
                    nightImage: night
                )
            ])
        )
        let section = try XCTUnwrap(source.section(.point, 0x2a00))
        XCTAssertEqual(section.dayXpm?.colours, ["#FFFFFF"])
        XCTAssertEqual(section.nightXpm?.colours, ["#000000"])
    }

    /// Past 1-character keys the palette and the rows widen together.
    func testAPaletteDeeperThanTheAlphabetWidensItsKeys() throws {
        let palette: [String?] = (0..<200).map { String(format: "#%02X0000", $0) }
        let image = TypPointImage(
            width: 4,
            height: 1,
            palette: palette,
            pixels: [[0, 91, 92, 199]]
        )
        let source = roundTrip(
            binary([
                element(
                    .point,
                    type: 0x2a,
                    colours: [],
                    dayImage: image
                )
            ])
        )
        let picture = try XCTUnwrap(source.section(.point, 0x2a00)?.picture)
        XCTAssertEqual(picture.charsPerPixel, 2)
        XCTAssertEqual(picture.declaredColours, 200)
        XCTAssertEqual(
            picture.pixels()?.first ?? [],
            ["#000000", "#5B0000", "#5C0000", "#C70000"]
        )
    }

    func testEveryLabelLanguageSurvives() throws {
        let source = roundTrip(
            binary([
                element(
                    .polygon,
                    type: 0x16,
                    labels: [
                        (0x00, "Nature reserve"),
                        (0x19, "Заповедник")
                    ]
                )
            ])
        )
        let section = try XCTUnwrap(source.section(.polygon, 0x16))
        XCTAssertEqual(section.englishLabel, "Nature reserve")
        XCTAssertEqual(section.russianLabel, "Заповедник")
    }

    /// The file is not tidied.
    func testALabelWithNoTextIsStillWritten() throws {
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x18,
                    labels: [(0x01, ""), (0x04, "Stream")],
                    lineWidth: 1
                )
            ])
        )
        let section = try XCTUnwrap(source.section(.line, 0x18))
        XCTAssertEqual(section.labels.count, 2)
        XCTAssertEqual(section.label(language: 0x01), "")
    }

    /// Without FontStyle the receiver chooses the size.
    func testTheDefaultFontStyleIsOmittedRatherThanNamed() throws {
        let plain = roundTrip(binary([element(.polygon, type: 0x16, fontStyle: "Default")]))
        XCTAssertNil(try XCTUnwrap(plain.section(.polygon, 0x16)).fontStyle)

        let named = roundTrip(binary([element(.polygon, type: 0x16, fontStyle: "NoLabel")]))
        XCTAssertEqual(try XCTUnwrap(named.section(.polygon, 0x16)).fontStyle, "NoLabel")
    }

    func testALabelColourSurvives() throws {
        let source = roundTrip(
            binary([
                element(
                    .line,
                    type: 0x20,
                    dayLabelColour: "#685820",
                    lineWidth: 1
                )
            ])
        )
        XCTAssertEqual(try XCTUnwrap(source.section(.line, 0x20)).dayLabelColour, "#685820")
    }

    /// It does not end where the next one begins, but its colours and width read.
    func testAnElementThatIsInexactButReadableIsKeptAndMarked() throws {
        let text = TypDecompiler.source(
            binary([
                element(
                    .line,
                    type: 0x104,
                    subtype: 6,
                    colours: ["#333333", nil],
                    lineWidth: 15,
                    exact: false
                )
            ])
        )
        XCTAssertTrue(text.contains("NOT FULLY DECODED"), text)

        let section = try XCTUnwrap(TypSource.parse(text).section(.line, 0x10406))
        XCTAssertEqual(section.colours, ["#333333"])
        XCTAssertEqual(section.lineWidth, 15)
    }

    func testALabelStaysOnItsLine() {
        let source = TypDecompiler.source(
            binary([element(.polygon, type: 0x16, labels: [(0, "Salt\npan"), (4, "A\r\nB")])])
        )
        XCTAssertTrue(source.contains("\n; Salt pan\n"), source)
        XCTAssertTrue(source.contains("\nString=0x00,Salt pan\nString=0x04,A B\n"), source)
    }
}
