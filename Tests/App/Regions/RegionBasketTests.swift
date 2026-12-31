import XCTest

@testable import kmap

final class RegionBasketTests: XCTestCase {
    private let index = RegionIndex()

    override func setUpWithError() throws {
        let features: [[String: Any]] = [("asia", nil), ("asia/nepal", "asia"), ("asia/india", "asia"), ("sea", nil)]
            .map { (id: String, parent: String?) in
                var properties: [String: Any] = ["id": id, "name": id]
                if id != "sea" { properties["urls"] = ["pbf": "https://x/\(id).osm.pbf"] }
                if let parent { properties["parent"] = parent }
                return ["properties": properties]
            }
        try index.parse(try JSONSerialization.data(withJSONObject: ["features": features]))
    }

    private func region(_ id: String) throws -> Region { try XCTUnwrap(index.region(id)) }

    func testAMarkIsTakenOff() throws {
        var basket = RegionBasket()
        XCTAssertNil(basket.toggle(try region("asia/nepal"), in: index))
        XCTAssertEqual(basket.ids, ["asia/nepal"])
        XCTAssertNil(basket.toggle(try region("asia/nepal"), in: index))
        XCTAssertTrue(basket.isEmpty)
    }

    func testAnOuterRegionReplacesTheMarksInsideIt() throws {
        var basket = RegionBasket()
        _ = basket.toggle(try region("asia/nepal"), in: index)
        _ = basket.toggle(try region("asia/india"), in: index)
        XCTAssertEqual(basket.toggle(try region("asia"), in: index)?.contains("2"), true)
        XCTAssertEqual(basket.ids, ["asia"])
        XCTAssertNotNil(basket.toggle(try region("asia/nepal"), in: index), "already covered")
        XCTAssertEqual(basket.ids, ["asia"])
    }

    func testARegionWithoutAnExtractIsNotMarked() throws {
        var basket = RegionBasket()
        XCTAssertNotNil(basket.toggle(try region("sea"), in: index))
        XCTAssertTrue(basket.isEmpty)
    }
}
