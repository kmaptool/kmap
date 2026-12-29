import XCTest

@testable import kmap

final class ImgFamiliesTests: XCTestCase {
    func testTheFamiliesAreOfTheTilesAndTheProducts() {
        let list = ImgFixture.listBody(family: 6324, product: 1) + ImgFixture.listBody(family: 53020, product: 4)
        XCTAssertEqual(ImgFamilies.families(in: list), [6324, 53020])
    }

    func testEitherRecordAloneGivesTheFamily() {
        for kind in ["L", "F"] {
            XCTAssertEqual(ImgFamilies.families(in: Array(kind.utf8) + [4, 0, 1, 0, 0xB4, 0x18]), [6324], kind)
        }
        XCTAssertEqual(ImgFamilies.families(in: Array("V".utf8) + [4, 0, 1, 0, 0xB4, 0x18]), [])
    }

    func testAListCutShortIsReadToItsEnd() {
        let list = ImgFixture.listBody(family: 6324, product: 1)
        for count in 0..<list.count {
            let found = ImgFamilies.families(in: Array(list.prefix(count)))
            XCTAssertEqual(found, count < 7 ? [] : [6324], "\(count)")
        }
    }

    func testAMapWithoutAListHasNone() throws {
        let tile = [("63240001", "TRE", [UInt8](repeating: 1, count: 10))]
        let map = try ImgFixture.container(tile, into: try scratchFolder())
        XCTAssertNil(ImgFamilies.of(map, files: ImgContainer.directory(of: map)))
    }
}
