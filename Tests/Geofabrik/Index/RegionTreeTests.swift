import XCTest

@testable import kmap

final class RegionTreeTests: XCTestCase {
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

    func testChildrenHangOffTheirParentInNameOrder() throws {
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "continent/region-c", name: "Region C", parent: "continent"),
            feature(id: "continent/region-a", name: "Region A", parent: "continent"),
            feature(id: "continent/region-b", name: "Region B", parent: "continent")
        ])
        XCTAssertEqual(
            parsed.children(of: "continent").map(\.name),
            ["Region A", "Region B", "Region C"]
        )
        XCTAssertTrue(parsed.region("continent")!.hasChildren)
        XCTAssertFalse(parsed.region("continent/region-c")!.hasChildren)
        XCTAssertTrue(parsed.children(of: "continent/region-c").isEmpty)
    }

    func testTheRootsAreTheRegionsWithNoParentPresent() throws {
        // A row with a parent that is not in the file is a root.
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "island", name: "Island"),
            feature(id: "x/orphan", name: "Orphan", parent: "nowhere")
        ])
        XCTAssertEqual(parsed.children(of: nil).map(\.name), ["Continent", "Island", "Orphan"])
    }

    func testAncestryWalksUpAndCountsARegionAsItsOwnAncestor() throws {
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "continent/parent-region", name: "Parent Region", parent: "continent"),
            feature(
                id: "continent/parent-region/child-region",
                name: "Child Region",
                parent: "continent/parent-region"
            ),
            feature(id: "island", name: "Island")
        ])
        XCTAssertTrue(parsed.isAncestor("continent", of: "continent/parent-region/child-region"))
        XCTAssertTrue(
            parsed.isAncestor(
                "continent/parent-region",
                of: "continent/parent-region/child-region"
            )
        )
        XCTAssertTrue(parsed.isAncestor("continent/parent-region", of: "continent/parent-region"))
        XCTAssertFalse(parsed.isAncestor("island", of: "continent/parent-region"))
        XCTAssertFalse(parsed.isAncestor("continent/parent-region/child-region", of: "continent"))
    }

    func testTheAncestryWalkAndTheBreadcrumbAreBoundedWhateverTheTreeSays() throws {
        // Deeper than the limit of both walks.
        var features: [[String: Any]] = [feature(id: "r0", name: "R0")]
        for depth in 1..<40 {
            features.append(
                feature(
                    id: "r\(depth)",
                    name: "R\(depth)",
                    parent: "r\(depth - 1)"
                )
            )
        }
        let parsed = try index(features)
        XCTAssertFalse(parsed.isAncestor("r0", of: "r39"))  // past the walk's limit
        XCTAssertTrue(parsed.isAncestor("r30", of: "r39"))
        XCTAssertFalse(parsed.breadcrumb("r39").isEmpty)
    }

    func testTheBreadcrumbReadsFromTheWorldDown() throws {
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "continent/parent-region", name: "Parent Region", parent: "continent"),
            feature(
                id: "continent/parent-region/child-region",
                name: "Child Region",
                parent: "continent/parent-region"
            )
        ])
        let trail = parsed.breadcrumb("continent/parent-region/child-region")
        XCTAssertTrue(trail.hasPrefix("World"), trail)
        XCTAssertTrue(trail.contains("Continent"), trail)
        XCTAssertTrue(trail.hasSuffix("Child Region"), trail)
        XCTAssertEqual(parsed.breadcrumb(nil), "World")
    }

    func testTheCountryIsTheAncestorUnderTheContinent() throws {
        let parents = [
            ("europe", nil), ("germany", "europe"), ("bayern", "germany"), ("lost", "nowhere"), ("a", "b"), ("b", "a")
        ]
        let parsed = try index(parents.map { feature(id: $0.0, name: $0.0, parent: $0.1) })
        let regions = ["europe", "germany", "bayern", "lost"].compactMap(parsed.region)
        XCTAssertEqual(
            parsed.countries(of: regions),
            ["europe": "europe", "germany": "germany", "bayern": "germany", "lost": "lost"]
        )
        XCTAssertEqual(Set(parsed.line(of: "a").map(\.id)), ["a", "b"], "a circle ends")
        XCTAssertEqual(parsed.countries(of: [try XCTUnwrap(parsed.region("a"))]).count, 1)
    }
}
