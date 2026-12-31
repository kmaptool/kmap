import XCTest

@testable import kmap

/// Only what mkgmap compiles: 4 colours of a pattern, a clear that is never the only colour of a
/// pair, a night that follows the day.
final class PixelDrawingTests: XCTestCase {
    static let source = """
        [_id]
        FID=6324
        ProductCode=1
        CodePage=1252
        [end]

        [_drawOrder]
        Type=0x16,1
        [end]

        [_polygon]
        Type=0x16
        Xpm="0 0 1 0"
        "a c #00AA00"
        [end]

        [_line]
        Type=0x02
        Xpm="0 0 4 0"
        "a c #FFFFFF"
        "b c #000000"
        "c c #888888"
        "d c #222222"
        LineWidth=3
        BorderWidth=1
        [end]

        [_point]
        Type=0x2f00
        DayXpm="2 2 2 1"
        "! c #FF0000"
        ". c none"
        "!."
        ".!"
        NightXpm="2 2 2 1"
        "! c #880000"
        ". c #000000"
        "!."
        ".!"
        [end]

        [_point]
        Type=0x2f01
        DayXpm="2 2 2 1"
        "! c #FF0000"
        ". c none"
        "!."
        ".!"
        NightXpm="3 3 2 2"
        "aa c #880000"
        "bb c none"
        "aabbaa"
        "bbaabb"
        "aabbaa"
        [end]
        """

    private func drawing(_ kind: MapElementKind, _ code: Int) throws -> PixelDrawing {
        let section = try XCTUnwrap(TypSource.parse(Self.source).section(kind, code))
        return try XCTUnwrap(PixelDrawing(section))
    }

    private func isRefused(_ change: PixelChange) -> Bool {
        if case .refused = change { true } else { false }
    }

    /// A pattern has exactly 4 colours: a 5th stops mkgmap.
    func testAPatternTakesNoColourMore() throws {
        var drawing = try drawing(.polygon, 0x16)
        XCTAssertTrue(isRefused(drawing.addColour("#123456")))
        XCTAssertEqual(drawing.shown.palette.count, 4)
        XCTAssertFalse(drawing.isDirty)
    }

    /// A pair with both colours clear, or a single clear colour, stops mkgmap.
    func testAClearColourThatMkgmapRefusesIsRefused() throws {
        var drawing = try drawing(.polygon, 0x16)
        XCTAssertNil(drawing.shown.palette[1].colour, "the day background is clear")
        XCTAssertTrue(isRefused(drawing.changeColour(0, to: "none")))
        XCTAssertNotNil(drawing.shown.palette[0].colour)
    }

    /// A line or polygon has 1 bit per pixel.
    func testAPatternIsNotPaintedWithItsNightPair() throws {
        var drawing = try drawing(.polygon, 0x16)
        XCTAssertTrue(isRefused(drawing.paint(x: 0, y: 0, with: 2)))
        XCTAssertTrue(drawing.paint(x: 0, y: 0, with: 1).isMade)
    }

    /// 1 clear pixel is no picture, and an empty grid has no place for the cursor.
    func testANightWithoutPixelsIsNone() throws {
        let night = "NightXpm=\"0 0 1 1\"\n\"! c #880000\""
        let text = "[_point]\nType=0x2f00\nDayXpm=\"1 1 1 1\"\n\"! c #FF0000\"\n\"!\"\n\(night)\n[end]\n"
        let section = try XCTUnwrap(TypSource.parse(text).section(.point, 0x2f00))
        XCTAssertNotNil(section.nightXpm)
        var drawing = try XCTUnwrap(PixelDrawing(section))
        XCTAssertTrue(drawing.toggleNight().isMade)
        XCTAssertEqual(drawing.shown.rows, ["!"])
    }

    /// Its rows are colours, which a palette would turn into keys.
    func testATrueColourPictureIsNotChanged() throws {
        for header in ["1 1 0 0", "1 1 0 1"] {
            let text = "[_point]\nType=0x2f00\nDayXpm=\"\(header)\"\n\"#FF0000\"\n[end]\n"
            let section = try XCTUnwrap(TypSource.parse(text).section(.point, 0x2f00))
            var drawing = try XCTUnwrap(PixelDrawing(section))
            for change in [
                drawing.addColour("#123456"), drawing.changeColour(0, to: "#123456"), drawing.resize("2x2"),
                drawing.paint(x: 0, y: 0, with: 0)
            ] { XCTAssertTrue(isRefused(change), header) }
            guard case .refused(let why) = drawing.resize("2x2") else { return XCTFail(header) }
            XCTAssertEqual(why, t("a true-colour drawing cannot be edited here"))
            XCTAssertTrue(isRefused(drawing.toggleNight()), "a night would have no colours to change")
            XCTAssertFalse(drawing.isDirty)
        }
    }

