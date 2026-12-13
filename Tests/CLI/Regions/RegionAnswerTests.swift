import XCTest

@testable import kmap

final class RegionAnswerTests: XCTestCase {
    private func answer(_ query: String) throws -> (code: Int32, out: String) {
        func feature(_ id: String, _ parent: String?) -> [String: Any] {
            var properties: [String: Any] = [
                "id": id, "name": id.capitalized, "urls": ["pbf": "https://x/\(id).osm.pbf"]
            ]
            if let parent { properties["parent"] = parent }
            return ["properties": properties]
        }
        let index = RegionIndex()
        try index.parse(
            JSONSerialization.data(withJSONObject: [
                "features": [feature("europe", nil), feature("austria", "europe"), feature("andorra", "europe")]
            ])
        )
        var code: Int32 = -1
        let written = CLICapture.of { code = RegionAnswer(query: query, index: index).give() }
        return (code, written.out)
    }

    func testASearchWithNoMatchIsAFailure() throws {
        let made = try answer("mars")
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertEqual(made.out, t("nothing found for \"%@\"", "mars") + "\n")
    }

    func testARegionIsOpenedOrFound() throws {
        let opened = try answer("europe")
        XCTAssertEqual(opened.code, 0)
        XCTAssertTrue(opened.out.contains("· andorra   Andorra\n· austria   Austria\n"), opened.out)
        let found = try answer("austria")
        XCTAssertEqual(found.code, 0)
        XCTAssertTrue(found.out.contains("· austria   Austria\n"), found.out)
        XCTAssertFalse(found.out.contains("andorra"), found.out)
    }
}
