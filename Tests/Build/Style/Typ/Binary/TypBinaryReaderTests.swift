import XCTest

@testable import kmap

final class TypBinaryReaderTests: XCTestCase {
    /// The compiled TYPs of `LocalTestMaps`, which are not in the repository. Skipped without them.
    private func compiledTyps() throws -> [LocalTestMapTyp] {
        let listed = (LocalTestMaps.load()?.typ ?? []).filter {
            FileTools.exists(URL(fileURLWithPath: $0.path))
        }
        try XCTSkipUnless(!listed.isEmpty, "no compiled TYP listed for this machine")
        return listed
    }

    /// Passes the check of the signature, so the damage gets to the reader.
    private func plausibleTyp() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 0x200)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = 0x2A
        bytes[0x31] = 0x01
        return bytes
    }

    #if !os(Windows)
    /// A pipe is not read, as it would block.
    func testAPipeIsNotATypAndIsNotReadForever() throws {
        let pipe = FileManager.default.temporaryDirectory.appendingPathComponent("typ-pipe-\(UUID().uuidString)")
        XCTAssertEqual(mkfifo(pipe.path, 0o600), 0)
        defer { try? FileManager.default.removeItem(at: pipe) }
        XCTAssertThrowsError(try TypBinaryReader.read(pipe))
    }
    #endif

    func testAFileWithoutTheSignatureIsRefused() {
        var bytes = [UInt8](repeating: 0, count: 0x80)
        bytes[0] = 0x5B
        XCTAssertThrowsError(try TypBinaryReader.decode(bytes)) { error in
            XCTAssertEqual(error as? TypReadError, .notATyp)
        }
    }

    func testAFileTooShortToHoldAHeaderIsRefused() {
        XCTAssertThrowsError(try TypBinaryReader.decode([UInt8](repeating: 0, count: 8)))
    }

    func testTheDrawingsOfEachKindAreRead() throws {
        let typ = try TypBinaryReader.decode(CompiledTyp.bytes)
        XCTAssertEqual([typ.familyID, typ.productID, typ.codePage], [1541, 1, 1251])
        XCTAssertEqual(typ.drawOrder.map(\.code), [0x13, 0x10a01])
        XCTAssertEqual(typ.drawOrder.map(\.level), [1, 2])
        XCTAssertEqual(typ.all.map(\.code).sorted(), [0x01, 0x13, 0x2a05, 0x10a01, 0x10f02])
        XCTAssertEqual(typ.exactCount, 5)

        let house = try XCTUnwrap(typ.polygons.first { $0.code == 0x13 })
        XCTAssertEqual(house.colours, ["#D0B8A0"])
        XCTAssertNil(house.bitmap)
        XCTAssertEqual(house.labels.map(\.language), [0, 0x19])
        XCTAssertEqual(house.labels.map(\.text), ["House", "\u{414}\u{43E}\u{43C}"])
        XCTAssertEqual(house.fontStyle, "SmallFont")
        XCTAssertEqual([house.dayLabelColour, house.nightLabelColour], ["#102030", "#A0B0C0"])

        let wood = try XCTUnwrap(typ.polygons.first { $0.code == 0x10a01 })
        XCTAssertEqual(wood.colours, ["#112233", nil, "#445566", nil])
        XCTAssertEqual(wood.bitmap, (0..<32).map { y in (0..<32).map { x in (x + y).isMultiple(of: 4) ? 0 : 1 } })

        let road = try XCTUnwrap(typ.lines.first { $0.code == 0x01 })
        XCTAssertEqual(road.colours, ["#F0A000", "#806000", "#503000", "#201000"])
        XCTAssertEqual([road.lineWidth, road.borderWidth], [4, 1])
        XCTAssertEqual(road.labels.map(\.text), ["Road"])
        XCTAssertTrue(road.usesOrientation)

        let pipe = try XCTUnwrap(typ.lines.first { $0.code == 0x10f02 })
        XCTAssertEqual(pipe.colours, ["#0000FF", nil])
        XCTAssertEqual(pipe.bitmap, (0..<3).map { y in (0..<32).map { x in (x + y) % 8 < 4 ? 0 : 1 } })
        XCTAssertEqual(pipe.bitmapHeight, 3)
        XCTAssertNil(pipe.lineWidth)
        XCTAssertFalse(pipe.usesOrientation)

        let cafe = try XCTUnwrap(typ.points.first), day = cafe.dayImage, night = cafe.nightImage
        XCTAssertEqual(day?.palette, ["#FF0000", nil])
        XCTAssertEqual(day?.pixels, [[0, 0, 1, 1], [1, 0, 0, 1], [1, 1, 1, 0]])
        XCTAssertEqual(night?.palette, ["#00FF00", nil])
        XCTAssertEqual(night?.pixels, [[0, 1, 1, 0], [0, 0, 0, 0], [0, 1, 1, 0]])
        XCTAssertEqual(cafe.labels.map(\.text), ["\u{41A}\u{430}\u{444}\u{435}"])
    }

    func testACompiledFileReadsBackWithItsCountsAndLabels() throws {
        for expected in try compiledTyps() {
            let url = URL(fileURLWithPath: expected.path)
            let typ = try TypBinaryReader.read(url)
            let name = url.lastPathComponent

            XCTAssertEqual(typ.familyID, expected.familyID, name)
            XCTAssertEqual(typ.codePage, expected.codePage, name)
            XCTAssertEqual(typ.polygons.count, expected.polygons, name)
            XCTAssertEqual(typ.lines.count, expected.lines, name)
            XCTAssertEqual(typ.points.count, expected.points, name)
            XCTAssertEqual(typ.exactCount, expected.exact, name)
            XCTAssertEqual(typ.all.count, expected.all, name)
            XCTAssertEqual(
                typ.all.filter { !$0.exact }.map(\.code).sorted(),
                expected.inexactCodes,
                name
            )

            // In a wrong code page the text is accented Latin.
            for label in expected.labels {
                let element = try XCTUnwrap(typ.all.first { $0.code == label.code }, name)
                XCTAssertEqual(
                    element.labels.first { $0.language == label.language }?.text,
                    label.text,
                    name
                )
            }

            // A cased line: fill and casing, day and night.
            if let line = expected.line {
                let element = try XCTUnwrap(typ.lines.first { $0.code == line.code }, name)
                XCTAssertEqual(element.colours.compactMap { $0 }, line.colours, name)
                XCTAssertEqual(element.lineWidth, line.lineWidth, name)
                XCTAssertEqual(element.borderWidth, line.borderWidth, name)
            }
        }
    }

    func testAPatternHasNoColourPastItsPalette() throws {
        for expected in try compiledTyps() {
            let typ = try TypBinaryReader.read(URL(fileURLWithPath: expected.path))
            for element in typ.polygons where element.bitmap != nil {
                let bitmap = try XCTUnwrap(element.bitmap)
                XCTAssertEqual(bitmap.count, 32)
                XCTAssertTrue(bitmap.allSatisfy { $0.count == 32 })
                let highest = bitmap.flatMap { $0 }.max() ?? 0
                XCTAssertLessThan(
                    highest,
                    max(2, element.colours.count),
                    "\(TypeMeaning.hex(element.code)) indexes past its palette"
                )
            }
        }
    }

    /// The element is counted.
    func testAnElementThatCannotBeReadIsKeptAndFlagged() throws {
        for expected in try compiledTyps() where expected.all > expected.exact {
            let typ = try TypBinaryReader.read(URL(fileURLWithPath: expected.path))
            let refused = typ.all.filter { !$0.exact }
            XCTAssertEqual(refused.count, expected.all - expected.exact)
            XCTAssertEqual(typ.lines.count, expected.lines, "the refused are still listed")
        }
    }

    func testABrokenTypIsReadOrRefusedButNeverFatal() {
        var noise = SplitMix64(state: 0x5EED)
        let base = plausibleTyp()

        for round in 0..<400 {
            var bytes = base
            // 1 to 40 bytes, which damages lengths, offsets and counts.
            for _ in 0...(round % 40) {
                let at = Int.random(in: 0..<bytes.count, using: &noise)
                bytes[at] = UInt8.random(in: 0...255, using: &noise)
            }
            _ = try? TypBinaryReader.decode(bytes)
        }
    }

    func testPureNoiseIsRefusedAtEveryLength() {
        var noise = SplitMix64(state: 0xC0FFEE)
        for length in [0, 1, 2, 12, 0x40, 0x5B, 0x5C, 0x100, 4096] {
            let bytes = (0..<length).map { _ in UInt8.random(in: 0...255, using: &noise) }
            XCTAssertThrowsError(try TypBinaryReader.decode(bytes), "\(length)")
        }
    }

    /// As after a broken download. The first index begins at 0x13B.
    func testATypCutShortHasTheDrawingsThatRemain() throws {
        let whole = CompiledTyp.bytes
        for length in 0...0x13B {
            XCTAssertThrowsError(try TypBinaryReader.decode(Array(whole.prefix(length))), "\(length)")
        }
        let cut = try TypBinaryReader.decode(Array(whole.dropLast(0x1E)))
        XCTAssertEqual(cut.polygons.map(\.code), [0x13, 0x10a01])
        XCTAssertTrue(cut.points.isEmpty && cut.drawOrder.isEmpty)
        let inRecord = try TypBinaryReader.decode(Array(whole.dropLast(2)))
        XCTAssertEqual(inRecord.drawOrder.map(\.code), [0x13], "the record cut short is not read")
    }

    /// Each byte would be 32 types.
    func testADrawOrderOfOverlappingRecordsIsNotRead() throws {
        var bytes = CompiledTyp.bytes
        XCTAssertEqual([bytes[0x55], bytes[0x56]], [5, 0], "the size of a record")
        bytes[0x55] = 1
        XCTAssertEqual(try TypBinaryReader.decode(bytes).drawOrder.count, 0)
    }
}
