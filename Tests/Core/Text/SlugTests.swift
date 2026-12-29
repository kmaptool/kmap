import XCTest

@testable import kmap

final class SlugTests: XCTestCase {
    func testARegionIdBecomesAFilesystemSafeToken() {
        // For the name of the map file.
        XCTAssertEqual(Slug.of("continent/large-region"), "continent-large-region")
        XCTAssertEqual(
            Slug.of("continent/large-region/child-region"),
            "continent-large-region-child-region"
        )
        XCTAssertEqual(
            Slug.of("parent-region/child-region"),
            "parent-region-child-region"
        )
        XCTAssertEqual(Slug.of("border-region-district"), "border-region-district")
        XCTAssertEqual(Slug.of("Border-Region"), "border-region")
    }

    func testNothingThatCouldConfuseAPathSurvives() {
        XCTAssertFalse(Slug.of("../../etc/passwd").contains("/"))
        XCTAssertFalse(Slug.of("a b\tc").contains(" "))
        XCTAssertFalse(Slug.of("what?*|<>").contains("?"))
        // Else a file would be "-something".
        XCTAssertEqual(Slug.of("/leading/"), "leading")
        XCTAssertEqual(Slug.of("---"), "")
    }
}
