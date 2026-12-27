import XCTest

@testable import kmap

final class MemberWaysTests: PBFTestCase {
    func testOnlyTheWantedWaysAreKept() throws {
        let writer = try PBFWriter(to: path())
        writer.ways([
            PBFWay(id: 3, refs: [1, 2], tags: []), PBFWay(id: 4, refs: [2, 3], tags: []),
            PBFWay(id: 9, refs: [3, 1, 3], tags: [])
        ])
        try writer.finish()
        var ways = MemberWays(wanted: [3, 9, 12])
        try PBFReader(url: path()).read(into: &ways)
        XCTAssertEqual(ways.found, [3: [1, 2], 9: [3, 1, 3]])
    }
}
