import XCTest

@testable import kmap

@MainActor
final class TypeSectionChangeTests: LibraryStyleTestCase {
    override var source: String { PixelDrawingTests.source }

    private func change(_ kind: MapElementKind, _ code: Int) -> TypeSectionChange {
        TypeSectionChange(url: library, kind: kind, code: code)
    }

    private func section(_ kind: MapElementKind, _ code: Int) throws -> TypSection {
        try XCTUnwrap(TypSource.parse(try content()).section(kind, code))
    }

    private func assertChanged(_ body: () throws -> Void, line: UInt = #line) throws {
        let before = try content()
        XCTAssertThrowsError(try body(), line: line) {
            guard case TypLibraryError.changed = $0 else { return XCTFail("\($0)", line: line) }
        }
        XCTAssertEqual(try content(), before, line: line)
    }

    func testBothPicturesOfAPointAreWritten() async throws {
        for code in [0x2f00, 0x2f01] {
            let old = try section(.point, code)
            var drawing = try XCTUnwrap(PixelDrawing(old))
            XCTAssertTrue(drawing.paint(x: 1, y: 0, with: 0).isMade)
            _ = drawing.toggleNight()
            XCTAssertTrue(drawing.changeColour(0, to: "#0000FF").isMade)
            let halves = drawing.halves.joined
            let new = try change(.point, code).setHalves(halves.day, night: halves.night, over: TypePictures(old))
            let written = try section(.point, code)
            XCTAssertEqual(written.dayXpm, halves.day)
            XCTAssertEqual(written.nightXpm, halves.night)
            XCTAssertEqual(new, TypePictures(written))
            XCTAssertEqual(written.nightXpm?.palette.first?.colour, "#0000FF")
            // The night of the 1st one has the pixels of the day.
            guard code == 0x2f00, let night = written.nightXpm else { continue }
            XCTAssertEqual(PixelGrid(night).rows, PixelGrid(halves.day).rows)
        }
    }

    /// Otherwise the old night icon would be drawn after dark.
    func testABorrowedPictureIsTheNightOneToo() async throws {
        let picture = try XCTUnwrap(try section(.point, 0x2f01).dayXpm)
        let old = TypePictures(try section(.point, 0x2f00))
        XCTAssertTrue(try change(.point, 0x2f00).setPicture(picture, over: old))
        XCTAssertEqual(try section(.point, 0x2f00).dayXpm, picture)
        XCTAssertEqual(try section(.point, 0x2f00).nightXpm, picture)
    }

    func testTheLabelColourIsOfItsHalf() async throws {
        try change(.point, 0x2f00).setLabelColour("#112233", night: false, over: nil)
        try change(.point, 0x2f00).setLabelColour("#445566", night: true, over: nil)
        let written = try section(.point, 0x2f00)
        XCTAssertEqual(written.dayLabelColour?.uppercased(), "#112233")
        XCTAssertEqual(written.nightLabelColour?.uppercased(), "#445566")
    }

    func testTheFontSizesGoInACircle() async throws {
        var seen: [String?] = []
        for _ in 0..<5 {
            seen.append(try change(.point, 0x2f00).setNextFontStyle(after: try section(.point, 0x2f00).fontStyle))
        }
        XCTAssertEqual(seen, ["NoLabel", "SmallFont", "NormalFont", "LargeFont", nil])
    }

    /// Changed by another kmap or an editor after the screen was drawn.
    func testNothingChangedOutsideIsWrittenOver() async throws {
        let old = try section(.point, 0x2f00), pictures = TypePictures(old), point = change(.point, 0x2f00)
        let day = try XCTUnwrap(old.dayXpm)
        try changeOutside { $0.replacingOccurrences(of: "#880000", with: "#990000") }
        try assertChanged { _ = try point.setHalves(day, night: old.nightXpm, over: pictures) }
        try assertChanged { _ = try point.setPicture(day, over: pictures) }

        try point.setLabel("Theirs", language: TypLanguage.common, over: nil)
        try assertChanged { try point.setLabel("Mine", language: TypLanguage.common, over: nil) }
        try point.setLabelColour("#112233", night: true, over: nil)
        try assertChanged { try point.setLabelColour("#445566", night: true, over: nil) }
        _ = try point.setNextFontStyle(after: nil)
        try assertChanged { _ = try point.setNextFontStyle(after: nil) }
    }

    func testAMissingSectionIsNamed() async throws {
        XCTAssertThrowsError(try change(.point, 0x7f00).setLabel("a", language: 4, over: nil)) {
            guard case TypEditError.noSuchSection = $0 else { return XCTFail("\($0)") }
        }
    }
}
