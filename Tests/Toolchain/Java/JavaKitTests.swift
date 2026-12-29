import XCTest

@testable import kmap

final class JavaKitTests: XCTestCase {
    #if !os(Windows)
    private var root = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("kmap-kit-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func tools(_ names: [String], in folder: String) throws -> URL {
        let bin = root.appendingPathComponent(folder)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        for name in names {
            let file = bin.appendingPathComponent(name)
            try FileTools.write("#!/bin/sh\n", to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        return bin
    }

    /// As on Debian: java and javac may lead to 2 JDKs.
    func testTheToolsComeFromTheJDKTheLinkLeadsTo() throws {
        let chosen = try tools(["java", "javac", "jar"], in: "jdk-17/bin")
        let other = try tools(["javac", "jar"], in: "jdk-21/bin")
        let links = root.appendingPathComponent("usr-bin")
        try FileManager.default.createDirectory(at: links, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: links.appendingPathComponent("java"),
            withDestinationURL: chosen.appendingPathComponent("java")
        )
        for name in ["javac", "jar"] {
            try FileManager.default.createSymbolicLink(
                at: links.appendingPathComponent(name),
                withDestinationURL: other.appendingPathComponent(name)
            )
        }
        let java = links.appendingPathComponent("java").path
        XCTAssertEqual(
            JavaKit(java: java).javac,
            chosen.appendingPathComponent("javac").resolvingSymlinksInPath().path
        )
        XCTAssertTrue(JavaKit(java: java).isWhole)
    }

    /// As on Gentoo.
    func testALinkToAChoosingScriptTakesTheToolsBesideTheLink() throws {
        let links = try tools(["javac", "jar"], in: "usr-bin")
        let chooser = try tools(["run-java-tool.bash"], in: "eselect")
        try FileManager.default.createSymbolicLink(
            at: links.appendingPathComponent("java"),
            withDestinationURL: chooser.appendingPathComponent("run-java-tool.bash")
        )
        let java = links.appendingPathComponent("java").path
        XCTAssertEqual(JavaKit(java: java).javac, links.appendingPathComponent("javac").path)
        XCTAssertTrue(JavaKit(java: java).isWhole)
    }

    /// Those beside the link are of another JDK.
    func testALinkToARuntimeIsNoKitWhateverStandsBesideTheLink() throws {
        let runtime = try tools(["java"], in: "jre-17/bin")
        let links = try tools(["javac", "jar"], in: "usr-bin")
        try FileManager.default.createSymbolicLink(
            at: links.appendingPathComponent("java"),
            withDestinationURL: runtime.appendingPathComponent("java")
        )
        XCTAssertFalse(JavaKit(java: links.appendingPathComponent("java").path).isWhole)
    }

    func testJavacWithoutJarIsNoKit() throws {
        let bin = try tools(["java", "javac"], in: "javapath")
        XCTAssertFalse(JavaKit(java: bin.appendingPathComponent("java").path).isWhole)
    }
    #endif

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
