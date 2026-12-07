import XCTest

@testable import kmap

final class ToolchainDiscoveryTests: XCTestCase {
    func testTheVersionLineIsTheOneWithTheQuotedNumber() {
        // The WSL1 option is deprecated in Java 25.
        let output = """
            OpenJDK 64-Bit Server VM warning: Option UseCompressedClassPointers was deprecated in version 25.0 and will likely be removed in a future release.
            openjdk version "25.0.1" 2025-10-21 LTS
            OpenJDK Runtime Environment Temurin-25.0.1+8 (build 25.0.1+8-LTS)
            """
        XCTAssertEqual(Toolchain.versionLine(of: output), #"openjdk version "25.0.1" 2025-10-21 LTS"#)
        XCTAssertEqual(java(Toolchain.versionLine(of: output)).major, 25)
        XCTAssertEqual(
            Toolchain.versionLine(of: "Picked up _JAVA_OPTIONS: -Xss4m\njava version \"21.0.4\" 2024-07-16 LTS"),
            #"java version "21.0.4" 2024-07-16 LTS"#
        )
        XCTAssertEqual(Toolchain.versionLine(of: "nothing here"), "unknown")
        // Windows ends its lines so.
        XCTAssertEqual(
            Toolchain.versionLine(
                of: "Picked up JAVA_TOOL_OPTIONS: -Dx=\"y\"\r\nopenjdk version \"25\" 2025-09-16\r\n"
            ),
            #"openjdk version "25" 2025-09-16"#,
            "a quote in an option line comes first: the version line must still be found"
        )
        XCTAssertEqual(
            java(Toolchain.versionLine(of: "Picked up JAVA_TOOL_OPTIONS: -Dx=\"y\"\r\nopenjdk version \"25\"\r\n"))
                .major,
            25
        )
        XCTAssertEqual(Toolchain.versionLine(of: "java: version 'GLIBC_2.34' not found"), "unknown")
    }

    private func java(_ version: String) -> JavaRuntime {
        JavaRuntime(path: "/usr/bin/java", version: version, options: [])
    }
}
