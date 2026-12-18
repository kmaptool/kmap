import XCTest

@testable import kmap

final class JavaProbeTests: XCTestCase {
    func testTheVersionLineIsTheOneWithTheQuotedNumber() {
        let output = """
            OpenJDK 64-Bit Server VM warning: Option UseCompressedClassPointers was deprecated in version 25.0 and will likely be removed in a future release.
            openjdk version "25.0.1" 2025-10-21 LTS
            OpenJDK Runtime Environment Temurin-25.0.1+8 (build 25.0.1+8-LTS)
            """
        XCTAssertEqual(JavaProbe.versionLine(of: output), #"openjdk version "25.0.1" 2025-10-21 LTS"#)
        XCTAssertEqual(java(JavaProbe.versionLine(of: output)).major, 25)
        XCTAssertEqual(
            JavaProbe.versionLine(of: "Picked up _JAVA_OPTIONS: -Xss4m\njava version \"21.0.4\" 2024-07-16 LTS"),
            #"java version "21.0.4" 2024-07-16 LTS"#
        )
        XCTAssertNil(JavaProbe.versionLine(of: "nothing here"))
        XCTAssertEqual(
            JavaProbe.versionLine(
                of: "Picked up JAVA_TOOL_OPTIONS: -Dx=\"y\"\r\nopenjdk version \"25\" 2025-09-16\r\n"
            ),
            #"openjdk version "25" 2025-09-16"#,
            "a quote in an option line comes first: the version line must still be found"
        )
        XCTAssertEqual(
            java(JavaProbe.versionLine(of: "Picked up JAVA_TOOL_OPTIONS: -Dx=\"y\"\r\nopenjdk version \"25\"\r\n"))
                .major,
            25
        )
        XCTAssertNil(JavaProbe.versionLine(of: "java: version 'GLIBC_2.34' not found"))
    }

    private func java(_ version: String?) -> JavaRuntime {
        JavaRuntime(path: "/usr/bin/java", version: version ?? "", options: [])
    }
}
