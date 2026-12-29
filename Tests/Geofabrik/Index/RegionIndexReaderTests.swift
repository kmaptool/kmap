import XCTest

@testable import kmap

final class RegionIndexReaderTests: XCTestCase {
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

    private func index(_ features: [[String: Any]]) throws -> RegionIndex {
        let data = try JSONSerialization.data(withJSONObject: ["features": features])
        let index = RegionIndex()
        try index.parse(data)
        return index
    }

    func testAFileWhereEveryRegionHasAParentIsRefusedRatherThanWalkedForEver() throws {
        // 2 regions that are each other's parent leave no root.
        let data = try JSONSerialization.data(withJSONObject: [
            "features": [
                feature(id: "a", name: "A", parent: "b"),
                feature(id: "b", name: "B", parent: "a")
            ]
        ])
        XCTAssertThrowsError(try RegionIndex().parse(data))
    }

    func testAFileWithoutFeaturesIsRefused() throws {
        let index = RegionIndex()
        XCTAssertThrowsError(try index.parse(Data("{}".utf8)))
        XCTAssertThrowsError(try index.parse(Data("not json".utf8)))
        XCTAssertThrowsError(
            try index.parse(
                try JSONSerialization.data(withJSONObject: ["features": []])
            )
        )
    }

    func testARowWithoutAnIdOrNameIsSkippedRatherThanBreakingTheFile() throws {
        let parsed = try index([
            ["properties": ["name": "No id"]],
            ["properties": ["id": "x/no-name"]],
            feature(id: "continent", name: "Continent")
        ])
        XCTAssertEqual(parsed.regions.count, 1)
        XCTAssertNotNil(parsed.region("continent"))
    }
}
