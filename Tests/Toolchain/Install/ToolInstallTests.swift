#if !os(Windows)
import XCTest

@testable import kmap

/// Every case ends before a download.
final class ToolInstallTests: InstallTestCase {
    private func install(_ id: ToolID, downloading: Bool = false) async throws {
        try await ToolInstall(toolchain: toolchain, log: log, runner: ProcessRunner())
            .run(id, downloading: downloading)
    }

    func testNothingABuildMayRunIsReplacedUnderIt() async throws {
        try stock()
        try patched("patch-version: 1\n")
        Paths.ensure(OwnJava.home)
        let build = HeldLock(trying: ToolSwap.inUseLock, shared: true)
        for id in [ToolID.mkgmap, .patch, .java] {
            await expectFailure(t("a build or a patch rebuild is using these tools")) {
                try await install(id, downloading: id == .java)
            }
        }
        withExtendedLifetime(build) {}
        XCTAssertEqual(log.snapshot().count, 0, "nothing was begun")
    }

    func testMkgmapAndItsPatchWaitForNoOtherInstall() async throws {
        let other = try InstallLock.mkgmap.hold()
        for id in [ToolID.mkgmap, .patch] {
            await expectFailure(t("mkgmap is being installed or rebuilt")) { try await install(id) }
        }
        withExtendedLifetime(other) {}
    }

    /// Not what the install under way holds.
    func testAnInstallStartsWithASweep() async throws {
        let left = Paths.tools.appendingPathComponent("\(StagingSweep.java)12345678")
        let used = Paths.tools.appendingPathComponent("\(StagingSweep.mkgmap)12345678")
        for folder in [left, used] { Paths.ensure(folder) }
        let other = try InstallLock.mkgmap.hold()
        await expectFailure(t("mkgmap is being installed or rebuilt")) { try await install(.mkgmap) }
        withExtendedLifetime(other) {}
        XCTAssertFalse(FileTools.exists(left))
        XCTAssertTrue(FileTools.exists(used))
    }
}
#endif
