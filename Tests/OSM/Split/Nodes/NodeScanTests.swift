import XCTest

@testable import kmap

final class NodeScanTests: XCTestCase {
    private let side = MapUnits.grain * 4

    private func scan(_ points: [(lat: Int32, lon: Int32)]) -> NodeScan {
        let areas = [
            TileArea(minLat: 0, minLon: 0, maxLat: side, maxLon: side),
            TileArea(minLat: 0, minLon: side, maxLat: side, maxLon: side * 2)
        ]
        var scan = NodeScan(lookup: AreaLookup(areas: areas))
        for (index, point) in points.enumerated() {
            scan.node(
                id: Int64(index + 1),
                lat: MapUnits.degrees(point.lat),
                lon: MapUnits.degrees(point.lon),
                tags: [],
                block: OSMBlock()
            )
        }
        return scan
    }

    func testEveryNodeHasAValueAndTheFewToBeNamedAreListed() {
        let middle = side / 2
        let scan = scan([
            (middle, middle), (middle, side), (middle, side - 5), (-side, middle), (middle, side - 9),
            (middle, side + 5)
        ])
        XCTAssertEqual(scan.ids, Array(1...6))
        XCTAssertEqual(
            scan.values,
            [0, AreaNames.outside, AreaNames.outside, AreaNames.outside(on: .south)]
                + [AreaNames.outside, AreaNames.outside]
        )
        XCTAssertEqual(scan.shared.map(\.at), [1], "on the line")
        XCTAssertEqual(scan.shared.first?.areas.sorted, [0, 1])
        XCTAssertEqual(scan.banded.map(\.at), [2, 4, 5], "beside it")
        XCTAssertEqual(scan.banded.map(\.band), [0, 0, 1], "a band is listed once")
        XCTAssertEqual(scan.bands.map(\.strict.sorted), [[0], [1]])
        XCTAssertEqual(scan.bands.map(\.shape.sorted), [[0, 1], [0, 1]])
    }

    func testAClearedScanStartsOver() {
        let middle = side / 2
        var scan = scan([(middle, side), (middle, side - 5), (middle, side + 5)])
        scan.clear()
        XCTAssertTrue(scan.ids.isEmpty && scan.values.isEmpty && scan.shared.isEmpty)
        XCTAssertTrue(scan.banded.isEmpty && scan.bands.isEmpty)
        scan.node(id: 9, lat: MapUnits.degrees(middle), lon: MapUnits.degrees(side + 5), tags: [], block: OSMBlock())
        XCTAssertEqual(scan.banded.map(\.band), [0])
        XCTAssertEqual(scan.bands.map(\.strict.sorted), [[1]])
    }
}
