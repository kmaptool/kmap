import XCTest

@testable import kmap

final class BarrierOutlinesTests: PBFTestCase {
    private func outlines(of way: Int64, _ key: String, _ value: String) throws -> BarrierOutlines {
        let url = path("\(value).osm.pbf")
        try written(to: url) { writer in
            let member = PBFMember(kind: 1, ref: way, role: "outer")
            writer.relations([PBFRelation(id: 1, members: [member], tags: [("type", "multipolygon"), (key, value)])])
        }
        var found = BarrierOutlines()
        try PBFReader(url: url).read(into: &found)
        return found
    }

    /// The relations of a way may be in blocks read by 2 cores.
    func testTheStrongestKindStandsWhicheverPartHasIt() throws {
        let plaza = try outlines(of: 7, "highway", "pedestrian"), fence = try outlines(of: 7, "barrier", "fence")
        for (first, second) in [(plaza, fence), (fence, plaza)] {
            var (whole, part) = (first, second)
            whole.absorb(&part)
            XCTAssertEqual(whole.kinds, [7: .minor])
            XCTAssertTrue(part.kinds.isEmpty)
        }
    }
}
