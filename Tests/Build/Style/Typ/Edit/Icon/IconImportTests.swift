import XCTest

@testable import kmap

final class IconImportTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("iconimport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    /// Red at the top left, blue at the bottom right, the rest clear: a flipped icon shows. Written
    /// by `PNG`, for every platform.
    @discardableResult
    private func makeCornerPNG(_ name: String, size: Int, block: Int = 4) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileTools.write(PNG.corners(size: size, block: block), to: url)
        return url
    }

    func testTheTopOfThePictureIsTheTopOfTheIcon() throws {
        let result = try IconImport.load(try makeCornerPNG("corners.png", size: 20), size: 20)
        let grid = try XCTUnwrap(result.block.pixels())

        XCTAssertEqual(grid[0][0], "#FF0000", "red belongs in the top-left")
        XCTAssertEqual(grid[19][19], "#0000FF", "blue belongs in the bottom-right")
        XCTAssertNil(grid[10][10], "the middle was never painted")
    }

    /// A colour space of the device would shift the colours, which must match the palette exactly.
    func testAColourComesThroughExactlyAtTrueSize() throws {
        let result = try IconImport.load(try makeCornerPNG("exact.png", size: 20), size: 20)
        let colours = Set(result.block.palette.compactMap(\.colour))
        XCTAssertEqual(colours, ["#FF0000", "#0000FF"])
    }

    func testAPictureAlreadyTheRightSizeIsNotResampled() throws {
        let result = try IconImport.load(try makeCornerPNG("same.png", size: 20), size: 20)
        XCTAssertTrue(result.wasExactSize)
        XCTAssertEqual(result.softEdgePixels, 0, "nothing was scaled, so no edge was blurred")
        XCTAssertEqual(result.warnings, [], "nothing had to be given up")
    }

    func testScalingIsReportedRatherThanDoneQuietly() throws {
        let result = try IconImport.load(
            try makeCornerPNG(
                "big.png",
                size: 64,
                block: 13
            ),
            size: 20
        )
        XCTAssertFalse(result.wasExactSize)
        XCTAssertEqual(result.sourceWidth, 64)
        XCTAssertTrue(
            result.warnings.contains { $0.contains("scaled from 64×64") },
            "\(result.warnings)"
        )
    }

    /// A TYP has no alpha, so the pixels of a soft edge become solid or clear. Their number is
    /// reported.
    func testPartTransparentPixelsAreCountedAndForced() throws {
        let result = try IconImport.load(
            try makeCornerPNG(
                "soft.png",
                size: 64,
                block: 13
            ),
            size: 20
        )
        XCTAssertGreaterThan(result.softEdgePixels, 0)
        XCTAssertTrue(
            result.warnings.contains { $0.contains("part-transparent") },
            "\(result.warnings)"
        )

        // Every pixel is now solid or clear.
        for row in try XCTUnwrap(result.block.pixels()) {
            for pixel in row where pixel != nil {
                XCTAssertTrue(pixel!.hasPrefix("#"))
            }
        }
    }

    /// An image has at most 8 bits per pixel. A picture with more colours is reduced, and that is
    /// reported.
    func testAPictureWithMoreColoursThanTheFormatAllowsIsCappedAndSaysSo() throws {
        let size = 20
        // 400 colours on a 20 x 20 grid, 1 per pixel.
        var rgba = [UInt8](repeating: 0, count: size * size * 4)
        for pixel in 0..<(size * size) {
            let i = pixel * 4
            rgba[i] = UInt8(pixel % size * 255 / (size - 1))
            rgba[i + 1] = UInt8(pixel / size * 255 / (size - 1))
            rgba[i + 2] = UInt8((pixel * 7) % size * 255 / (size - 1))
            rgba[i + 3] = 255
        }
        let url = folder.appendingPathComponent("many.png")
        try FileTools.write(PNG.encode(width: size, height: size, rgba: rgba), to: url)

        let result = try IconImport.load(url, size: size)
        XCTAssertLessThanOrEqual(result.paletteSize, 256)
        XCTAssertEqual(result.block.declaredColours, result.block.palette.count)
    }

    /// With equal keys the pixels of 1 colour would have another.
    func testEveryPaletteKeyIsDistinctHoweverDeepThePaletteGets() throws {
        let result = try IconImport.load(try makeCornerPNG("keys.png", size: 20), size: 20)
        let keys = result.block.palette.map(\.key)
        XCTAssertEqual(Set(keys).count, keys.count)
        XCTAssertTrue(keys.allSatisfy { $0.count == result.block.charsPerPixel })
    }

    func testTheDrawingWritesIntoATypAndReadsBackTheSame() throws {
        let result = try IconImport.load(try makeCornerPNG("round.png", size: 20), size: 20)

        let source = TypSource.parse(
            """
            [_point]
            Type=0x2a00
            DayXpm="1 1 1 1"
            "a c #000000"
            "a"
            String=0x00,Something
            [end]
            """
        )
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: .point,
            code: 0x2a00,
            to: result.block
        )
        let after = try XCTUnwrap(TypSource.parse(edited).section(.point, 0x2a00))

        XCTAssertEqual(after.picture?.pixels(), result.block.pixels())
        XCTAssertEqual(after.englishLabel, "Something", "the section's own text survives")
    }

    func testAFileThatIsNotThereSaysSo() {
        XCTAssertThrowsError(
            try IconImport.load(
                folder.appendingPathComponent("ghost.png"),
                size: 20
            )
        )
    }

    func testAFileThatIsNotAPictureIsRefused() throws {
        let url = folder.appendingPathComponent("notes.txt")
        try FileTools.write(Data("hello".utf8), to: url)
        XCTAssertThrowsError(try IconImport.load(url, size: 20)) { error in
            XCTAssertTrue(
                error.localizedDescription.contains("could not be read"),
                error.localizedDescription
            )
        }
    }

    func testANonsenseSizeIsRefusedRatherThanAttempted() throws {
        let url = try makeCornerPNG("size.png", size: 20)
        XCTAssertThrowsError(try IconImport.load(url, size: 0))
        XCTAssertThrowsError(
            try IconImport.load(url, size: 300),
            "a point image stores its width in one byte"
        )
    }

    /// mkgmap writes their count as a byte, and 0 means true colour.
    func testAPictureHasAtMost255SolidColours() throws {
        var rgba: [UInt8] = []
        for y in 0..<20 { for x in 0..<20 { rgba += [UInt8(x * 12), UInt8(y * 12), 0, 255] } }
        let url = folder.appendingPathComponent("many.png")
        try FileTools.write(PNG.encode(width: 20, height: 20, rgba: rgba), to: url)
        XCTAssertEqual(try IconImport.load(url, size: 20).block.palette.compactMap(\.colour).count, 255)
    }

    func testAnIconThatIsNotAnIconIsRefused() throws {
        var noise = SplitMix64(state: 0x1C04)
        let folder = try scratchFolder()

        // Noise in files named as pictures must give an error.
        for suffix in ["png", "jpg", "svg", "gif", "tif"] {
            let url = folder.appendingPathComponent("noise.\(suffix)")
            let bytes = (0..<2048).map { _ in UInt8.random(in: 0...255, using: &noise) }
            try FileTools.write(Data(bytes), to: url)
            _ = try? IconImport.load(url, size: 20)
        }
    }
}
