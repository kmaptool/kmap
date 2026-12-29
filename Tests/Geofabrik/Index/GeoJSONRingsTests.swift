import XCTest

@testable import kmap

final class GeoJSONRingsTests: XCTestCase {
    private func feature(
        id: String,
        name: String,
        parent: String? = nil,
        pbf: String? = nil,
        geometry: Any? = nil
    ) -> [String: Any] {
        var properties: [String: Any] = ["id": id, "name": name]
        if let parent { properties["parent"] = parent }
        if let pbf { properties["urls"] = ["pbf": pbf] }
        var out: [String: Any] = ["properties": properties]
        if let geometry {
            out["geometry"] = ["type": "Polygon", "coordinates": geometry]
        }
        return out
    }

    /// An array of [lon, lat] pairs.
    private func ring(_ points: [(Double, Double)]) -> [[Double]] {
        points.map { [$0.0, $0.1] }
    }

    private func index(_ features: [[String: Any]]) throws -> RegionIndex {
        let data = try JSONSerialization.data(withJSONObject: ["features": features])
        let index = RegionIndex()
        try index.parse(data)
        return index
    }

    private func box(
        _ minLon: Double,
        _ minLat: Double,
        _ maxLon: Double,
        _ maxLat: Double
    ) -> BBox {
        BBox(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat)
    }

    func testAPolygonBecomesOneBoxAroundIt() throws {
        let smallRegion = feature(
            id: "continent/small-region",
            name: "Small Region",
            parent: "continent",
            pbf: "https://download.geofabrik.de/continent/small-region-latest.osm.pbf",
            geometry: [
                ring([
                    (5.7, 49.4), (6.5, 49.4), (6.5, 50.2),
                    (5.7, 50.2), (5.7, 49.4)
                ])
            ]
        )
        let parsed = try index([feature(id: "continent", name: "Continent"), smallRegion])
        let region = try XCTUnwrap(parsed.region("continent/small-region"))
        XCTAssertEqual(region.boxes.count, 1)
        XCTAssertEqual(region.bbox, box(5.7, 49.4, 6.5, 50.2))
        XCTAssertEqual(region.demTileCount, 1 * 1 * 0 + box(5.7, 49.4, 6.5, 50.2).demTileCount)
    }

    func testAMultiPolygonKeepsABoxPerRing() throws {
        // A MultiPolygon has its rings 1 level deeper than a Polygon.
        let multi: [String: Any] = [
            "properties": ["id": "x/islands", "name": "Islands"],
            "geometry": [
                "type": "MultiPolygon",
                "coordinates": [
                    [ring([(0, 0), (1, 0), (1, 1), (0, 1), (0, 0)])],
                    [ring([(10, 10), (11, 10), (11, 11), (10, 11), (10, 10)])]
                ]
            ]
        ]
        let region = try XCTUnwrap(try index([multi]).region("x/islands"))
        XCTAssertEqual(region.boxes.count, 2)
        XCTAssertTrue(region.boxes.contains(box(0, 0, 1, 1)))
        XCTAssertTrue(region.boxes.contains(box(10, 10, 11, 11)))
        XCTAssertEqual(region.bbox, box(0, 0, 11, 11))
    }

    func testARegionReachingAcrossTheDateLineIsNotOneBoxRoundTheWorld() throws {
        // With rings on both sides of 180 deg 1 box would be around the globe.
        let antimeridian: [String: Any] = [
            "properties": ["id": "continent/antimeridian-region", "name": "Antimeridian Region"],
            "geometry": [
                "type": "MultiPolygon",
                "coordinates": [
                    [
                        ring([
                            (177, -19), (180, -19), (180, -16),
                            (177, -16), (177, -19)
                        ])
                    ],
                    [
                        ring([
                            (-180, -19), (-178, -19), (-178, -16),
                            (-180, -16), (-180, -19)
                        ])
                    ]
                ]
            ]
        ]
        let region = try XCTUnwrap(
            try index([antimeridian])
                .region("continent/antimeridian-region")
        )
        XCTAssertEqual(region.boxes.count, 2)
        XCTAssertEqual(region.demTileCount, 3 * 3 + 2 * 3)
        XCTAssertEqual(region.bbox, box(-180, -19, 180, -16))
        XCTAssertLessThan(region.demTileCount, region.bbox.demTileCount / 20)
    }

    func testAntarcticaStaysOneRectangleFromEdgeToEdge() throws {
        // 1 ring over all longitudes has no empty stretch.
        let fullWidth = feature(
            id: "full-width-region",
            name: "Full Width Region",
            geometry: [
                ring([
                    (-180, -90), (180, -90), (180, -60),
                    (-180, -60), (-180, -90)
                ])
            ]
        )
        let region = try XCTUnwrap(try index([fullWidth]).region("full-width-region"))
        XCTAssertEqual(region.boxes.count, 1)
        XCTAssertEqual(region.boxes[0], box(-180, -90, 180, -60))
        XCTAssertGreaterThan(region.demTileCount, 0)
    }

    func testAPointOffTheGlobeIsLeftOut() throws {
        let ring: [[Double]] = [[1, 42], [1e10, 42], [2, 42], [2, 91], [2, 43], [-181, 43], [1, 42]]
        var bad = feature(id: "bad", name: "Bad")
        bad["geometry"] = ["type": "Polygon", "coordinates": [ring]]
        let region = try XCTUnwrap(try index([bad]).region("bad"))
        XCTAssertEqual(region.boxes, [box(1, 42, 2, 43)])
        XCTAssertEqual(region.rings.first?.points.count, 4)
        bad["geometry"] = ["type": "Polygon", "coordinates": [[[180, -90], [-180, 90]]]]
        XCTAssertEqual(try index([bad]).region("bad")?.boxes, [box(-180, -90, 180, 90)], "its edges are on it")
    }

    func testARegionWithNoGeometryIsKeptWithNoCoverage() throws {
        // A group of regions has no outline, but its children need it.
        let region = try XCTUnwrap(
            try index([feature(id: "continent", name: "Continent")])
                .region("continent")
        )
        XCTAssertFalse(region.bbox.isValid)
        XCTAssertTrue(region.boxes.isEmpty)
        XCTAssertEqual(region.demTileCount, 0)
    }

    func testCoordinatesArrivingAsNSNumberAreReadTheSameAsDoubles() throws {
        // JSONSerialization gives whole numbers as NSNumber, not Double.
        let whole: [String: Any] = [
            "properties": ["id": "x/whole", "name": "Whole"],
            "geometry": [
                "type": "Polygon",
                "coordinates": [[[5, 49], [7, 49], [7, 51], [5, 51], [5, 49]]]
            ]
        ]
        let region = try XCTUnwrap(try index([whole]).region("x/whole"))
        XCTAssertEqual(region.bbox, box(5, 49, 7, 51))
    }
}
