import XCTest

@testable import kmap

final class GroundSharesTests: GroundTestCase {
    func testAPointCountsForTheFirstExtractHoldingIt() throws {
        let all = try index()
        let pair = [try XCTUnwrap(all.region("enclave")), try XCTUnwrap(all.region("district"))]
        let ground = drawn([[60, 50, 80, 60]])
        let smallestFirst = GroundShares(drawn: ground).stances(of: pair)
        XCTAssertEqual(smallestFirst.map(\.share).reduce(0, +), 1, accuracy: 1e-9)
        XCTAssertEqual(smallestFirst[0].share, 0.005, accuracy: 0.001)
        let biggestFirst = GroundShares(drawn: ground).stances(of: pair.reversed())
        XCTAssertEqual(biggestFirst[0].share, 1, accuracy: 1e-9)
        XCTAssertEqual(biggestFirst[1].share, 0, "the district took the enclave's ground first")
        XCTAssertEqual(biggestFirst[1].whole, 0.005, accuracy: 0.001)
        XCTAssertEqual(biggestFirst[1].inside, 0, "and left it no ground of its own")
        XCTAssertEqual(GroundShares(drawn: ground).stance(of: pair[1]).share, 1, accuracy: 1e-9)
        XCTAssertEqual(GroundShares(drawn: ground).share(on: pair), 1, accuracy: 1e-9)
        XCTAssertEqual(GroundShares(drawn: ground).share(on: [pair[0]]), 0.005, accuracy: 0.001)
    }

    /// The share is of the data, not of the ground the tiles span: Andorra and Monaco share 1 tile
    /// stretched over the south of France.
    func testTheShareIsTheDataAnExtractHolds() throws {
        let img = try map([
            (
                "63000001", "TRE",
                TreFixture.tre(
                    bounds: BBox(minLon: 1.4, minLat: 42.4, maxLon: 7.6, maxLat: 43.8),
                    detail: [
                        .init(lon: 1.55, lat: 42.55, halfLon: 0.002, halfLat: 0.002, bytes: 900),
                        .init(lon: 7.42, lat: 43.73, halfLon: 0.002, halfLat: 0.002, bytes: 100)
                    ]
                )
            )
        ])
        func ground(_ name: String, _ b: [Double]) -> Region {
            let box = BBox(minLon: b[0], minLat: b[1], maxLon: b[2], maxLat: b[3])
            return Region(id: name, name: name, parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
        }
        let andorra = ground("andorra", [1.4, 42.4, 1.8, 42.7]), monaco = ground("monaco", [7.40, 43.72, 7.44, 43.76])
        let drawn = DrawnGround(of: img)
        XCTAssertEqual(GroundShares(drawn: drawn).share(on: [andorra]), 0.9, accuracy: 1e-9)
        XCTAssertEqual(GroundShares(drawn: drawn).share(on: [andorra, monaco]), 1, accuracy: 1e-9)
        XCTAssertEqual(GroundShares(drawn: drawn).share(on: [ground("between", [4, 42.8, 5, 43.4])]), 0)
        XCTAssertEqual(GroundShares(drawn: drawn).share(on: []), 0)
    }
}
