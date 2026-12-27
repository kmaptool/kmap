import XCTest

@testable import kmap

final class VenueGridTests: XCTestCase {
    private func square(_ x: Double, _ y: Double, _ side: Double) throws -> VenueArea {
        let ring = [(x, y), (x + side, y), (x + side, y + side), (x, y + side), (x, y)].map { (x: $0.0, y: $0.1) }
        return try XCTUnwrap(VenueArea(id: .way(1), seen: 0, venue: Venue(tag: "a", name: ""), rings: [ring]))
    }

    private func candidates(_ grid: VenueGrid, _ point: (x: Double, y: Double)) -> [Int] {
        var found: [Int] = []
        grid.candidates(at: point) { found.append($0) }
        return found
    }

    /// From a shed to a park, with each area found once.
    func testEveryAreaOverAPointIsACandidate() throws {
        var numbers = SplitMix64(state: 11)
        let areas = try (0..<300).map { _ in
            try square(
                .random(in: -500...500, using: &numbers),
                .random(in: -500...500, using: &numbers),
                pow(2, .random(in: -3...9, using: &numbers))
            )
        }
        let grid = VenueGrid(areas)
        var all = 0
        for _ in 0..<500 {
            let point = (
                x: Double.random(in: -600...900, using: &numbers), y: Double.random(in: -600...900, using: &numbers)
            )
            let found = candidates(grid, point)
            XCTAssertEqual(found.count, Set(found).count)
            XCTAssertTrue(Set(found).isSuperset(of: areas.indices.filter { areas[$0].contains(point) }))
            all += found.count
        }
        XCTAssertLessThan(all, 500 * areas.count / 4)
    }

    func testFewAreasAreAllCandidates() throws {
        XCTAssertEqual(candidates(VenueGrid([try square(0, 0, 1), try square(5, 5, 1)]), (100, 100)), [0, 1])
    }
}
