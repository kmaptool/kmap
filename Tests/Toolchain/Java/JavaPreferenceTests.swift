import XCTest

@testable import kmap

final class JavaPreferenceTests: XCTestCase {
    private func candidates(
        own: String?,
        path: String?,
        environment: [String: String] = [:]
    ) -> [String] {
        JavaLocations.all(
            on: .linux,
            configured: "",
            environment: environment,
            which: { name, _ in name == "java" ? path : nil },
            contents: { _ in [] },
            ownJava: { _ in own },
            macJavaHome: { nil }
        )
    }

    func testAJavaTheUserInstalledDeliberatelyWinsOverTheOneKmapFetched() {
        let found = candidates(
            own: "/home/u/.kmap/tools/jdk/jdk-21/bin/java",
            path: "/usr/bin/java"
        )
        let onPath = try? XCTUnwrap(found.firstIndex(of: "/usr/bin/java"))
        let own = try? XCTUnwrap(found.firstIndex(of: "/home/u/.kmap/tools/jdk/jdk-21/bin/java"))
        XCTAssertNotNil(onPath)
        XCTAssertNotNil(own)
        XCTAssertLessThan(onPath ?? 0, own ?? 0)
    }

    func testTheOneKmapFetchedBeatsTheWellKnownGuesses() {
        let found = candidates(own: "/home/u/.kmap/tools/jdk/jdk-21/bin/java", path: nil)
        let own = found.firstIndex(of: "/home/u/.kmap/tools/jdk/jdk-21/bin/java")
        let guess = found.firstIndex(of: "/usr/bin/java")
        XCTAssertNotNil(own)
        XCTAssertNotNil(guess)
        XCTAssertLessThan(own ?? 0, guess ?? 0)
    }

    func testWithNoJdkOfItsOwnTheListIsWhatItAlwaysWas() {
        XCTAssertFalse(candidates(own: nil, path: nil).contains { $0.contains(".kmap") })
    }
}
