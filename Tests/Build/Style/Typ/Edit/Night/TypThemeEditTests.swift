import XCTest

@testable import kmap

final class TypThemeEditTests: XCTestCase {
    private func parsed(_ text: String) throws -> (TypSource, TypSection) {
        let source = TypSource.parse(text)
        return (source, try XCTUnwrap(source.sections.first))
    }

    /// Highest first.
    private func applied(_ edits: [TypLineEdit], to source: TypSource) -> [String] {
        var lines = source.lines
        for edit in edits.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
            lines.replaceSubrange(edit.range, with: edit.replacement)
        }
        return lines
    }

    private let labelled = """
        [_polygon]
        Type=0x13
        Xpm="0 0 1 0"
        "a c #606060"
        DayCustomColor=#111111
        NightCustomColor=#EEEEEE
        [end]
        """

    private let point = """
        [_point]
        Type=0x2a00
        DayXpm="1 1 1 1"
        "a c #FFFFFF"
        "a"
        NightXpm="1 1 1 1"
        "a c #202020"
        "a"
        [end]
        """

    private let solid = """
        [_polygon]
        Type=0x13
        Xpm="0 0 2 0"
        "1 c #606060"
        "2 c #2A4040"
        [end]
        """

    private let source = """
        [_polygon]
        Type=0x27
        ; the land, day then night
        Xpm="0 0 2 0"
        "1 c #F4F4F0"
        "2 c #40403D"
        String=0x00,Land
        [end]

        [_polygon]
        Type=0x16
        Xpm="4 2 4 1"
        "1 c #6AA84F"
        "2 c none"
        "3 c #2E4A22"
        "4 c none"
        "1221"
        "2112"
        [end]

        [_line]
        Type=0x02
        BorderWidth=1
        Xpm="0 0 4 0"
        "1 c #E8A070"
        "2 c #804000"
        "3 c #402000"
        "4 c #201000"
        [end]

        [_point]
        Type=0x2f01
        DayXpm="2 1 2 1"
        "! c #000000"
        "  c none"
        "! "
        NightXpm="2 1 2 1"
        "! c #FFFFFF"
        "  c none"
        "! "
        DayCustomColor=#101010
        NightCustomColor=#F0F0F0
        [end]
        """

    func testByNightTheLabelTakesItsNightColour() throws {
        let (source, section) = try parsed(labelled)
        let lines = applied(TypThemeEdit.labelColourEdits(section, in: source, keeping: .night), to: source)
        XCTAssertTrue(lines.contains("DayCustomColor=#EEEEEE"))
        XCTAssertFalse(lines.contains("DayCustomColor=#111111"), "the compiler would take the later of 2")
        XCTAssertFalse(lines.contains { $0.hasPrefix("NightCustomColor") })
    }

    func testByDayTheNightLabelColourSimplyGoes() throws {
        let (source, section) = try parsed(labelled)
        let lines = applied(TypThemeEdit.labelColourEdits(section, in: source, keeping: .day), to: source)
        XCTAssertTrue(lines.contains("DayCustomColor=#111111"))
        XCTAssertFalse(lines.contains { $0.hasPrefix("NightCustomColor") })
    }

    func testASectionWithoutALabelColourNeedsNoEdit() throws {
        let (source, section) = try parsed("[_polygon]\nType=0x13\nXpm=\"0 0 1 0\"\n\"a c #606060\"\n[end]")
        XCTAssertTrue(TypThemeEdit.labelColourEdits(section, in: source, keeping: .night).isEmpty)
    }

    func testByDayAPointsNightBlockGoes() throws {
        let (source, section) = try parsed(point)
        let night = TypThemeEdit.nightBlockEdits(section, in: source, keeping: .day)
        let lines = applied(night.edits, to: source)
        XCTAssertFalse(night.dayPictureReplaced)
        XCTAssertFalse(lines.contains { $0.hasPrefix("NightXpm") })
        XCTAssertTrue(lines.contains("\"a c #FFFFFF\""))
    }

    func testByNightAPointsNightBlockTakesTheDayOnesPlace() throws {
        let (source, section) = try parsed(point)
        let night = TypThemeEdit.nightBlockEdits(section, in: source, keeping: .night)
        let lines = applied(night.edits, to: source)
        XCTAssertTrue(night.dayPictureReplaced)
        XCTAssertTrue(lines.contains { $0.hasPrefix("DayXpm=") }, "under the day block's own tag")
        XCTAssertFalse(lines.contains { $0.hasPrefix("NightXpm") })
        XCTAssertTrue(lines.contains("\"a c #202020\""))
        XCTAssertFalse(lines.contains("\"a c #FFFFFF\""))
    }

    /// mkgmap fails on a point without a day picture.
    func testAPointDrawnByNightAloneGetsItAsItsDayPicture() throws {
        let (source, section) = try parsed(
            "[_point]\nType=0x2a00\nNightXpm=\"1 1 1 1\"\n\"a c #202020\"\n\"a\"\n[end]"
        )
        for theme in [TypTheme.day, .night] {
            let night = TypThemeEdit.nightBlockEdits(section, in: source, keeping: theme)
            let lines = applied(night.edits, to: source)
            XCTAssertTrue(night.dayPictureReplaced, "\(theme)")
            XCTAssertTrue(lines.contains { $0.hasPrefix("Xpm=") }, "\(theme)")
            XCTAssertFalse(lines.contains { $0.hasPrefix("NightXpm") }, "\(theme)")
        }
    }

    func testASectionWithoutANightBlockNeedsNoEdit() throws {
        let (source, section) = try parsed(labelled)
        let night = TypThemeEdit.nightBlockEdits(section, in: source, keeping: .night)
        XCTAssertTrue(night.edits.isEmpty)
        XCTAssertFalse(night.dayPictureReplaced)
    }

    func testByDayThePaletteIsCutToItsDayHalf() throws {
        let (source, section) = try parsed(solid)
        let edit = try XCTUnwrap(TypThemeEdit.paletteHalfEdit(section, in: source, keeping: .day))
        let lines = applied([edit], to: source)
        XCTAssertTrue(lines.contains("Xpm=\"0 0 1 0\""))
        XCTAssertTrue(lines.contains("\"1 c #606060\""))
        XCTAssertFalse(lines.contains { $0.contains("#2A4040") })
    }

    func testByNightTheNightColourMovesIntoTheDaySlot() throws {
        let (source, section) = try parsed(solid)
        let edit = try XCTUnwrap(TypThemeEdit.paletteHalfEdit(section, in: source, keeping: .night))
        let lines = applied([edit], to: source)
        XCTAssertTrue(lines.contains("Xpm=\"0 0 1 0\""))
        XCTAssertTrue(lines.contains("\"1 c #2A4040\""), "the day key the rows address, with the night colour")
    }

    func testAPatternsNightKeysBecomeTheDayKeysOfTheirBit() throws {
        let (source, section) = try parsed(
            """
            [_polygon]
            Type=0x14
            Xpm="2 1 4 1"
            "a c #111111"
            "b c #222222"
            "c c #333333"
            "d c #444444"
            "ac"
            [end]
            """
        )
        let edit = try XCTUnwrap(TypThemeEdit.paletteHalfEdit(section, in: source, keeping: .night))
        let lines = applied([edit], to: source)
        XCTAssertTrue(lines.contains("\"aa\""), "c is the night key of a's bit")
        XCTAssertTrue(lines.contains("\"a c #333333\""))
        XCTAssertTrue(lines.contains("\"b c #444444\""))
    }

    func testASectionWithNoNightHalfNeedsNoEdit() throws {
        let (source, section) = try parsed("[_polygon]\nType=0x13\nXpm=\"0 0 1 0\"\n\"a c #606060\"\n[end]")
        XCTAssertNil(TypThemeEdit.paletteHalfEdit(section, in: source, keeping: .night))
    }

    func testDayOnlyLeavesNothingOfTheNight() {
        let out = TypThemeEdit.keeping(.day, in: source)
        XCTAssertEqual(out.elements, 4, "every section here says something about night")
        XCTAssertFalse(out.text.contains("#40403D"), "the land's night fill")
        XCTAssertFalse(out.text.contains("#2E4A22"), "the pattern's night ink")
        XCTAssertFalse(out.text.contains("#402000"), "the line's night fill")
        XCTAssertFalse(out.text.contains("NightXpm"), "the point's night picture")
        XCTAssertFalse(out.text.contains("NightCustomColor"), "and its night label colour")

        XCTAssertTrue(out.text.contains("Xpm=\"0 0 1 0\""), "the land is one colour now")
        XCTAssertTrue(out.text.contains("Xpm=\"4 2 2 1\""), "the pattern keeps its day pair")
        XCTAssertTrue(out.text.contains("#F4F4F0"))
        XCTAssertTrue(out.text.contains("#E8A070"))
        XCTAssertTrue(out.text.contains("DayCustomColor=#101010"))
    }

    func testNightOnlyMovesTheNightColoursIntoTheDaySlots() {
        let out = TypThemeEdit.keeping(.night, in: source)
        XCTAssertTrue(out.text.contains("#40403D"), "the land is drawn in its night fill")
        XCTAssertFalse(out.text.contains("#F4F4F0"), "and no longer in its day one")
        XCTAssertTrue(out.text.contains("#2E4A22"))
        XCTAssertTrue(out.text.contains("#402000"))
        XCTAssertFalse(out.text.contains("NightXpm"), "the point's night picture became its day one")
        XCTAssertTrue(out.text.contains("#FFFFFF"))
        XCTAssertFalse(out.text.contains("#000000"))
        XCTAssertTrue(out.text.contains("DayCustomColor=#F0F0F0"))
        XCTAssertFalse(out.text.contains("#101010"))
    }

    /// The night colours get the keys of the day, as the rows have those keys.
    func testAPatternStillPaintsItsPixelsAfterTheSwap() {
        let out = TypThemeEdit.keeping(.night, in: source)
        XCTAssertTrue(out.text.contains("\"1221\""), "the rows are untouched")
        XCTAssertTrue(out.text.contains("\"1 c #2E4A22\""), "and key 1 now holds the night ink")
    }

    func testKeepingBothIsTheFileItself() {
        let out = TypThemeEdit.keeping(.all, in: source)
        XCTAssertEqual(out.text, source)
        XCTAssertEqual(out.elements, 0)
    }

    func testEveryOtherLineArrivesUntouched() {
        let out = TypThemeEdit.keeping(.day, in: source)
        XCTAssertTrue(out.text.contains("; the land, day then night"))
        XCTAssertTrue(out.text.contains("String=0x00,Land"))
        XCTAssertTrue(out.text.contains("BorderWidth=1"))
    }

    /// From the test file of mkgmap: a solid fill clear at night keeps its day colour, and a
    /// pattern in a night key gets the day key of its place.
    func testThemesLeaveEveryPictureOneMkgmapTakes() {
        let solid = "[_polygon]\nType=0x02\nXpm=\"0 0 2 1\"\n\"* c #990099\"\n\"  c None\"\n[end]"
        XCTAssertEqual(
            TypSource.parse(TypThemeEdit.keeping(.night, in: solid).text).section(.polygon, 0x02)?.colours,
            ["#990099"]
        )
        let pattern = """
            [_polygon]
            Type=0x03
            Xpm="2 1 4 1"
            "a c #FF0000"
            "b c #00FF00"
            "c c #0000FF"
            "d c #FFFFFF"
            "ad"
            [end]
            """
        let day = TypSource.parse(TypThemeEdit.keeping(.day, in: pattern).text).section(.polygon, 0x03)?.xpm
        XCTAssertEqual(day?.rows, ["ab"])
        XCTAssertEqual(day?.palette.map(\.key), ["a", "b"])
    }

    /// As mkgmap draws it: a solid clear by day has the other colour, and a pattern with a clear
    /// night ink is inverted.
    func testThemesFollowMkgmapsSwaps() {
        let solid = "[_polygon]\nType=0x02\nXpm=\"0 0 2 0\"\n\"a c None\"\n\"b c #00FF00\"\n[end]"
        XCTAssertEqual(
            TypSource.parse(TypThemeEdit.keeping(.day, in: solid).text).section(.polygon, 0x02)?.colours,
            ["#00FF00"]
        )
        func pattern(_ rows: String) -> String {
            """
            [_polygon]
            Type=0x03
            Xpm="4 1 4 1"
            "a c #FF0000"
            "b c #00FF00"
            "c c none"
            "d c #0000FF"
            "\(rows)"
            [end]
            """
        }
        let night = TypSource.parse(TypThemeEdit.keeping(.night, in: pattern("aabb")).text).section(.polygon, 0x03)?.xpm
        XCTAssertEqual(night?.colours, ["#0000FF", nil])
        XCTAssertEqual(night?.rows, ["aabb"])
        let day = TypSource.parse(TypThemeEdit.keeping(.day, in: pattern("acbd")).text).section(.polygon, 0x03)?.xpm
        XCTAssertEqual(day?.rows, ["abba"])
    }

    /// mkgmap swaps a clear ink with the other colour of its pair, for day and night apart, and
    /// draws by bits.
    func testThemesFollowBothOfMkgmapsSwaps() {
        func pattern(_ dayInk: String, _ nightInk: String, rows: String) -> String {
            """
            [_polygon]
            Type=0x03
            Xpm="4 1 4 1"
            "a c \(dayInk)"
            "b c #00FF00"
            "c c \(nightInk)"
            "d c #0000FF"
            "\(rows)"
            [end]
            """
        }
        func kept(_ theme: TypTheme, _ text: String) -> XpmBlock? {
            TypSource.parse(TypThemeEdit.keeping(theme, in: text).text).section(.polygon, 0x03)?.xpm
        }
        // Both inks clear.
        XCTAssertEqual(kept(.night, pattern("none", "none", rows: "aabb"))?.colours, [nil, "#0000FF"])
        XCTAssertEqual(kept(.day, pattern("none", "none", rows: "acbd"))?.rows, ["aabb"])
        // The day ink clear, the night one not.
        XCTAssertEqual(kept(.night, pattern("none", "#FF0000", rows: "aabb"))?.colours, ["#0000FF", "#FF0000"])
    }

    /// 2 night entries of 1 key: the later one in bit order is drawn, as mkgmap numbers them after
    /// the swap. `c` is clear at night.
    func testANightKeyGivenTwiceDrawsAsMkgmapIndexesIt() {
        let text = """
            [_polygon]
            Type=0x03
            Xpm="3 1 4 1"
            "a c none"
            "b c #FF0000"
            "c c none"
            "c c #FF0000"
            "abc"
            [end]
            """
        let night = TypSource.parse(TypThemeEdit.keeping(.night, in: text).text).section(.polygon, 0x03)?.xpm
        XCTAssertEqual(night?.colours, [nil, "#FF0000"])
        XCTAssertEqual(night?.rows, ["aba"])
    }

    /// A point with the night block first: its day block gets the whole night picture.
    func testKeepingTheNightOfAPointWhoseNightComesFirst() throws {
        let text = """
            [_point]
            Type=0x2f00
            NightXpm="2 1 1 1"
            "a c #000000"
            "aa"
            DayXpm="2 1 1 1"
            "b c #FFFFFF"
            "bb"
            [end]
            """
        let kept = TypThemeEdit.keeping(.night, in: text).text
        XCTAssertFalse(kept.contains("NightXpm"), kept)
        XCTAssertFalse(kept.contains("#FFFFFF"), kept)
        XCTAssertFalse(kept.contains("\"bb\""), kept)
        let section = try XCTUnwrap(TypSource.parse(kept).section(.point, 0x2f00))
        XCTAssertEqual(section.dayXpm?.colours, ["#000000"])
    }

    /// A night picture left in the file would be drawn after dark.
    func testTheDayThemeTakesEveryNightPicture() {
        let text = """
            [_point]
            Type=0x2f
            DayXpm="1 1 1 1"
            "a c #FF0000"
            "a"
            NightXpm="1 1 1 1"
            "a c #00FF00"
            "a"
            NightXpm="1 1 1 1"
            "a c #0000FF"
            "a"
            [end]
            """
        XCTAssertNil(TypSource.parse(TypThemeEdit.keeping(.day, in: text).text).section(.point, 0x2f00)?.nightXpm)
    }

    /// The night picture of a point without a day one is drawn by day too, as mkgmap does.
    func testAPointDrawnByNightAloneIsDrawnByDayToo() {
        let text = "[_point]\nType=0x04\nNightXpm=\"1 1 1 1\"\n\"a c #00FF00\"\n\"a\"\n[end]"
        for theme in [TypTheme.day, .night] {
            let kept = TypSource.parse(TypThemeEdit.keeping(theme, in: text).text).section(.point, 0x400)
            XCTAssertEqual(kept?.xpm?.colours, ["#00FF00"], "\(theme)")
        }
        let both = TypSource.parse(TypNightEdit.givingNightOnlyPointsADay(text)).section(.point, 0x400)
        XCTAssertEqual(both?.xpm?.colours, ["#00FF00"])
        XCTAssertEqual(both?.nightXpm?.colours, ["#00FF00"])
    }
}
