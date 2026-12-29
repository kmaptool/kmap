import XCTest

@testable import kmap

final class RegionSearchTests: XCTestCase {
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

    func testAHitOnTheIdIsRankedByWhereItSitsInTheIdNotInTheName() throws {
        // The position is in the string that matched. The id is longer than the name here.
        let parsed = try index([
            feature(
                id: "large-region/inland/child-region",
                name: "Child Region",
                pbf: "https://x/c.osm.pbf"
            ),
            feature(id: "in", name: "Inland", pbf: "https://x/in.osm.pbf")
        ])
        let hits = parsed.search("inland").map(\.name)
        XCTAssertEqual(hits, ["Inland", "Child Region"])
    }

    func testSearchPrefersAPrefixThenAShortNameThenSomethingDownloadable() throws {
        let parsed = try index([
            feature(id: "continent/coastal", name: "Coastal", pbf: "https://x/coastal.osm.pbf"),
            feature(id: "x/upper-coastal", name: "Upper Coastal", pbf: "https://x/uc.osm.pbf"),
            feature(id: "x/coastal-region", name: "Coastal Region")  // no download
        ])
        let hits = parsed.search("coastal").map(\.name)
        XCTAssertEqual(hits.first, "Coastal")
        XCTAssertEqual(hits.last, "Coastal Region")
        XCTAssertTrue(hits.contains("Upper Coastal"))
    }

    func testSearchIgnoresCaseAndSurroundingSpaceAndMatchesTheIdToo() throws {
        let parsed = try index([
            feature(
                id: "large-region/inland/child-region",
                name: "Child Region",
                pbf: "https://x/c.osm.pbf"
            )
        ])
        XCTAssertEqual(parsed.search("  CHILD REGION ").count, 1)
        XCTAssertEqual(parsed.search("inland").first?.name, "Child Region")  // by id
        XCTAssertTrue(parsed.search("").isEmpty)
        XCTAssertTrue(parsed.search("   ").isEmpty)
        XCTAssertTrue(parsed.search("nothing at all here").isEmpty)
    }

    func testRegionsOfOneNameAreInTheOrderOfTheirIDs() throws {
        let ids = (10..<30).map { "georgia-\($0)" }
        let parsed = try index(ids.reversed().map { feature(id: $0, name: "Georgia") })
        XCTAssertEqual(parsed.search("georgia").map(\.id), ids)
        XCTAssertEqual(parsed.rootIDs, ids)
    }
}
