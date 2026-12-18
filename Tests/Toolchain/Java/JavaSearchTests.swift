import XCTest

@testable import kmap

final class JavaSearchTests: XCTestCase {
    func testKmapsOwnJavaIsTakenOverAFoundOneOnlyWhereItIsNewer() {
        func java(_ path: String, _ version: String) -> JavaRuntime {
            JavaRuntime(path: path, version: #"openjdk version "\#(version)""#, options: [])
        }
        let system21 = java("/usr/bin/java", "21.0.12")
        let own25 = java("/k/tools/jdk/bin/java", "25.0.4")
        XCTAssertEqual(JavaSearch.preferred(found: system21, own: own25), own25, "25 starts mkgmap warm")
        XCTAssertEqual(JavaSearch.preferred(found: java("/usr/bin/java", "25.0.1"), own: own25).path, "/usr/bin/java")
        XCTAssertEqual(
            JavaSearch.preferred(found: java("/opt/jdk27/bin/java", "27"), own: own25).path,
            "/opt/jdk27/bin/java"
        )
        XCTAssertEqual(JavaSearch.preferred(found: system21, own: nil), system21)
    }

    func testTheConfiguredPathIsReadAsTyped() {
        func search(_ typed: String) -> JavaSearch {
            var settings = Settings.default
            settings.javaBinary = typed
            return JavaSearch(settings: settings, environment: [:])
        }
        XCTAssertEqual(search("   ").configured, "")
        XCTAssertEqual(search("   ").named, [])
        XCTAssertFalse(search("~/jdk/bin/java").configured.hasPrefix("~"))
        XCTAssertEqual(search("/opt/jdk/bin/java").named.count, 1)
    }
}
