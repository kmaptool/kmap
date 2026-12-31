import XCTest

@testable import kmap

@MainActor
final class TypeEditScreenTests: LibraryStyleTestCase {
    func testEnterChangesTheFieldUnderTheCursorWhateverRowsTheFileHasNow() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        let at = try XCTUnwrap(screen.fields.firstIndex { $0.id == "label 25" })
        XCTAssertTrue(screen.fields[..<at].contains { $0.id == "addNight" })
        moveDown(screen, by: at)
        try TypLibrary.edit(library) { try TypNightEdit.addNightPicture(in: $0, code: 0x2a00) }
        let before = try Data(contentsOf: library)
        press(.enter, on: screen)
        XCTAssertEqual(screen.editing?.field.id, "label 25")
        XCTAssertEqual(try Data(contentsOf: library), before)
    }

    func testEnterOnARowThatTheFileHasNoMoreChangesNothing() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "addNight" }))
        try TypLibrary.edit(library) { try TypNightEdit.addNightPicture(in: $0, code: 0x2a00) }
        press(.enter, on: screen)
        XCTAssertNil(screen.editing)
        XCTAssertNil(screen.notice.text)
    }

    func testAnEditRefusedForWhatTheFileHasNowShowsTheFile() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
        press(.enter, on: screen)
        try TypLibrary.edit(library) { try TypSectionEdit.removeSection(in: $0, kind: .polygon, code: 0x16) }
        press(.enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNil(screen.section)
    }

    /// Its place in the palette may be that of another colour by then.
    func testAColourChangedOutsideIsNotWrittenOver() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
        press(.enter, on: screen)
        try TypLibrary.edit(library) {
            try TypColourEdit.setColour(in: $0, kind: .polygon, code: 0x16, colourIndex: 0, to: "#123456", tag: "Xpm")
        }
        let before = try Data(contentsOf: library)
        screen.draft.text = "#654321"
        press(.enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNil(screen.editing)
        XCTAssertEqual(try Data(contentsOf: library), before)
        // For the file as shown now.
        press(.enter, on: screen)
        screen.draft.text = "#654321"
        press(.enter, on: screen)
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        XCTAssertNotEqual(try Data(contentsOf: library), before)
    }

    /// 0 is the colour of the day, 1 of the night.
    func testAWrongColourStaysToBeCorrectedWhileItsPlaceIsThere() async throws {
        let library = try XCTUnwrap(library)
        for (night, changed, isOpen) in [
            (false, nil, true), (false, 1, true), (false, 0, false), (true, 0, true), (true, 1, false)
        ] as [(Bool, Int?, Bool)] {
            let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
            drawn(screen)
            moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
            if night { _ = screen.handle(.right, ctx: ctx) }
            press(.enter, on: screen)
            if let changed {
                try TypLibrary.edit(library) {
                    try TypColourEdit.setColour(
                        in: $0,
                        kind: .polygon,
                        code: 0x16,
                        colourIndex: changed,
                        to: night ? "#12345\(changed)" : "#65432\(changed)",
                        tag: "Xpm"
                    )
                }
            }
            screen.draft.text = "no colour"
            press(.enter, on: screen)
            XCTAssertTrue(screen.notice.isError)
            XCTAssertEqual(screen.editing != nil, isOpen, "\(night) \(changed ?? -1)")
            XCTAssertEqual(screen.draft.text, isOpen ? "no colour" : "")
        }
    }

    /// The rows are those of the day. A night colour may have none.
    func testANightColourWithoutARowIsNoLongerEdited() async throws {
        func write(day: [String]) throws {
            func block(_ tag: String, _ colours: [String]) -> String {
                let keys = ["a", "b"].prefix(colours.count)
                let palette = zip(keys, colours).map { "\"\($0) c \($1)\"\n" }.joined()
                return "\(tag)=\"2 1 \(colours.count) 1\"\n\(palette)\"a\(keys.last ?? "a")\"\n"
            }
            let point = block("DayXpm", day) + block("NightXpm", ["#111111", "#222222"])
            let text = "[_id]\nFID=6324\n[end]\n[_point]\nType=0x2a00\n\(point)String=0x19,Кафе\n[end]\n"
            try FileTools.write(text, to: library)
        }
        try write(day: ["#AAAAAA", "#BBBBBB"])
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 1" }))
        press(.right, on: screen)
        press(.enter, on: screen)
        XCTAssertNotNil(screen.editing)
        try write(day: ["#AAAAAA"])
        screen.draft.text = "no colour"
        press(.enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNil(screen.editing)
    }

    /// The change comes while this one waits for the library.
    func testAColourChangedDuringTheWaitIsNotWrittenOver() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
        press(.enter, on: screen)
        let isHeld = Locked(false), file = try XCTUnwrap(library)
        Thread.detachNewThread {
            TypLibrary.alone(in: file.deletingLastPathComponent()) {
                isHeld.withLock { $0 = true }
                Thread.sleep(forTimeInterval: 0.5)
                try? TypLibrary.edit(file, library: file.deletingLastPathComponent()) {
                    try TypColourEdit.setColour(
                        in: $0,
                        kind: .polygon,
                        code: 0x16,
                        colourIndex: 0,
                        to: "#123456",
                        tag: "Xpm"
                    )
                }
            }
        }
        try await eventually("the lock", within: 10) { isHeld.withLock { $0 } }
        screen.draft.text = "#654321"
        press(.enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNil(screen.editing)
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("#123456"))
    }

    func testADrawingOfAFileThatIsGoneIsNotCalledMissing() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "drawPicture" }))
        FileTools.removeIfPresent(library)
        press(.enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertTrue(screen.notice.text?.contains(library.lastPathComponent) == true, screen.notice.text ?? "")
    }

    func testAFieldIsWrittenToTheFileAsItIsNow() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        drawn(screen)
        let at = try XCTUnwrap(screen.fields.firstIndex { if case .label = $0 { return true } else { return false } })
        moveDown(screen, by: at)
        try changeOutside { $0 + "\n; from outside\n" }
        press(.enter, on: screen)
        XCTAssertNotNil(screen.document.source?.text.range(of: "; from outside"), "read again")
        try changeOutside { $0 + "; and more\n" }
        screen.draft.text = "Lorem"
        press(.enter, on: screen)
        XCTAssertFalse(screen.notice.isError)
        let text = try content()
        XCTAssertEqual(TypSource.parse(text).section(.polygon, 0x16)?.englishLabel, "Lorem")
        XCTAssertTrue(text.contains("; and more"))
    }

    func testEnterOnTheDrawingRowOpensSomethingToChooseADrawingWith() async {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        XCTAssertTrue(pushed(press(.enter, on: screen)) is IconDonorScreen)
    }

    func testEnterOnTheDrawRowOpensThePixelEditor() async {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        press(.down, on: screen)
        XCTAssertTrue(pushed(press(.enter, on: screen)) is PixelEditorScreen)
    }

    func testTheEditorOffersDayAndNightOnAColourRow() async {
        let screen = TypeEditScreen(style: style, kind: .line, code: 0x07, onEdited: {})
        drawn(screen)
        press(.down, on: screen)
        press(.down, on: screen)
        XCTAssertTrue(offers("day / night", screen), "\(screen.footerHints.map(\.label))")
    }

    func testAFileGoneFromUnderTheScreenIsSaid() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "label 0" }))
        FileTools.removeIfPresent(library)
        press(.enter, .enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNotNil(screen.section)
        XCTAssertFalse(FileTools.exists(library), "it is not made again")
    }

    func testALabelChangedOutsideIsNotWrittenOver() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {}),
            library = try XCTUnwrap(library)
        drawn(screen)
        for id in ["label \(TypLanguage.common)", "labelColour"] {
            screen.list.selected = try XCTUnwrap(screen.fields.firstIndex { $0.id == id })
            press(.enter, on: screen)
            try TypLibrary.edit(library) {
                id == "labelColour"
                    ? try TypLabelEdit.setLabelColour(in: $0, kind: .point, code: 0x2a00, night: false, to: "#112233")
                    : try TypLabelEdit.setLabel(
                        in: $0,
                        kind: .point,
                        code: 0x2a00,
                        language: TypLanguage.common,
                        to: "Theirs"
                    )
            }
            let before = try content()
            screen.draft.text = "#445566"
            press(.enter, on: screen)
            XCTAssertTrue(screen.notice.isError, id)
            XCTAssertNil(screen.editing, id)
            XCTAssertEqual(try content(), before, id)
            // For the value as shown now.
            press(.enter, on: screen)
            screen.draft.text = "#445566"
            press(.enter, on: screen)
            XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
            XCTAssertNotEqual(try content(), before, id)
        }
    }

    /// The old drawing cannot be recovered.
    func testABorrowedDrawingAsksBeforeItReplacesOne() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        screen.list.selected = try XCTUnwrap(screen.fields.firstIndex { $0.id == "picture" })
        let donor = try XCTUnwrap(pushed(press(.enter, on: screen)) as? IconDonorScreen), before = try content()
        drawn(donor)
        let row = try XCTUnwrap(donor.styles?.firstIndex { $0.id == style.id })
        moveDown(donor, by: row + 1)
        press(.enter, on: donor)
        XCTAssertFalse(donor.matching.isEmpty)
        press(.enter, on: donor)
        XCTAssertNotNil(screen.replacing)
        XCTAssertEqual(try content(), before)
        press(.esc, on: screen)
        XCTAssertNil(screen.replacing)
        XCTAssertEqual(try content(), before)
    }

    func testTheEndOfALongLabelIsShown() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        drawn(screen)
        for id in ["label \(TypLanguage.common)", "labelColour"] {
            screen.list.selected = try XCTUnwrap(screen.fields.firstIndex { $0.id == id })
            press(.enter, .paste(String(repeating: "long name ", count: 12) + "end"), on: screen)
            let row = drawn(screen, width: 80).split(separator: "\n").first { $0.contains("end" + drawnCursor) }
            XCTAssertNotNil(row, id)
            // The night colour is after the cursor.
            let after = row?.components(separatedBy: "end" + drawnCursor).last ?? ""
            if id == "labelColour" { XCTAssertTrue(after.contains(t("none")), String(row ?? "")) }
            press(.esc, on: screen)
        }
    }

    func testANightColourOfTheLabelIsWrittenAsOne() async throws {
        let screen = TypeEditScreen(style: style, kind: .line, code: 0x20, onEdited: {})
        drawn(screen)
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "labelColour" }))
        press(.right, .enter, on: screen)
        screen.draft.text = "#112233"
        press(.enter, on: screen)
        let section = try XCTUnwrap(TypSource.parse(try content()).section(.line, 0x20))
        XCTAssertEqual([section.dayLabelColour, section.nightLabelColour], ["#685820", "#112233"])
    }

    /// Other programs give the English label a code of its own.
    func testAnEnglishLabelIsEditedInItsPlace() async throws {
        try changeOutside { $0.replacingOccurrences(of: "String=0x00,", with: "String=0x04,") }
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        XCTAssertTrue(drawn(screen).contains("Nature reserve"))
        moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == "label 4" }))
        press(.enter, on: screen)
        screen.draft.text = "Lorem"
        press(.enter, on: screen)
        let section = try XCTUnwrap(TypSource.parse(try content()).section(.polygon, 0x16))
        XCTAssertEqual(section.labels.map(\.language), [TypLanguage.english, TypLanguage.russian])
        XCTAssertEqual(section.englishLabel, "Lorem")
    }

    func testATypedNightColourIsOnTheNightPictureOnly() async throws {
        try TypLibrary.edit(library) { try TypNightEdit.addNightPicture(in: $0, code: 0x2a00) }
        for (kind, code, colour) in [(MapElementKind.line, 0x23, "colour 0"), (.point, 0x2a00, "colour 0")] {
            let screen = TypeEditScreen(style: style, kind: kind, code: code, onEdited: {})
            drawn(screen)
            moveDown(screen, by: try XCTUnwrap(screen.fields.firstIndex { $0.id == colour }))
            for isNight in [false, true] {
                if isNight { press(.right, on: screen) }
                let before = samples(of: screen)
                press(.enter, on: screen)
                screen.draft.text = "#010203"
                let after = samples(of: screen)
                XCTAssertEqual(after.day == before.day, isNight, "\(kind)")
                XCTAssertEqual(after.night == before.night, !isNight, "\(kind)")
                press(.esc, on: screen)
            }
        }
    }

    /// The first row of the pictures above the fields, the day one on the left.
    private func samples(of screen: TypeEditScreen) -> (day: String, night: String) {
        let surface = surface(of: screen, width: 160, height: 60)
        func look(_ columns: Range<Int>) -> String {
            columns.map { String(describing: surface.cell($0, 3)) }.joined()
        }
        return (look(2..<22), look(70..<86))
    }
}