    /// All its pixels have the same empty key, so it could pass for a drawing in 1 colour.
    func testANightBesideATrueColourDayIsKept() throws {
        let night = "NightXpm=\"2 1 1 1\"\n\"! c #880000\"\n\"!!\""
        let day = "DayXpm=\"2 1 0 1\"\n\"#FF0000#00FF00\""
        let text = "[_point]\nType=0x2f00\n\(day)\n\(night)\n[end]\n"
        let section = try XCTUnwrap(TypSource.parse(text).section(.point, 0x2f00))
        let drawing = try XCTUnwrap(PixelDrawing(section))
        XCTAssertEqual(drawing.halves.joined.night, section.nightXpm)
        XCTAssertEqual(drawing.halves.joined.day, section.dayXpm)
    }

    func testUndoShowsTheHalfOfTheChange() throws {
        var drawing = try drawing(.point, 0x2f00)
        _ = drawing.toggleNight()
        XCTAssertTrue(drawing.changeColour(0, to: "#0000FF").isMade)
        _ = drawing.toggleNight()
        XCTAssertFalse(drawing.showsNight)
        XCTAssertTrue(drawing.undo().isMade)
        XCTAssertTrue(drawing.showsNight)
        XCTAssertEqual(drawing.shown.palette[0].colour, "#880000")
    }

    func testANightDrawnApartIsResizedToo() throws {
        var drawing = try drawing(.point, 0x2f01)
        XCTAssertTrue(drawing.resize("4x4").isMade)
        XCTAssertEqual(drawing.halves.night?.width, 4)
        XCTAssertEqual(drawing.halves.night?.height, 4)
    }

    /// The night has the palette of the day.
    func testAColourIsAddedByDayOnly() throws {
        var drawing = try drawing(.point, 0x2f00)
        XCTAssertTrue(drawing.toggleNight().isMade)
        XCTAssertTrue(isRefused(drawing.addColour("#0000FF")))
        XCTAssertTrue(drawing.toggleNight().isMade)
        XCTAssertTrue(drawing.addColour("#0000FF").isMade)
        XCTAssertEqual(drawing.shown.palette.count, 3)
    }

    func testAGrownPointsNewGroundIsClearByNight() throws {
        var drawing = try drawing(.point, 0x2f00)
        _ = drawing.toggleNight()
        XCTAssertTrue(drawing.resize("3x3").isMade)
        for picture in [drawing.halves.joined.day, try XCTUnwrap(drawing.halves.joined.night)] {
            XCTAssertNil(picture.palette[PixelGrid(picture).rows[2][2]].colour)
        }
    }

    /// A separate night has its own size and key width.
    func testANightDrawnApartKeepsItsShape() throws {
        var drawing = try drawing(.point, 0x2f01)
        _ = drawing.toggleNight()
        XCTAssertTrue(drawing.paint(x: 2, y: 2, with: 1).isMade)
        let night = drawing.shown
        XCTAssertEqual([night.width, night.height, night.charsPerPixel], [3, 3, 2])
        XCTAssertEqual(night.rows, ["aabbaa", "bbaabb", "aabbbb"])
    }

    func testADamagedSizeIsNotOpened() throws {
        for size in ["2 -2", "300000000 1"] {
            let text = Self.source.replacingOccurrences(of: "DayXpm=\"2 2", with: "DayXpm=\"" + size)
            let section = try XCTUnwrap(TypSource.parse(text).section(.point, 0x2f01))
            XCTAssertNil(PixelDrawing(section))
        }
    }

    func testAStepOfUndoIsAWholeStroke() throws {
        var drawing = try drawing(.point, 0x2f00)
        let before = drawing.shown
        XCTAssertTrue(drawing.paint(x: 0, y: 0, with: 1).isMade)
        XCTAssertTrue(drawing.paint(x: 1, y: 1, with: 1, remembering: false).isMade)
        XCTAssertTrue(drawing.undo().isMade)
        XCTAssertEqual(drawing.shown, before)
        XCTAssertFalse(drawing.isDirty)
        XCTAssertFalse(drawing.undo().isMade)
    }
}
