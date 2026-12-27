import XCTest

@testable import kmap

final class RoadNodesTests: PBFTestCase {
    private func nodes(_ wanted: [Int64], _ slice: Range<Int64>) throws -> RoadNodes {
        try RoadNodes(wanted, from: PBFReader(url: path()), slice: slice)
    }

    func testThePlacesAndTheEndsOfAFileAreFound() throws {
        let writer = try PBFWriter(to: path())
        for first in stride(from: Int64(1), through: 91, by: 10) {
            writer.nodes(
                (first..<(first + 10)).map { id in
                    let tags = id % 20 == 5 ? [("noexit", "yes")] : id % 20 == 7 ? [("barrier", "gate")] : []
                    return PBFNode(id: id, lat: Double(id) / 10, lon: 0, tags: tags)
                }
            )
        }
        try writer.finish()
        let found = try nodes([3, 50, 200], 60..<80)
        XCTAssertEqual(found.places.place(of: 3)?.lat, 0.3)
        XCTAssertEqual(found.places.place(of: 50)?.lat, 5)
        XCTAssertNil(found.places.place(of: 200))
        XCTAssertEqual(found.noExit, [5, 25, 45, 65, 85])
        XCTAssertEqual(found.gates, [7, 27, 47, 67, 87])
    }

    func testTheFirstFreeIDIsAboveThoseOfItsSlice() throws {
        let writer = try PBFWriter(to: path())
        writer.nodes([1, 60, 62, 80, .max].map { PBFNode(id: $0, lat: 0, lon: 0, tags: []) })
        try writer.finish()
        XCTAssertEqual(try nodes([], 60..<80).freeID, 63)
        XCTAssertEqual(try nodes([], 10..<20).freeID, 10)
        XCTAssertEqual(try nodes([5, 12, 70, 90], 60..<80).freeID, 71)
    }
}
