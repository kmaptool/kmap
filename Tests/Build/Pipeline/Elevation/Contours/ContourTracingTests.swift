import XCTest

@testable import kmap

final class ContourTracingTests: XCTestCase {
    /// A cell's id range follows its number; from 10000 its name sorts elsewhere.
    func testContourFilesGoInByCellNumber() {
        let names = ["contour10000.osm.pbf", "contour0002.osm.pbf", "contour9999.osm.pbf", "contour1001.osm.pbf"]
        let sorted = ContourTracing.byCell(names.map { URL(fileURLWithPath: "/work/contours/" + $0) })
        XCTAssertEqual(
            sorted.map(\.lastPathComponent),
            ["contour0002.osm.pbf", "contour1001.osm.pbf", "contour9999.osm.pbf", "contour10000.osm.pbf"]
        )
    }
}
