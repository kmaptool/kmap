import XCTest

@testable import kmap

final class SettlementCheckTests: XCTestCase {
    /// A map with 1 point.
    private func finding(point type: Int) throws -> MapFinding? {
        let detail = [
            FixtureSubdivision(
                lon: 10.5,
                lat: 50.5,
                halfLon: 0.1,
                halfLat: 0.1,
                points: [FixturePoint(type: type, sub: nil, dLon: 0, dLat: 0)]
            )
        ]
        let map = try ImgFixture.container(
            [
                (
                    "63000001", "TRE",
                    TreFixture.tre(bounds: BBox(minLon: 10, minLat: 50, maxLon: 11, maxLat: 51), detail: detail)
                ),
                ("63000001", "RGN", TreFixture.rgn(detail: detail))
            ],
            into: scratchFolder()
        )
        return SettlementCheck.finding(of: map)
    }

    func testATownIsEnough() throws {
        XCTAssertEqual(try finding(point: 0x0B)?.level, .ok)
    }

    func testAMapOfOtherPointsAloneIsWarnedOf() throws {
        XCTAssertEqual(try finding(point: 0x2A)?.level, .warn)
    }

    func testAnUnreadableMapIsNotJudged() throws {
        let map = try scratchFolder().appendingPathComponent("map.img")
        try FileTools.write("text", to: map)
        XCTAssertNil(SettlementCheck.finding(of: map))
    }
}
