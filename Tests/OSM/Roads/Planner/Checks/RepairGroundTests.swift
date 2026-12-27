import XCTest

@testable import kmap

final class RepairGroundTests: XCTestCase {
    private let post = 1.0 / Double(HGTFixture.side - 1)

    /// Rows of 1 height each, from the north. The line is of 2 rows, over row 1800.
    private func blockage(
        eastward: Bool = false,
        metres: Double = 30,
        _ height: (Int) -> Int16
    ) throws -> RepairBlockage? {
        let folder = try scratchFolder()
        try HGTFixture.rowConstant(at: folder.appendingPathComponent("N44E033.hgt"), height)
        let p = (lat: 44.5 + (eastward ? 0 : post), lon: 33.5)
        let q = eastward ? (lat: 44.5, lon: 33.5 + post) : (lat: 44.5 - post, lon: 33.5)
        return RepairGround(terrain: Terrain(directory: folder)).between(p, q, metres: metres)
    }

    func testLevelGroundAllowsAJoin() throws {
        XCTAssertNil(try blockage { _ in 300 })
    }

    func testAnEndFarAboveTheOtherIsACliff() throws {
        let cliff = try blockage { $0 < 1800 ? 310 : 300 }
        XCTAssertEqual(cliff?.word, "drop")
        XCTAssertEqual(cliff?.height, 10)
    }

    func testGroundThatSinksBetweenTheEndsIsARavine() throws {
        let ravine = try blockage { $0 == 1800 ? 293 : 300 }
        XCTAssertEqual(ravine?.kind, .ravine)
        XCTAssertEqual(ravine?.word, "ravine")
        XCTAssertEqual(ravine?.height, 7)
        XCTAssertNil(try blockage { $0 == 1800 ? 295 : 300 })
        XCTAssertNil(try blockage { $0 == 1800 ? 295 : $0 < 1800 ? 304 : 300 }, "below the lower end")
    }

    /// The 2 ends are at 1 height.
    func testALineAcrossASteepFaceIsOnACliff() throws {
        let face = try blockage(eastward: true) { Int16(2000 - max(-20, min(20, $0 - 1800)) * 60) }
        XCTAssertEqual(face?.kind, .cliff)
        XCTAssertEqual(face?.word, "face")
        XCTAssertNil(try blockage(eastward: true) { Int16(2000 - max(-20, min(20, $0 - 1800)) * 20) })
    }

    func testTheElevationIsTooCoarseForAShortGap() throws {
        XCTAssertNil(try blockage(metres: 2) { $0 < 1800 ? 310 : 300 })
        XCTAssertNotNil(try blockage(metres: 2.1) { $0 < 1800 ? 310 : 300 })
    }
}
