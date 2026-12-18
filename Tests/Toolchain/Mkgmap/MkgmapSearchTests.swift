import XCTest

@testable import kmap

final class MkgmapSearchTests: XCTestCase {
    func testTheConfiguredJarComesFirstThenThePatchedOne() {
        func candidates(_ configured: String) -> [URL] {
            var settings = Settings.default
            settings.mkgmapJar = configured
            return MkgmapSearch(settings: settings).candidates
        }
        XCTAssertEqual(candidates(""), [MkgmapPatch.jar, MkgmapRelease.jar])
        XCTAssertEqual(candidates("/opt/mkgmap.jar").count, 3)
        XCTAssertEqual(candidates("/opt/mkgmap.jar").first?.lastPathComponent, "mkgmap.jar")
        XCTAssertNotEqual(candidates("/opt/mkgmap.jar").first, MkgmapRelease.jar)
    }
}
