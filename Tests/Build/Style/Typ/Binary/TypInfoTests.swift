import XCTest

@testable import kmap

/// The header of a Garmin style file.
///
/// The family and product ids in a TYP must match those given to mkgmap, or the receiver ignores
/// the TYP.
final class TypInfoTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-typ-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// A binary TYP: the header length, "GARMIN TYP", and the ids at their offsets.
    private func binary(
        family: Int,
        product: Int,
        name: String = "style.typ",
        signed: Bool = true
    ) throws -> URL {
        var bytes = [UInt8](repeating: 0, count: 0x40)
        bytes[0] = 0x5B; bytes[1] = 0x00
        if signed {
            for (i, byte) in TypInfo.signature.enumerated() { bytes[2 + i] = byte }
        }
        bytes[0x2F] = UInt8(family & 0xFF); bytes[0x30] = UInt8((family >> 8) & 0xFF)
        bytes[0x31] = UInt8(product & 0xFF); bytes[0x32] = UInt8((product >> 8) & 0xFF)
        let url = directory.appendingPathComponent(name)
        try FileTools.write(Data(bytes), to: url)
        return url
    }

    private func text(_ body: String, name: String = "style.txt") throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileTools.write(body, to: url)
        return url
    }

    // MARK: Binary

    func testATextStyleSavedWithWindowsLineEndingsIsStillAStyle() throws {
        let url = try text("[_id]\r\nFID=1540\r\nProductCode=1\r\nCodePage=1251\r\n[end]\r\n")
        let info = TypInfo.read(url)
        XCTAssertEqual(info?.familyID, 1540)
        XCTAssertEqual(info?.productID, 1)
    }

    func testABinaryStyleGivesUpItsFamilyAndProduct() throws {
        let info = try XCTUnwrap(TypInfo.read(try binary(family: 6324, product: 2)))
        XCTAssertEqual(info.familyID, 6324)
        XCTAssertEqual(info.productID, 2)
        XCTAssertTrue(info.isBinary)
    }

    func testAFamilyPastTwoHundredAndFiftySixIsReadFromBothItsBytes() throws {
        // 6324 does not fit in 1 byte. The low byte alone is a plausible 180.
        let info = try XCTUnwrap(TypInfo.read(try binary(family: 6324, product: 1)))
        XCTAssertEqual(info.familyID, 6324)
        XCTAssertEqual(
            try XCTUnwrap(TypInfo.read(try binary(family: 65_535, product: 1)))
                .familyID,
            65_535
        )
    }

    func testAProductOfZeroIsReadAsOneBecauseTheDeviceCountsFromThere() throws {
        XCTAssertEqual(TypInfo.read(try binary(family: 6324, product: 0))?.productID, 1)
    }

    func testSomethingWithoutTheGarminMarkIsNotAStyle() throws {
        // The extension is no evidence.
        XCTAssertNil(TypInfo.read(try binary(family: 6324, product: 1, signed: false)))
    }

    func testAStyleWithNoFamilyIsRefused() throws {
        // Family 0 would collide with every map on the receiver.
        XCTAssertNil(TypInfo.read(try binary(family: 0, product: 1)))
    }

    func testAFileTooShortToHoldTheIdsIsRefused() throws {
        let url = directory.appendingPathComponent("short.typ")
        try FileTools.write(Data([0x5B, 0x00] + TypInfo.signature), to: url)
        XCTAssertNil(TypInfo.read(url))
        XCTAssertNil(TypInfo.read(directory.appendingPathComponent("absent.typ")))
    }

    // MARK: mkgmap's own TYP source

    func testATextStyleIsReadFromItsFIDAndProductCode() throws {
        let info = try XCTUnwrap(
            TypInfo.read(
                try text(
                    """
                    [_id]
                    ProductCode=3
                    FID=6324
                    CodePage=1251
                    [end]
                    """
                )
            )
        )
        XCTAssertEqual(info.familyID, 6324)
        XCTAssertEqual(info.productID, 3)
        XCTAssertFalse(info.isBinary)
    }

    func testTheKeysAreReadWhateverTheirCaseAndSpacing() throws {
        let info = try XCTUnwrap(TypInfo.read(try text("  fid  =  6324  \nproductcode=2\n")))
        XCTAssertEqual(info.familyID, 6324)
        XCTAssertEqual(info.productID, 2)
    }

    func testACommentAfterTheValueIsNotPartOfIt() throws {
        let info = try XCTUnwrap(TypInfo.read(try text("FID=6324 ; the family\nProductCode=1\n")))
        XCTAssertEqual(info.familyID, 6324)
    }

    func testATextStyleWithoutAFamilyIsRefused() throws {
        XCTAssertNil(TypInfo.read(try text("[_id]\nProductCode=1\nCodePage=1252\n[end]")))
        XCTAssertNil(TypInfo.read(try text("nothing that looks like a style at all")))
    }

    func testAMissingProductCodeMeansTheFirstProduct() throws {
        XCTAssertEqual(TypInfo.read(try text("FID=6324\n"))?.productID, 1)
        XCTAssertEqual(TypInfo.read(try text("FID=6324\nProductCode=abc\n"))?.productID, 1)
    }

    func testTheFileIsChosenByItsExtensionNotByGuessing() throws {
        // Text read as binary, or the reverse, gives a random family id.
        let asText = try text("FID=6324\n", name: "style.txt")
        XCTAssertEqual(TypInfo.read(asText)?.isBinary, false)
        let asBinary = try binary(family: 6324, product: 1, name: "style.typ")
        XCTAssertEqual(TypInfo.read(asBinary)?.isBinary, true)
    }

    func testTheIdentityMayFollowALongComment() throws {
        let comment = String(repeating: "; a line of a licence\n", count: 500)
        let file = directory.appendingPathComponent("long.txt")
        try FileTools.write(comment + "[_id]\nFID=6324\nProductCode=7\n[end]\n[_polygon]\nFID=9\n[end]\n", to: file)
        let found = try XCTUnwrap(TypInfo.read(file))
        XCTAssertEqual([found.familyID, found.productID], [6324, 7])
    }

    /// A section inside `[_comments]` is text.
    func testAnIdentityInsideACommentIsNotTheOneOfTheStyle() throws {
        let licence = String(repeating: "a line of a licence\n", count: 250)
        let file = try text("[_comments]\n" + licence + "[_id]\nFID=1\n[end]\n[_id]\nFID=6324\n[end]\n")
        XCTAssertEqual(TypInfo.read(file)?.familyID, 6324)
    }
}
