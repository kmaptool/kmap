#if !os(Windows)
import XCTest

@testable import kmap

final class MkgmapInstallTests: InstallTestCase {
    private func release() throws -> PinnedDownload {
        try serve(
            zip(
                ["mkgmap-r7/mkgmap.jar": "new", "mkgmap-r7/lib/a.jar": "library"],
                to: folder.appendingPathComponent("mkgmap-r7.zip")
            )
        )
    }

    func testTheJarComesWithItsLibrariesAndThePatchedOneStays() async throws {
        Paths.ensure(MkgmapRelease.folder)
        try FileTools.write("old", to: MkgmapRelease.jar)
        try FileTools.write("patched", to: MkgmapPatch.jar)
        try await MkgmapInstall(context: context(), release: release()).run()
        XCTAssertEqual(try names(in: MkgmapRelease.folder), ["lib", "mkgmap-patched.jar", "mkgmap.jar"])
        XCTAssertEqual(try text(MkgmapRelease.jar), "new")
        XCTAssertEqual(try text(MkgmapPatch.jar), "patched")
        XCTAssertEqual(try names(in: Paths.tools), ["mkgmap"], "nothing is left beside it")
    }

    func testAnotherFileIsNotInstalled() async throws {
        Paths.ensure(MkgmapRelease.folder)
        try FileTools.write("old", to: MkgmapRelease.jar)
        let wrong = PinnedDownload(url: try release().url, sha256: "00")
        await expectFailure("mkgmap-r7.zip") { try await MkgmapInstall(context: context(), release: wrong).run() }
        XCTAssertEqual(try text(MkgmapRelease.jar), "old")
        XCTAssertEqual(try names(in: Paths.tools), ["mkgmap"])
    }

    /// The next build of the patch needs no network.
    func testTheSourceOfThePatchIsKept() async throws {
        let source = MkgmapRelease.folder.appendingPathComponent("mkgmap-r4924-src.zip")
        Paths.ensure(MkgmapRelease.folder)
        try FileTools.write("source", to: source)
        try await MkgmapInstall(context: context(), release: release()).run()
        XCTAssertEqual(try text(source), "source")
    }

    func testAStoppedRunnerUnpacksNothing() async throws {
        let runner = ProcessRunner()
        runner.cancel()
        let context = InstallContext(toolchain: toolchain, log: log, runner: runner)
        do {
            try await MkgmapInstall(context: context, release: release()).run()
            XCTFail("installed")
        } catch ProcessRunError.cancelled {}
        XCTAssertEqual(try names(in: Paths.tools), [])
    }
}
#endif
