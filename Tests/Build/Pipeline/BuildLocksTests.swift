import XCTest

@testable import kmap

final class BuildLocksTests: XCTestCase {
    func testASecondBuildOfTheMapIsRefusedUntilTheFirstEnds() async throws {
        let work = try scratchFolder(), output = try scratchFolder()
        let first = BuildLocks(context(work, output)), second = BuildLocks(context(work, output))
        try await first.take()
        do {
            try await second.take()
            XCTFail("2 builds in 1 folder")
        } catch {
            guard case BuildError.alreadyBuilding = error else { return XCTFail("\(error)") }
        }
        first.release()
        try await second.take()
        second.release()
    }

    func testBuildsWithWorkOfTheirOwnMayNotShareTheOutput() async throws {
        let output = try scratchFolder()
        let first = BuildLocks(context(try scratchFolder(), output))
        let second = BuildLocks(context(try scratchFolder(), output))
        try await first.take()
        do {
            try await second.take()
            XCTFail("2 builds into 1 folder")
        } catch {
            guard case BuildError.outputInUse = error else { return XCTFail("\(error)") }
        }
        first.release()
    }

    func testACacheIsNotClearedUnderABuild() async throws {
        let locks = BuildLocks(context(try scratchFolder(), try scratchFolder()))
        try await locks.take()
        let file = CacheClearing.inUseLock(elevation: true)
        XCTAssertNil(HeldLock(trying: file))
        locks.release()
        XCTAssertNotNil(HeldLock(trying: file))
    }

    func testTheExtractsAreNotClearedUnderABuildEither() async throws {
        let locks = BuildLocks(context(try scratchFolder(), try scratchFolder()))
        try await locks.take()
        XCTAssertNil(HeldLock(trying: CacheClearing.inUseLock(elevation: false)))
        XCTAssertNil(HeldLock(trying: Toolchain.inUseLock))
        locks.release()
    }

    func testLocksOfPastDaysAreSwept() async throws {
        Paths.ensure(Paths.locks)
        let old = Paths.locks.appendingPathComponent("output-long-gone.lock")
        try FileTools.write(Data(), to: old)
        try FileDates.setModified(old, to: Date().addingTimeInterval(-5 * 86_400))
        let locks = BuildLocks(context(try scratchFolder(), try scratchFolder()))
        try await locks.take()
        locks.release()
        XCTAssertFalse(FileTools.exists(old))
    }

    private func context(_ workRoot: URL, _ output: URL) -> BuildContext {
        PipelineFixture.context(workRoot: workRoot) { $0.outputDirectory = output }
    }
}
