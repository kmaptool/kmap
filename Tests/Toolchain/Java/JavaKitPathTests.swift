import XCTest

@testable import kmap

final class JavaKitPathTests: XCTestCase {
    func testJavacIsFoundBesideJavaAndNotOnThePath() {
        // Classes of 1 JDK packed by another are not loaded.
        XCTAssertEqual(
            JavaKit.companion(
                "javac",
                of: "/usr/lib/jvm/jdk-21/bin/java",
                on: .linux
            ),
            "/usr/lib/jvm/jdk-21/bin/javac"
        )
    }

    func testOnWindowsItIsJavacExeAndSayingOtherwiseLosesTheJdk() {
        let javac = JavaKit.companion(
            "javac",
            of: #"C:\Program Files\Microsoft\jdk-21\bin\java.exe"#,
            on: .windows
        )
        XCTAssertTrue(javac.hasSuffix("javac.exe"), javac)
        XCTAssertTrue(javac.contains("jdk-21"), javac)
        let jar = JavaKit.companion("jar", of: #"C:\jdk\bin\java.exe"#, on: .windows)
        XCTAssertTrue(jar.hasSuffix("jar.exe"), jar)
    }
}
