import XCTest

@testable import kmap

/// Every test is `async`: on Linux XCTest calls a synchronous one off the main actor, and the
/// tests do not compile.
@MainActor
final class SetupScreenTests: XCTestCase {
    private func tool(_ id: ToolID, ready: Bool) -> ToolStatus {
        ToolStatus(
            id: id,
            name: id.rawValue,
            detail: "",
            isReady: ready,
            installable: !ready
        )
    }

    func testTheQuestionIsAskedBeforeAnythingIsInstalled() async {
        let ctx = AppContext()
        let screen = SetupScreen(missing: [tool(.java, ready: false)]) { _ in .pop }
        XCTAssertEqual(screen.page.keys.map(\.key), ["←→", Glyph.enter])
        let route = screen.handle(.esc, ctx: ctx)
        if case .pop = route {} else { XCTFail("cancelling should leave the screen") }
    }

    func testTheOfferNamesEveryMissingPieceAndWhereItGoes() async {
        let ctx = AppContext()
        let screen = SetupScreen(missing: [
            tool(.java, ready: false),
            tool(.mkgmap, ready: false)
        ]) { _ in .pop }
        let surface = Surface()
        surface.resize(120, 40)
        surface.clear(ctx.theme.base)
        screen.render(into: surface, rect: Rect(x: 2, y: 2, w: 116, h: 36), ctx: ctx)
        let drawn = surface.compose()
        XCTAssertTrue(drawn.contains("java"), "the missing pieces are named")
        XCTAssertTrue(drawn.contains("mkgmap"), "the missing pieces are named")
        XCTAssertTrue(drawn.contains(Paths.root.lastPathComponent), "and where they land")
        XCTAssertTrue(drawn.contains("Java"), "and why they are needed")
    }

    /// A download goes on inside the task, whatever becomes of the process.
    func testStopReachesTheInstallItself() async {
        let ctx = AppContext()
        let installs = InstallStandIn()
        let java = [tool(.java, ready: false)]
        let screen = SetupScreen(missing: java, installer: installs.installer, recheck: { _ in java }) { _ in .pop }
        // The dialog opens on "not now".
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        await expectSettled { installs.startedIDs == [.java] }

        _ = screen.handle(.ctrl("c"), ctx: ctx)
        await expectSettled("the task was cancelled, not only the process") { installs.cancelledIDs == [.java] }
        XCTAssertEqual(screen.installs.stage, .failed(t("stopped")))
        XCTAssertEqual(screen.page.subject, t("did not finish"))
    }

    func testEnterAfterAStopStartsOneFreshInstall() async {
        let ctx = AppContext()
        let installs = InstallStandIn()
        let java = [tool(.java, ready: false)]
        let screen = SetupScreen(missing: java, installer: installs.installer, recheck: { _ in java }) { _ in .pop }
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        await expectSettled { installs.startedIDs == [.java] }
        _ = screen.handle(.ctrl("c"), ctx: ctx)
        await expectSettled { installs.cancelledIDs == [.java] }

        _ = screen.handle(.enter, ctx: ctx)
        await expectSettled { installs.timesStarted(.java) == 2 }
        XCTAssertEqual(screen.installs.stage, .installing)
        installs.release(.java)
        await expectSettled(within: 20) { screen.installs.stage != .installing }
        XCTAssertNotEqual(screen.installs.stage, .failed(t("stopped")))
    }

    /// A stop during the search for missing tools.
    func testAStopBeforeTheFirstInstallStartsNone() async throws {
        let (installs, looks) = (InstallStandIn(), DispatchSemaphore(value: 0))
        let java = [tool(.java, ready: false)]
        let setup = SetupInstalls(installer: installs.installer) { _ in
            looks.wait()
            return java
        }
        let ctx = AppContext()
        ctx.useForTesting(tools: java)
        setup.start(ctx)
        setup.stop()
        looks.signal()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(installs.startedIDs, [])
        XCTAssertEqual(setup.stage, .failed(t("stopped")))
    }

