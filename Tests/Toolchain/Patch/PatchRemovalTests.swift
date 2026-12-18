#if !os(Windows)
import XCTest

@testable import kmap

final class PatchRemovalTests: InstallTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try stock()
        try patched("patch-version: 1\n")
    }

    private func remove() throws { try PatchRemoval(toolchain: toolchain, log: log).run() }

    func testOnlyThePatchedJarGoes() throws {
        try remove()
        XCTAssertEqual(try names(in: MkgmapRelease.folder), ["lib", "mkgmap.jar"])
        XCTAssertThrowsError(try remove(), "there is none now")
    }

    func testARebuildUnderWayKeepsIt() throws {
        let rebuild = try InstallLock.mkgmap.hold()
        XCTAssertThrowsError(try remove())
        withExtendedLifetime(rebuild) {}
        XCTAssertTrue(FileTools.exists(MkgmapPatch.jar))
    }

    /// Called on the thread that draws.
    func testNothingIsWaitedFor() throws {
        let locks = [HeldLock(trying: ToolSwap.inUseLock), HeldLock(trying: ToolSwap.swapsLock)]
        let started = Date()
        XCTAssertThrowsError(try remove()) {
            XCTAssertTrue($0.localizedDescription.contains(t("another install is putting its tools in place")))
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
        withExtendedLifetime(locks) {}
        XCTAssertTrue(FileTools.exists(MkgmapPatch.jar))
    }

    func testAJarThatStaysIsNoSuccess() throws {
        try XCTSkipIf(getuid() == 0, "root removes it")
        let folder = MkgmapRelease.folder
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        XCTAssertThrowsError(try remove())
        XCTAssertEqual(log.snapshot().map(\.text), [t("removing the patched mkgmap")])
    }
}
#endif
