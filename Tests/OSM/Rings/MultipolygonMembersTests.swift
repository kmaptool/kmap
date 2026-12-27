import XCTest

@testable import kmap

final class MultipolygonMembersTests: PBFTestCase {
    /// The ground would be that of the hole.
    func testThereAreNoRingsWhereTheOuterWaysDoNotClose() throws {
        let writer = try PBFWriter(to: path())
        writer.relations([
            PBFRelation(
                id: 5,
                members: [.init(kind: 1, ref: 1, role: "outer"), .init(kind: 1, ref: 2, role: "inner")],
                tags: [("type", "multipolygon"), ("amenity", "school")]
            )
        ])
        try writer.finish()
        var shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &shapes)
        let members = try XCTUnwrap(shapes.multipolygons.first?.members)
        let hole: [Int64] = [7, 8, 9, 7]
        let open = members.rings(from: [1: [1, 2, 3], 2: hole]),
            closed = members.rings(from: [1: [1, 2, 3, 1], 2: hole])
        XCTAssertTrue(open.outers.isEmpty && open.inners.isEmpty)
        XCTAssertEqual(closed.outers.map(Set.init), [[1, 2, 3]])
        XCTAssertEqual(closed.inners.map(Set.init), [[7, 8, 9]])
    }
}
