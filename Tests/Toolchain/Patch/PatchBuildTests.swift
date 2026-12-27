#if !os(Windows)
import XCTest

@testable import kmap

final class PatchBuildTests: InstallTestCase {
    private let edits = [PatchEdit("uk/A.java", "one", "two")]

    private func build() throws -> PatchBuild {
        let source = try zip(
            ["mkgmap-r7/src/uk/A.java": "class one", "mkgmap-r7/src/uk/B.java": "class B"],
            to: folder.appendingPathComponent("mkgmap-r7-src.zip")
        )
        return PatchBuild(context: context(), sources: ["7": try serve(source)], edits: edits)
    }

    private func entry(_ name: String) throws -> String? {
        let read = try XCTUnwrap(Archive.current).read(name, from: MkgmapPatch.jar)
        return ProcessProbe.output(read.executable, read.arguments)
    }

    func testTheEditedSourceGoesIntoACopyOfTheStockJar() async throws {
        useJava(try jdk())
        try stock()
        try await build().run()
        XCTAssertEqual(try entry("uk/A.java"), "class two")
        XCTAssertNil(try entry("uk/B.java"), "an untouched file is not compiled")
        XCTAssertEqual(try entry("mkgmap-version.properties"), "svn.version: 7\n")
        XCTAssertEqual(
            PatchedJar.state(of: MkgmapPatch.jar),
            PatchState(version: MkgmapPatch.version, release: 21)
        )
        XCTAssertEqual(
            try names(in: MkgmapRelease.folder),
            ["lib", "mkgmap-patched.jar", "mkgmap-r7-src.zip", "mkgmap.jar"]
        )
        XCTAssertEqual(try names(in: Paths.tools), ["mkgmap"])
    }

    func testTheMarkerHasTheReleaseOfTheOlderJava() async throws {
        useJava(try jdk("17.0.1", in: "runtime", compiler: false))
        let kit = try jdk("25.0.1")
        setenv("JAVA_HOME", kit.deletingLastPathComponent().deletingLastPathComponent().path, 1)
        try stock()
        try await build().run()
        XCTAssertEqual(PatchedJar.state(of: MkgmapPatch.jar).release, 17)
        XCTAssertTrue(try text(folder.appendingPathComponent("javac")).hasPrefix("--release 17 "))
    }

    /// A jar reads its libraries from its own folder.
    func testTheLibrariesOfAJarElsewhereComeWithIt() async throws {
        useJava(try jdk())
        let jar = try stock(in: folder.appendingPathComponent("elsewhere"))
        settings.overrideForRun { $0.mkgmapJar = jar.path }
        try await build().run()
        XCTAssertEqual(
            try text(MkgmapJar.libraries(beside: MkgmapPatch.jar).appendingPathComponent("a.jar")),
            "library"
        )
    }

    func testTheKeptSourceIsVerifiedBeforeItIsCompiled() async throws {
        useJava(try jdk())
        try stock()
        let kept = MkgmapRelease.folder.appendingPathComponent("mkgmap-r7-src.zip")
        try FileTools.write("changed", to: kept)
        try await build().run()
        XCTAssertEqual(try entry("uk/A.java"), "class two")
        XCTAssertGreaterThan(FileTools.size(of: kept), 100, "replaced by the right one")
    }

    func testASourceOfAnotherSumIsNotCompiled() async throws {
        useJava(try jdk())
        try stock()
        let source = try serve(try zip(["mkgmap-r7/src/uk/A.java": "one"], to: folder.appendingPathComponent("r7.zip")))
        let pinned = PinnedDownload(url: source.url, sha256: SHA256.hex(of: [1]))
        await expectFailure(
            t("%@ does not match the expected checksum (SHA-256 %@) — rejected", "r7.zip", source.sha256)
        ) {
            try await PatchBuild(context: context(), sources: ["7": pinned], edits: edits).run()
        }
        XCTAssertFalse(FileTools.exists(MkgmapPatch.jar))
        XCTAssertFalse(FileTools.exists(MkgmapRelease.folder.appendingPathComponent("r7.zip")))
    }

    func testAnotherReleaseIsRefused() async throws {
        useJava(try jdk())
        try stock()
        let build = PatchBuild(context: context(), sources: [:], edits: edits)
        await expectFailure("r7") { try await build.run() }
        XCTAssertFalse(FileTools.exists(MkgmapPatch.jar))
        XCTAssertEqual(try names(in: Paths.tools), ["mkgmap"])
    }

    func testARenewalReplacesTheJarItHolds() async throws {
        useJava(try jdk())
        try stock()
        try patched("patch-version: 1\n")
        let held = HeldLock(trying: ToolSwap.inUseLock, shared: true)
        let build = try build()
        await expectFailure(t("a build or a patch rebuild is using these tools")) { try await build.run() }
        try await PatchBuild(context: context(sparingBuilds: false), sources: build.sources, edits: edits).run()
        XCTAssertTrue(PatchedJar.state(of: MkgmapPatch.jar).isCurrent)
        withExtendedLifetime(held) {}
    }

    /// Its checksum is right.
    func testTheKeptSourceOutlivesAFailedUnpacking() async throws {
        useJava(try jdk())
        try stock()
        let kept = MkgmapRelease.folder.appendingPathComponent("src.zip")
        try FileTools.write("no zip", to: kept)
        let pinned = PinnedDownload(
            url: try XCTUnwrap(URL(string: "https://kmap.invalid/src.zip")),
            sha256: SHA256.hex(of: Array("no zip".utf8))
        )
        await expectFailure("unzip") {
            try await PatchBuild(context: context(), sources: ["7": pinned], edits: edits).run()
        }
        XCTAssertEqual(try text(kept), "no zip")
    }

    func testAPatchThatDoesNotRunIsAFailure() async throws {
        let java = try jdk()
        let runs = try text(java)
        try FileTools.write(
            runs.replacingOccurrences(of: "case \"$*\" in", with: "case \"$*\" in *patched*) exit 1 ;;"),
            to: java
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
        useJava(java)
        try stock()
        try FileTools.write("an older patch", to: MkgmapPatch.jar)
        await expectFailure(t("the patched mkgmap does not run")) { try await build().run() }
        XCTAssertEqual(try text(MkgmapPatch.jar), "an older patch")
    }

    /// WSL1 starts no JVM without them.
    func testTheCompilerGetsTheOptionsOfTheJavaAndTheLibraries() async throws {
        let java = try jdk()
        let runs = try text(java)
        let option = JavaProbe.rescueOptions[1][0]
        let picky = "case \"$*\" in *\(option)*) ;; *) exit 1 ;; esac\n"
        try FileTools.write(runs.replacingOccurrences(of: "#!/bin/sh\n", with: "#!/bin/sh\n" + picky), to: java)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
        useJava(java)
        try stock()
        try await build().run()
        let arguments = try text(folder.appendingPathComponent("javac"))
        XCTAssertTrue(arguments.contains("-J" + option), arguments)
        XCTAssertTrue(arguments.contains("a.jar"), arguments)
        XCTAssertTrue(try text(folder.appendingPathComponent("jar")).contains("-J" + option))
    }
}
#endif
