import XCTest

@testable import kmap

final class RegionRingTests: XCTestCase {
    private func region(_ rings: [[(lon: Double, lat: Double)]], boxes: [BBox]? = nil) -> Region {
        let around = rings.map { ring -> BBox in
            var box = BBox.empty
            for vertex in ring { box.extend(lon: vertex.lon, lat: vertex.lat) }
            return box
        }
        var all = BBox.empty
        for box in boxes ?? around {
            all.extend(lon: box.minLon, lat: box.minLat)
            all.extend(lon: box.maxLon, lat: box.maxLat)
        }
        return Region(
            id: "r",
            name: "r",
            parentID: nil,
            pbfURL: nil,
            bbox: all,
            boxes: boxes ?? around,
            rings: rings.map(RegionRing.init)
        )
    }

    private func square(
        _ minLon: Double,
        _ minLat: Double,
        _ maxLon: Double,
        _ maxLat: Double
    )
        -> [(lon: Double, lat: Double)]
    {
        [(minLon, minLat), (maxLon, minLat), (maxLon, maxLat), (minLon, maxLat)]
    }

    func testTheAreaIsTheSameWhicheverWayARingRuns() {
        XCTAssertEqual(region([square(0, 0, 10, 30).reversed()]).outlineArea, 5, accuracy: 1e-9)
    }
}
