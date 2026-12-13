import XCTest

@testable import kmap

final class BuildRegionsTests: XCTestCase {
    private func index() throws -> RegionIndex {
        func feature(_ id: String, _ parent: String?, pbf: Bool = true) -> [String: Any] {
            var properties: [String: Any] = ["id": id, "name": id.capitalized]
            if let parent { properties["parent"] = parent }
            if pbf { properties["urls"] = ["pbf": "https://x/\(id).osm.pbf"] }
            return ["properties": properties]
        }
        let index = RegionIndex()
        try index.parse(
            JSONSerialization.data(withJSONObject: [
                "features": [
                    feature("europe", nil), feature("germany", "europe"), feature("bayern", "germany"),
                    feature("schwaben", "bayern"), feature("austria", "europe"), feature("empty", "europe", pbf: false)
                ]
            ])
        )
        return index
    }

    private func refusal(_ ids: String) throws -> String? {
        let index = try index()
        do { _ = try BuildRegions.buildable(ids, in: index) } catch { return ErrorWords.of(error) }
        return nil
    }

    func testIdsJoinedByPlusKeepTheirOrderAndCountOnce() throws {
        let regions = try BuildRegions.buildable("germany+austria+germany", in: index())
        XCTAssertEqual(regions.map(\.id), ["germany", "austria"])
    }

    func testARegionThatCannotBeBuiltIsRefused() throws {
        XCTAssertEqual(try refusal("+"), BuildRegions.noneNamed)
        XCTAssertEqual(try refusal("germany+mars"), "region not found: mars — see `kmap regions mars`")
        XCTAssertEqual(try refusal("empty"), "Empty has no downloadable extract — pick a sub-region")
    }

    func testACountryIsTheAncestorUnderAContinent() throws {
        let index = try index()
        let regions = try BuildRegions.buildable("schwaben+austria+europe", in: index)
        XCTAssertEqual(
            BuildRegions.countries(of: regions, in: index),
            ["schwaben": "germany", "austria": "austria", "europe": "europe"]
        )
    }
}
