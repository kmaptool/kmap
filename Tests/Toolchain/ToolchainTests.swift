import XCTest

@testable import kmap

/// These run on whatever this machine has, so they check that the answers agree.
final class ToolchainTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-tools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func toolchain() -> Toolchain { Toolchain(settings: SettingsStore()) }

    private func makeExecutable(_ url: URL, printing text: String = "") throws {
        #if os(Windows)
        throw XCTSkip("the fake tools are shell scripts")
        #else
        try FileTools.write("#!/bin/sh\necho '\(text)'\n", to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        #endif
    }

    func testAJavaWithNoCompilerBesideItIsNotAKit() throws {
        let java = directory.appendingPathComponent("java")
        try makeExecutable(java)
        let runtime = JavaRuntime(path: java.path, version: "21", options: [])
        XCTAssertFalse(runtime.kit.isWhole, "javac and jar are not there")

        try makeExecutable(directory.appendingPathComponent("javac"))
        try makeExecutable(directory.appendingPathComponent("jar"))
        XCTAssertTrue(runtime.kit.isWhole)
    }

    func testARuntimeIsRunButNotCompiledWith() throws {
        let java = directory.appendingPathComponent("java")
        try makeExecutable(java, printing: "openjdk version \"21.0.12\"")
        let settings = SettingsStore()
        settings.overrideForRun { $0.javaBinary = java.path }
        let tools = Toolchain(settings: settings)

        XCTAssertEqual(tools.findJava()?.path, java.path)
        XCTAssertNotEqual(
            tools.findJavaKit()?.path,
            java.path,
            "a runtime cannot build the patch"
        )
    }

    /// Another kmap may have reinstalled it.
    func testAJavaGoneSinceItWasFoundIsLookedForAgain() throws {
        let first = directory.appendingPathComponent("first/java")
        try FileManager.default.createDirectory(
            at: first.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try makeExecutable(first, printing: "openjdk version \"21.0.12\"")
        let settings = SettingsStore()
        settings.overrideForRun { $0.javaBinary = first.path }
        let tools = Toolchain(settings: settings)
        XCTAssertEqual(tools.findJava()?.path, first.path)

        try FileManager.default.removeItem(at: first)
        let second = directory.appendingPathComponent("second/java")
        try FileManager.default.createDirectory(
            at: second.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try makeExecutable(second, printing: "openjdk version \"25.0.1\"")
        settings.overrideForRun { $0.javaBinary = second.path }

        XCTAssertEqual(tools.findJava()?.path, second.path)
    }

    func testWhateverJavaIsFoundIsSomethingThatCanBeRun() {
        guard let java = toolchain().findJava() else {
            return XCTAssertNil(
                toolchain().findMkgmap(),
                "mkgmap cannot be usable without a Java to run it"
            )
        }
        XCTAssertTrue(FileTools.isExecutable(java.path), java.path)
        // The stub of macOS is not a runtime.
        XCTAssertTrue(java.version.lowercased().contains("version"), java.version)
        XCTAssertFalse(java.version.lowercased().contains("unable to locate"), java.version)
    }

    func testAProbeIsRunOnceAndThenRemembered() {
        let tools = toolchain()
        let first = tools.findJava()
        let started = Date()
        for _ in 0..<200 { _ = tools.findJava() }
        XCTAssertLessThan(
            Date().timeIntervalSince(started),
            1,
            "the probe is being run again on every ask"
        )
        XCTAssertEqual(first?.path, tools.findJava()?.path)
    }

    func testAskingForARefreshMakesItProbeAgainAndAgreeWithItself() {
        let tools = toolchain()
        let before = tools.findJava()?.path
        tools.invalidate()
        XCTAssertEqual(tools.findJava()?.path, before)
    }

    func testTheProbesAgreeWithEachOther() {
        let tools = toolchain()
        if let mkgmap = tools.findMkgmap() {
            XCTAssertTrue(FileTools.exists(mkgmap.url), mkgmap.url.path)
            XCTAssertTrue(mkgmap.version.lowercased().contains("mkgmap"), mkgmap.version)
        }
    }

    func testAHealthyJavaCarriesNothingExtra() {
        guard let java = toolchain().findJava() else {
            return XCTAssertNil(toolchain().findMkgmap())
        }
        #if canImport(Darwin)
        XCTAssertEqual(java.options, [], "a Mac has never needed one")
        #endif
        XCTAssertEqual(java.command(["-version"]), java.options + ["-version"])
    }

    func testThePatchedJarIsLookedForUnderTheToolsFolder() {
        XCTAssertTrue(
            MkgmapPatch.jar.path.hasPrefix(Paths.tools.path),
            MkgmapPatch.jar.path
        )
        XCTAssertEqual(
            MkgmapPatch.jar.lastPathComponent,
            MkgmapPatch.jarName
        )
    }
}
