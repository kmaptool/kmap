import XCTest

@testable import kmap

final class JavaRuntimeTests: XCTestCase {
    func testTheFeatureReleaseIsReadFromTheVersionLine() {
        XCTAssertEqual(runtime(#"openjdk version "27" 2026-09-15"#).major, 27)
        XCTAssertEqual(runtime(#"openjdk version "21.0.4" 2024-07-16 LTS"#).major, 21)
        XCTAssertEqual(runtime(#"java version "1.8.0_292""#).major, 8)
        XCTAssertEqual(runtime(#"openjdk version "25-ea" 2025-09-16"#).major, 25)
        XCTAssertNil(runtime("unknown").major)
    }

    func testTheOptionsGoInFrontOfTheJarBecauseThatIsWhereTheJvmLooks() {
        let plain = JavaRuntime(path: "/usr/bin/java", version: "21", options: [])
        XCTAssertEqual(
            plain.command(["-Xmx4g", "-jar", "mkgmap.jar"]),
            ["-Xmx4g", "-jar", "mkgmap.jar"]
        )

        let rescued = JavaRuntime(
            path: "/usr/bin/java",
            version: "21",
            options: ["-XX:-UseCompressedClassPointers"]
        )
        XCTAssertEqual(
            rescued.command(["-Xmx4g", "-jar", "mkgmap.jar"]),
            ["-XX:-UseCompressedClassPointers", "-Xmx4g", "-jar", "mkgmap.jar"]
        )
    }

    func testJavacAndJarTakeTheSameOptionsThroughTheirOwnSpelling() {
        let rescued = JavaRuntime(
            path: "/usr/bin/java",
            version: "21",
            options: ["-XX:-UseCompressedClassPointers"]
        )
        XCTAssertEqual(rescued.toolOptions, ["-J-XX:-UseCompressedClassPointers"])
        XCTAssertEqual(
            JavaRuntime(path: "/usr/bin/java", version: "21", options: []).toolOptions,
            []
        )
    }

    private func runtime(_ version: String) -> JavaRuntime {
        JavaRuntime(path: "/usr/bin/java", version: version, options: [])
    }
}