    /// Nothing is missing any more, and the run has been stopped.
    func testAStoppedRunSetsNoStage() async throws {
        let looks = DispatchSemaphore(value: 0)
        let setup = SetupInstalls(installer: nil) { _ in
            looks.wait()
            return []
        }
        let ctx = AppContext()
        ctx.useForTesting(tools: [])
        setup.start(ctx)
        setup.stop()
        looks.signal()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(setup.stage, .failed(t("stopped")))
    }

    /// The install under way may end well in spite of the stop.
    func testAStopLetsNoOtherToolBegin() async throws {
        let begun = Locked<[ToolID]>([])
        let missing = [tool(.java, ready: false), tool(.mkgmap, ready: false)]
        let installer: InstallAction = { id, _, _, _ in
            begun.withLock { $0.append(id) }
            await Task.detached { try? await Task.sleep(nanoseconds: 200_000_000) }.value
        }
        let setup = SetupInstalls(installer: installer) { _ in missing }
        let ctx = AppContext()
        ctx.useForTesting(tools: missing)
        setup.start(ctx)
        await expectSettled { begun.withLock { $0 } == [.java] }
        setup.stop()
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(begun.withLock { $0 }, [.java])
    }

    #if !os(Windows)
    /// Java may take seconds to answer, and the screen is drawn meanwhile.
    func testTheLastCheckDoesNotHoldUpTheScreen() async throws {
        let java = try scratchFolder().appendingPathComponent("java")
        try FileTools.write("#!/bin/sh\nsleep 2; echo 'openjdk version \"21.0.1\"' >&2\n", to: java)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
        let ctx = AppContext()
        ctx.settings.overrideForRun { $0.javaBinary = java.path }
        ctx.useForTesting(tools: [])
        let setup = SetupInstalls(installer: nil) { _ in [] }
        setup.start(ctx)
        var (last, longest) = (Date(), TimeInterval(0))
        let deadline = Date().addingTimeInterval(30)
        while setup.stage == .installing, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
            longest = max(longest, Date().timeIntervalSince(last))
            last = Date()
        }
        XCTAssertNotEqual(setup.stage, .installing)
        XCTAssertLessThan(longest, 1.5)
    }
    #endif

    /// It holds the lock of its install until it ends.
    func testANewRunWaitsForTheStoppedOne() async throws {
        let (running, most, started) = (Locked(0), Locked(0), Locked(0))
        let java = [tool(.java, ready: false)]
        let installer: InstallAction = { _, _, _, _ in
            let now = running.withLock { count in
                count += 1
                return count
            }
            most.withLock { $0 = max($0, now) }
            started.withLock { $0 += 1 }
            await Task.detached { try? await Task.sleep(nanoseconds: 300_000_000) }.value
            running.withLock { $0 -= 1 }
        }
        let setup = SetupInstalls(installer: installer) { _ in java }
        let ctx = AppContext()
        ctx.useForTesting(tools: java)
        setup.start(ctx)
        await expectSettled { started.withLock { $0 } == 1 }
        let stopped = setup.progress
        setup.stop()
        setup.start(ctx)
        XCTAssertFalse(setup.progress === stopped)
        await expectSettled { started.withLock { $0 } == 2 }
        XCTAssertEqual(most.withLock { $0 }, 1)
        await expectSettled(within: 30) { setup.stage != .installing }
    }

    /// The question promises no package manager and no root.
    func testJavaIsDownloaded() async throws {
        try XCTSkipUnless(AdoptiumCatalog.isAvailable(), "no JDK for this machine")
        // Only the download asks for this lock.
        let held = try InstallLock.java.hold()
        defer { withExtendedLifetime(held) {} }
        let java = [tool(.java, ready: false)]
        let setup = SetupInstalls(installer: nil) { _ in java }
        let ctx = AppContext()
        ctx.useForTesting(tools: java)
        setup.start(ctx)
        await expectSettled(within: 20) { setup.stage != .installing }
        XCTAssertEqual(setup.stage, .failed(t("Java is being installed by another kmap process — wait for it to end")))
    }
}
