import XCTest

@testable import kmap

final class CoastIndexTests: XCTestCase {
    private let cell = DegreeCell(lat: 44, lon: -1)

    /// Each of the 4 tiles of the cell with its ground.
    private func index(_ grounds: [String]) -> CoastIndex {
        let lines = zip(CoastTile.over(cell), grounds).map { "\($0.north << 15)_\($0.east << 15);\($1)" }
        return CoastIndex(Array(lines.joined(separator: "\r\n").utf8), over: [cell])
    }

    func testOnlySeaHasNoShores() {
        XCTAssertEqual(index(["sea", "sea", "sea", "sea"]).shores(of: cell), [])
        XCTAssertEqual(index(["sea", "a.pbf", "sea", "b.pbf"]).shores(of: cell), ["a.pbf", "b.pbf"])
        XCTAssertNil(index(["sea", "a.pbf", "sea", "land"]).shores(of: cell))
    }

    /// It is no sea: the index may be cut short.
    func testATileThatIsNotListedIsNotKnown() {
        XCTAssertNil(index(["sea", "sea", "sea"]).shores(of: cell))
        XCTAssertNil(CoastIndex([], over: [cell]).shores(of: cell))
    }
}
