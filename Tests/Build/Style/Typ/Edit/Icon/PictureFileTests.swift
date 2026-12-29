import XCTest

@testable import kmap

final class PictureFileTests: XCTestCase {
    private func file(_ name: String, _ data: Data) throws -> URL {
        let url = try scratchFolder().appendingPathComponent(name)
        try FileTools.write(data, to: url)
        return url
    }

    func testAPictureIsReadInItsOwnSize() throws {
        let picture = PictureFile.read(try file("a.png", PNG.corners(size: 20, block: 4)), wanted: 32)
        XCTAssertEqual([picture?.bitmap.width, picture?.nominal.width], [20, 20])
    }

    func testATextIsNoPicture() throws {
        XCTAssertNil(PictureFile.read(try file("a.png", Data("text".utf8)), wanted: 20))
    }

    #if canImport(AppKit)
    /// The left half red, the right half clear.
    func testAVectorDrawingIsDrawnInTheWantedSize() throws {
        let drawing = """
            <svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">
            <rect width="32" height="64" fill="#FF0000"/></svg>
            """
        let picture = try XCTUnwrap(PictureFile.read(try file("a.svg", Data(drawing.utf8)), wanted: 20))
        XCTAssertEqual([picture.nominal.width, picture.nominal.height], [64, 64])
        XCTAssertEqual([picture.bitmap.width, picture.bitmap.height], [20, 20])
        let row = Array(picture.bitmap.rgba[(10 * 20 * 4)..<(11 * 20 * 4)])
        XCTAssertEqual(Array(row[0..<4]), [255, 0, 0, 255])
        XCTAssertEqual(row[19 * 4 + 3], 0)
    }
    #endif
}
