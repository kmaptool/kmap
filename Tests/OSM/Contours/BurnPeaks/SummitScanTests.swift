import XCTest

@testable import kmap

final class SummitScanTests: PBFTestCase {
    /// The blocks end in any order, and the first of 2 summits in a cell is reported.
    func testTheOrderIsThatOfThePlaces() throws {
        for (name, lats) in [("a", [44.9, 44.1]), ("b", [44.5])] {
            try written(to: path(name)) { writer in
                writer.nodes(
                    lats.enumerated().map {
                        PBFNode(id: Int64($0 + 1), lat: $1, lon: 34, tags: [("natural", "peak"), ("ele", "900")])
                    }
                )
            }
        }
        for files in [["a", "b"], ["b", "a"]] {
            let lats = try SummitScan.summits(in: files.map { path($0) }).map(\.lat)
            XCTAssertEqual(lats.map { ($0 * 10).rounded() / 10 }, [44.1, 44.5, 44.9])
        }
    }
}
