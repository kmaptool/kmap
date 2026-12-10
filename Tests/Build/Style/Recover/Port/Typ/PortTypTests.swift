import XCTest

@testable import kmap

final class PortTypTests: PortTestCase {
    private let theirPoint = """
        [_point]
        Type=0x2f
        SubType=0x07
        String=0x04,Spring
        [end]
        """

    func testOurOneNumberWearsTheFarRungsWidthAndTheNearRungsPaint() {
        let theirs = TypSource.parse(ladder)
        let ported = PortedCode(
            ours: 0x03,
            theirs: 0x11f14,
            kind: .line,
            meaning: "highway=primary",
            witnesses: 900,
            width: 1
        )
        let out = PortTyp.typ(
            from: theirs,
            ported: [ported],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        let drawn = block(out, code: 0x03)
        XCTAssertTrue(drawn.contains("LineWidth=1"))
        XCTAssertTrue(drawn.contains("BorderWidth=2"))
        XCTAssertTrue(drawn.contains("\"! c #E17272\""))
        XCTAssertTrue(drawn.contains("String=0x04,Highway"))
    }

    func testAStyleWithNoGroundStillGetsTheLandDrawn() {
        let theirs = TypSource.parse(ladder)
        let out = PortTyp.typ(
            from: theirs,
            ported: [],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        let source = TypSource.parse(out)
        XCTAssertEqual(source.section(.polygon, 0x4b)?.xpm?.colours, [PortPaper.paper])
        XCTAssertEqual(source.section(.polygon, 0x27)?.xpm?.colours, [PortPaper.paper])
        XCTAssertEqual(source.section(.polygon, 0x32)?.xpm?.colours, [PortPaper.seaBlue])
        let levels = Dictionary(
            source.drawOrder.map { ($0.code, $0.level) },
            uniquingKeysWith: { a, _ in a }
        )
        XCTAssertNotNil(levels[0x4b])
        XCTAssertNotNil(levels[0x27])
        XCTAssertNotEqual(levels[0x4b], levels[0x27], "the background keeps its own level")
    }

    func testADarkDayStyleGetsADarkGround() {
        let theirs = TypSource.parse(
            """
            [_polygon]
            Type=0x50
            Xpm="0 0 1 0"
            "1 c #204010"
            [end]

            [_polygon]
            Type=0x1c
            Xpm="0 0 1 0"
            "1 c #403020"
            [end]

            [_polygon]
            Type=0x13
            Xpm="0 0 1 0"
            "1 c #D0D0D0"
            [end]
            """
        )
        XCTAssertTrue(PortPaper.drawsDark(theirs))
        XCTAssertFalse(PortPaper.paintsNight(theirs))
        let out = PortTyp.typ(
            from: theirs,
            ported: [],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        let source = TypSource.parse(out)
        XCTAssertEqual(source.section(.polygon, 0x27)?.xpm?.colours, [PortPaper.paperAtNight])
        XCTAssertEqual(source.section(.polygon, 0x32)?.xpm?.colours, [PortPaper.seaBlueAtNight])
    }

    func testANightStyleGetsANightGround() {
        let theirs = TypSource.parse(
            """
            [_polygon]
            Type=0x50
            Xpm="0 0 2 0"
            "1 c #60B020"
            "2 c #204010"
            [end]

            [_polygon]
            Type=0x1c
            Xpm="0 0 2 0"
            "1 c #E9D8BD"
            "2 c #403020"
            [end]

            [_line]
            Type=0x06
            Xpm="0 0 1 0"
            "1 c #FFFFFF"
            [end]
            """
        )
        XCTAssertTrue(PortPaper.paintsNight(theirs))
        let out = PortTyp.typ(
            from: theirs,
            ported: [],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        let source = TypSource.parse(out)
        XCTAssertEqual(
            source.section(.polygon, 0x27)?.xpm?.colours,
            [PortPaper.paper, PortPaper.paperAtNight]
        )
        XCTAssertEqual(
            source.section(.polygon, 0x32)?.xpm?.colours,
            [PortPaper.seaBlue, PortPaper.seaBlueAtNight]
        )
    }

    func testWithoutAFarRungThePictureIsCopiedUnchanged() {
        let theirs = TypSource.parse(ladder)
        let ported = PortedCode(
            ours: 0x03,
            theirs: 0x11f14,
            kind: .line,
            meaning: "highway=primary",
            witnesses: 900,
            width: nil
        )
        let out = PortTyp.typ(
            from: theirs,
            ported: [ported],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        XCTAssertTrue(block(out, code: 0x03).contains("LineWidth=6"))
    }

    func testAWiderFarRungIsNotTakenOn() {
        let theirs = TypSource.parse(ladder)
        let ported = PortedCode(
            ours: 0x03,
            theirs: 0x10e0b,
            kind: .line,
            meaning: "highway=primary",
            witnesses: 900,
            width: 9
        )
        let out = PortTyp.typ(
            from: theirs,
            ported: [ported],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        XCTAssertTrue(block(out, code: 0x03).contains("LineWidth=1"))
    }

    func testBrightnessRunsFromBlackToWhite() {
        XCTAssertEqual(PortPaper.brightness(of: "#000000"), 0, accuracy: 1e-9)
        XCTAssertEqual(PortPaper.brightness(of: "#FFFFFF"), 1, accuracy: 1e-9)
        XCTAssertEqual(PortPaper.brightness(of: "ffffff"), 1, accuracy: 1e-9, "the # is optional")
        XCTAssertLessThan(
            PortPaper.brightness(of: "#0000FF"),
            PortPaper.brightness(of: "#00FF00"),
            "green reads brighter than blue"
        )
    }

    func testAnUnreadableColourCountsAsLight() {
        // A style is never called dark on what could not be read.
        for nonsense in ["", "#12", "#GGGGGG", "transparent"] {
            XCTAssertEqual(PortPaper.brightness(of: nonsense), 1, nonsense)
        }
    }

    func testAStyleThatPaintsNothingIsNeitherNightNorDark() {
        let empty = TypSource.parse("[_id]\nFID=1\n[end]\n")
        XCTAssertFalse(PortPaper.paintsNight(empty))
        XCTAssertFalse(PortPaper.drawsDark(empty))
    }

    func testTheHeaderCarriesTheIdentityItIsGiven() {
        let lines = typ("", familyID: 6313, productID: 1, codePage: 1251)
        XCTAssertEqual(lines.first, "; -*- coding: UTF-8 -*-", "first, or Cyrillic labels are misread")
        XCTAssertTrue(lines.contains("; " + StylePort.forOurNumbers))
        XCTAssertTrue(lines.contains("FID=6313"))
        XCTAssertTrue(lines.contains("ProductCode=1"))
        XCTAssertTrue(lines.contains("CodePage=1251"))
    }

    func testAnIdentityNotGivenIsNotInvented() {
        let lines = typ("")
        XCTAssertFalse(lines.contains { $0.hasPrefix("FID=") || $0.hasPrefix("CodePage=") })
    }

    func testAPointTakesOurTypeAndSubtype() {
        let lines = typ(theirPoint, ported: [ported(.point, ours: 0x6511, theirs: 0x2f07)])
        let at = try? XCTUnwrap(lines.firstIndex(of: "Type=0x65"))
        XCTAssertNotNil(at)
        XCTAssertTrue(lines.contains("SubType=0x11"))
        XCTAssertTrue(lines.contains("String=0x04,Spring"), "the rest of their block is verbatim")
        XCTAssertFalse(lines.contains("Type=0x2f"))
    }

    func testAPointBlockThatNeverSaidSubTypeGetsOne() {
        // Some files fold the subtype into the type, `Type=0x2f07`, with no SubType line.
        let bare = """
            [_point]
            Type=0x2f07
            String=0x04,Spring
            [end]
            """
        let lines = typ(bare, ported: [ported(.point, ours: 0x6511, theirs: 0x2f07)])
        let type = try? XCTUnwrap(lines.firstIndex(of: "Type=0x65"))
        XCTAssertEqual(type.map { lines[$0 + 1] }, "SubType=0x11", "right under the type")

        // On a number of ours with a low byte of 0 too: `Type=0x2a` alone reads as 0x2a.
        let round = typ(bare, ported: [ported(.point, ours: 0x2a00, theirs: 0x2f07)])
        let at = try? XCTUnwrap(round.firstIndex(of: "Type=0x2a"))
        XCTAssertEqual(at.map { round[$0 + 1] }, "SubType=0x00")
        let section = TypSource.parse(round.joined(separator: "\n")).sections.first { $0.kind == .point }
        XCTAssertEqual(section?.code, 0x2a00)
    }

    /// Island land tagged natural=land would port onto the ground's 0x27, written already: a
    /// second section leaves the device's choice to chance.
    func testTheGroundsNumbersAreWrittenOnce() {
        let islands = """
            [_polygon]
            Type=0x1d
            Xpm="0 0 1 0"
            "1 c #00FF00"
            [end]
            """
        let lines = typ(islands, ported: [ported(.polygon, ours: 0x27, theirs: 0x1d)])
        XCTAssertEqual(lines.filter { $0 == "Type=0x27" }.count, 1)
    }

    func testAStyleWithoutGroundGetsKmapsOwn() {
        // An area missing from the draw order is not drawn, and undrawn land goes black on a
        // fenix: the paper and the sea are supplied.
        let text = typ(theirPoint).joined(separator: "\n")
        XCTAssertTrue(text.contains(String(format: "Type=0x%02x", StylePort.backgroundCode)))
        XCTAssertTrue(text.contains(String(format: "Type=0x%02x", StylePort.seaCode)))
        XCTAssertTrue(text.contains(PortPaper.paper))
        XCTAssertTrue(text.contains(PortPaper.seaBlue))
        XCTAssertFalse(text.contains(PortPaper.paperAtNight), "a day-only style gets a day-only ground")
    }

    func testTheirOwnGroundIsKeptWhereTheyPaintOne() {
        let ground = """
            [_polygon]
            Type=0x4b
            Xpm="0 0 1 0"
            "1 c #123456"
            [end]
            """
        let text = typ(ground).joined(separator: "\n")
        XCTAssertTrue(text.contains("#123456"))
        XCTAssertFalse(text.contains(PortPaper.paper), "their paper, not ours")
    }

    func testTheViaFerrataEndsGetTheAnchorSquareWhenTheirsHasNone() {
        let none = PortTyp.typ(from: TypSource.parse(""), ported: [], familyID: nil, productID: nil, codePage: nil)
        XCTAssertTrue(none.contains("Type=0x66\nSubType=0x0a\nDayXpm=\"9 9 2 1\""), none)
        let climber = PortedCode(
            ours: 0x660a,
            theirs: 0x2c0e,
            kind: .point,
            meaning: "sport=climbing",
            witnesses: 9
        )
        let theirs = PortTyp.typ(
            from: TypSource.parse(
                "[_point]\nType=0x2c\nSubType=0x0e\nDayXpm=\"1 1 1 1\"\n\"a c #000000\"\n\"a\"\n[end]\n"
            ),
            ported: [climber],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        XCTAssertFalse(theirs.contains("9 9 2 1"), theirs)
        // A climber not in their TYP draws nothing, so the square stays.
        let missing = PortTyp.typ(
            from: TypSource.parse(""),
            ported: [climber],
            familyID: nil,
            productID: nil,
            codePage: nil
        )
        XCTAssertTrue(missing.contains("9 9 2 1"), missing)
    }

    private func ported(_ kind: MapElementKind, ours: Int, theirs: Int) -> PortedCode {
        PortedCode(
            ours: ours,
            theirs: theirs,
            kind: kind,
            meaning: "test",
            witnesses: 10,
            width: nil
        )
    }

    private func typ(
        _ source: String,
        ported: [PortedCode] = [],
        familyID: Int? = nil,
        productID: Int? = nil,
        codePage: Int? = nil
    ) -> [String] {
        PortTyp.typ(
            from: TypSource.parse(source),
            ported: ported,
            familyID: familyID,
            productID: productID,
            codePage: codePage
        )
        .components(separatedBy: "\n")
    }
}
