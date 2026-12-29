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
        Folders.ensure(MkgmapRelease.folder)
        try FileTools.write("old", to: MkgmapRelease.jar)
        try FileTools.write("patched", to: MkgmapPatch.jar)
        try FileTools.write("mine", to: MkgmapRelease.folder.appendingPathComponent("mine.txt"))
        try await MkgmapInstall(context: context(), release: release()).run()
        XCTAssertEqual(try names(in: MkgmapRelease.folder), ["lib", "mine.txt", "mkgmap-patched.jar", "mkgmap.jar"])
        XCTAssertEqual(try text(MkgmapRelease.jar), "new")
        XCTAssertEqual(try text(MkgmapPatch.jar), "patched")
        XCTAssertEqual(try names(in: Paths.tools), ["mkgmap"], "nothing is left beside it")
    }

    func testAnotherFileIsNotInstalled() async throws {
        Folders.ensure(MkgmapRelease.folder)
        try FileTools.write("old", to: MkgmapRelease.jar)
        let wrong = PinnedDownload(url: try release().url, sha256: "00")
        await expectFailure("mkgmap-r7.zip") { try await MkgmapInstall(context: context(), release: wrong).run() }
        XCTAssertEqual(try text(MkgmapRelease.jar), "old")
        XCTAssertEqual(try names(in: Paths.tools), ["mkgmap"])
    }

    /// The next build of the patch needs no network.
    func testTheSourceOfThePatchIsKept() async throws {
        let source = MkgmapRelease.folder.appendingPathComponent("mkgmap-r4924-src.zip")
        Folders.ensure(MkgmapRelease.folder)
        try FileTools.write("source", to: source)
        try FileTools.write("old", to: MkgmapRelease.folder.appendingPathComponent("mkgmap-r4919-src.zip"))
        try FileTools.write("mine", to: MkgmapRelease.folder.appendingPathComponent("mkgmap-r4919-src.zip.txt"))
        try await MkgmapInstall(context: context(), release: release()).run()
        XCTAssertEqual(try text(source), "source")
        XCTAssertEqual(
            try names(in: MkgmapRelease.folder),
            ["lib", "mkgmap-r4919-src.zip.txt", "mkgmap-r4924-src.zip", "mkgmap.jar"]
        )
    }

    /// Nothing of it is read or copied.
    func testAPersonsFolderBehindALinkIsUsedAsItIs() async throws {
        let own = folder.appendingPathComponent("own"), locked = own.appendingPathComponent("locked.txt")
        Folders.ensure(own)
        Folders.ensure(Paths.tools)
        try FileTools.write("mine", to: locked)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        try FileManager.default.createSymbolicLink(at: MkgmapRelease.folder, withDestinationURL: own)
        try await MkgmapInstall(context: context(), release: release()).run()
        XCTAssertFalse(FileTools.isDirectoryItself(MkgmapRelease.folder), "the link stays")
        XCTAssertEqual(try names(in: own), ["lib", "locked.txt", "mkgmap.jar"])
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
