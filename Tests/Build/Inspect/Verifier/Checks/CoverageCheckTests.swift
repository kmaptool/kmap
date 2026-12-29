import XCTest

@testable import kmap

final class CoverageCheckTests: XCTestCase {
    private func finding(_ boxes: [BBox]) throws -> MapFinding? {
        let files = boxes.enumerated().map {
            (name: "6300000\($0.offset)", ext: "TRE", body: TreFixture.tre(bounds: $0.element, detail: []))
        }
        let map = try ImgFixture.container(files, into: scratchFolder())
        return CoverageCheck.finding(of: map, files: ImgContainer.directory(of: map))
    }

    func testTilesSideBySideHaveNoHole() throws {
        let found = try XCTUnwrap(
            finding([
                BBox(minLon: 10, minLat: 10, maxLon: 11, maxLat: 12),
                BBox(minLon: 11, minLat: 10, maxLon: 12, maxLat: 12)
            ])
        )
        XCTAssertEqual(found.level, .ok)
        XCTAssertTrue(found.detail.hasPrefix("2 tile(s)"), found.detail)
    }

    func testAHoleFailsWithThePlacesOfTheFirst3() throws {
        let found = try XCTUnwrap(
            finding([
                BBox(minLon: 10, minLat: 10, maxLon: 11, maxLat: 12),
                BBox(minLon: 11, minLat: 10, maxLon: 12, maxLat: 11)
            ])
        )
        XCTAssertEqual(found.level, .fail)
        XCTAssertTrue(found.detail.hasSuffix("at 11.13 11.13, 11.13 11.38, 11.13 11.63"), found.detail)
    }

    func testAMapWithoutTilesIsNotJudged() throws {
        XCTAssertNil(try finding([]))
    }
}
