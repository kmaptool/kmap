import XCTest

@testable import kmap

final class ToolSwapTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-tools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testToolsABuildHoldsAreNotSwapped() throws {
        Folders.ensure(Paths.locks)
        var build: HeldLock? = try XCTUnwrap(HeldLock(trying: ToolSwap.inUseLock, shared: true))
        XCTAssertThrowsError(try ToolSwap.refuseWhileBuilding())
        let fresh = directory.appendingPathComponent("fresh")
        try FileTools.write("new", to: fresh)
        let tool = directory.appendingPathComponent("tool")
        try FileTools.write("old", to: tool)
        XCTAssertThrowsError(try ToolSwap.replace([(tool, fresh)], sparing: tool))
        XCTAssertEqual(try String(contentsOf: tool, encoding: .utf8), "old")
        XCTAssertNotNil(build)
        build = nil
        XCTAssertNoThrow(try ToolSwap.refuseWhileBuilding(), "once it ends")
        XCTAssertNoThrow(try ToolSwap.replace([(tool, fresh)], sparing: tool))
    }

    func testAnotherInstallsSwapIsWaitedFor() throws {
        Folders.ensure(Paths.locks)
        let swap = Locked<[HeldLock]>([
            try XCTUnwrap(HeldLock(trying: ToolSwap.inUseLock)),
            try XCTUnwrap(HeldLock(trying: ToolSwap.swapsLock))
        ])
        let ended = expectation(description: "swap ended")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) {
            swap.withLock { $0.removeAll() }
            ended.fulfill()
        }
        let started = Date()
        XCTAssertNoThrow(try ToolSwap.refuseWhileBuilding())
        XCTAssertGreaterThan(Date().timeIntervalSince(started), 0.5)
        wait(for: [ended], timeout: 2)
    }

    /// It may run for an hour.
    func testABuildIsRefusedAtOnce() throws {
        Folders.ensure(Paths.locks)
        var build: HeldLock? = try XCTUnwrap(HeldLock(trying: ToolSwap.inUseLock, shared: true))
        let started = Date()
        XCTAssertThrowsError(try ToolSwap.refuseWhileBuilding())
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertNotNil(build)
        build = nil
    }

    func testAToolThatIsNotThereYetGoesInUnderABuild() throws {
        Folders.ensure(Paths.locks)
        let build = try XCTUnwrap(HeldLock(trying: ToolSwap.inUseLock, shared: true))
        let (tool, fresh) = (directory.appendingPathComponent("tool"), directory.appendingPathComponent("fresh"))
        try FileTools.write("first", to: fresh)
        try ToolSwap.replace([(tool, fresh)], sparing: tool)
        try FileTools.write("second", to: fresh)
        try ToolSwap.replace([(tool, fresh)], sparing: nil)
        XCTAssertEqual(try String(contentsOf: tool, encoding: .utf8), "second", "by the build itself")
        withExtendedLifetime(build) {}
    }

    func testReplacementsAreMadeOneAtATime() throws {
        Folders.ensure(Paths.locks)
        let other = Locked<HeldLock?>(try XCTUnwrap(HeldLock(trying: ToolSwap.swapsLock)))
        let done = expectation(description: "made")
        let made = Locked(false)
        DispatchQueue.global().async {
            ToolSwap.alone { made.withLock { $0 = true } }
            done.fulfill()
        }
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertFalse(made.withLock { $0 }, "another is under way")
        other.withLock { $0 = nil }
        wait(for: [done], timeout: 5)
    }
}
