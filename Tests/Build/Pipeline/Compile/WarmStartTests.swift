import XCTest

@testable import kmap

final class WarmStartTests: XCTestCase {
    func testTheWarmStartSweepsStaleCachesAndSaysWhenItRecords() async throws {
        let toolchain = try RealMkgmap.install()
        let launcher = try MkgmapLauncher(toolchain)
        Folders.ensure(WarmStartFiles.directory)
        let stale = WarmStartFiles.directory.appendingPathComponent("warm-stale-test.aot")
        let fresh = WarmStartFiles.directory.appendingPathComponent("warm-fresh-test.aot")
        try FileTools.write(Data("old".utf8), to: stale)
        try FileTools.write(Data("new".utf8), to: fresh)
        addTeardownBlock {
            FileTools.removeIfPresent(stale)
            FileTools.removeIfPresent(fresh)
        }
        try FileDates.setModified(stale, to: Date().addingTimeInterval(-3 * WarmStartFiles.staleAfter))
        let build = PipelineFixture.context(workRoot: try scratchFolder())

        let marks = Set(FolderListing.contents(of: WarmStartFiles.directory).filter { $0.pathExtension == "refused" })
        let warm = try await WarmStart(context: build, launcher: launcher).plan()
        defer {
            WarmStartFiles.discard(warm)
            // A refusal from this test would stop the recording in later tests.
            for mark in FolderListing.contents(of: WarmStartFiles.directory)
            where mark.pathExtension == "refused" && !marks.contains(mark) {
                FileTools.removeIfPresent(mark)
            }
        }

        XCTAssertFalse(FileTools.exists(stale))
        XCTAssertTrue(FileTools.exists(fresh))
        let said = build.log.snapshot().contains { $0.text.hasPrefix("recording a warm start for mkgmap") }
        XCTAssertEqual(said, warm.recording != nil)
    }

    #if !os(Windows)
    /// The recording would fail the compile.
    func testAJavaThatCannotRecordIsNotAskedTo() async throws {
        let (warm, build) = try stoodIn(.probe, "[ -n \"$RECORD\" ] && exit 1")
        let plan = try await warm.plan()
        XCTAssertNil(plan.recording)
        XCTAssertEqual(plan.options, [])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("does not record a warm start") })
        XCTAssertTrue(FileTools.exists(WarmStartFiles.refusal(of: try XCTUnwrap(plan.cache))))
    }

    func testAPartOfACacheIsNotKept() async throws {
        let (warm, _) = try stoodIn(.assemble, "echo part > \"$CACHE\"; exit 1")
        let plan = try await warm.plan()
        try FileTools.write(Data("recorded".utf8), to: try XCTUnwrap(plan.recording))
        await warm.keep(plan)
        XCTAssertFalse(FileTools.exists(try XCTUnwrap(plan.cache)))
        XCTAssertTrue(FileTools.exists(WarmStartFiles.refusal(of: try XCTUnwrap(plan.cache))))
    }

    private func stoodIn(_ phase: StandInPhase, _ lines: String) throws -> (WarmStart, BuildContext) {
        let mkgmap = try StandInMkgmap(in: try scratchFolder(), java: 25)
        try mkgmap.on(phase, lines)
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        addTeardownBlock { WarmStartFiles.forgetAll(for: mkgmap.launcher.jar) }
        return (WarmStart(context: build, launcher: mkgmap.launcher), build)
    }
    #endif
}
