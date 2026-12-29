import XCTest

@testable import kmap

final class RasterTests: XCTestCase {
    func testAPngComesBackWithItsCornersWhereTheyWerePut() throws {
        let data = PNG.corners(size: 8, block: 2)
        let image = try XCTUnwrap(Raster.decode(Array(data)))
        XCTAssertEqual(image.width, 8)
        XCTAssertEqual(image.height, 8)
        XCTAssertEqual(image[0, 0].r, 255, "red in the top-left")
        XCTAssertEqual(image[0, 0].b, 0)
        XCTAssertEqual(image[7, 7].b, 255, "blue in the bottom-right")
        XCTAssertEqual(image[7, 7].r, 0)
        XCTAssertEqual(image[4, 4].a, 0, "the middle was never painted")
    }

    func testAColourIsNotColourManagedOnTheWayIn() {
        // In a device colour space #FF0000 would be #FF2600, which is not in the palette.
        let data = PNG.encode(width: 1, height: 1, rgba: [255, 0, 0, 255])
        let image = Raster.decode(Array(data))
        XCTAssertEqual(image?.rgba, [255, 0, 0, 255])
    }

    func testSomethingThatIsNotAPictureIsRefused() {
        XCTAssertNil(Raster.decode(Array("hello, this is not a picture".utf8)))
        XCTAssertNil(Raster.decode([]))
        XCTAssertNil(Raster.decode([0x89, 0x50, 0x4E, 0x47]), "a signature and nothing after it")
    }

    func testATruncatedPngIsRefusedRatherThanHalfDecoded() {
        let data = Array(PNG.corners(size: 16, block: 4))
        XCTAssertNil(Raster.decode(Array(data.prefix(data.count / 2))))
    }
}
