import XCTest

@testable import kmap

/// Every test is `async`, as the test list on Linux cannot name a synchronous main-actor method.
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

    /// A download runs in the task, not in a process.
    func testStopReachesTheInstallItself() async {
        let ctx = AppContext()
        let installs = InstallStandIn()
        let java = [tool(.java, ready: false)]
        let screen = SetupScreen(missing: java, installer: installs.installer, recheck: { _ in java }) { _ in .pop }
        // The cursor starts on "not now".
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
        let ctx = ToolsFixture.context(with: java)
        setup.start(ctx)
        setup.stop()
        looks.signal()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(installs.startedIDs, [])
        XCTAssertEqual(setup.stage, .failed(t("stopped")))
    }

    /// Nothing is missing any more, and the run was stopped.
    func testAStoppedRunSetsNoStage() async throws {
        let looks = DispatchSemaphore(value: 0)
        let setup = SetupInstalls(installer: nil) { _ in
            looks.wait()
            return []
        }
        let ctx = ToolsFixture.context(with: [])
        setup.start(ctx)
        setup.stop()
        looks.signal()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(setup.stage, .failed(t("stopped")))
    }

    /// The running install may still succeed after the stop.
    func testAStopLetsNoOtherToolBegin() async throws {
        let begun = Locked<[ToolID]>([])
        let missing = [tool(.java, ready: false), tool(.mkgmap, ready: false)]
        let installer: InstallAction = { id, _, _, _ in
            begun.withLock { $0.append(id) }
            await Task.detached { try? await Task.sleep(nanoseconds: 200_000_000) }.value
        }
        let setup = SetupInstalls(installer: installer) { _ in missing }
        let ctx = ToolsFixture.context(with: missing)
        setup.start(ctx)
        await expectSettled { begun.withLock { $0 } == [.java] }
        setup.stop()
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(begun.withLock { $0 }, [.java])
    }

    #if !os(Windows)
    /// A check of Java may take seconds, and the screen is drawn meanwhile.
    func testTheLastCheckDoesNotHoldUpTheScreen() async throws {
        let java = try scratchFolder().appendingPathComponent("java")
        try FileTools.write("#!/bin/sh\nsleep 2; echo 'openjdk version \"21.0.1\"' >&2\n", to: java)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
        let ctx = ToolsFixture.context(with: [])
        ctx.settings.overrideForRun { $0.javaBinary = java.path }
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

    /// The stopped run holds the lock of its install until it ends.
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
        let ctx = ToolsFixture.context(with: java)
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
        // Only the download takes this lock.
        let held = try InstallLock.java.hold()
        defer { withExtendedLifetime(held) {} }
        let java = [tool(.java, ready: false)]
        let setup = SetupInstalls(installer: nil) { _ in java }
        let ctx = ToolsFixture.context(with: java)
        setup.start(ctx)
        await expectSettled(within: 20) { setup.stage != .installing }
        XCTAssertEqual(setup.stage, .failed(t("Java is being installed by another kmap process — wait for it to end")))
    }

    /// The recipe screen offers the missing tools by this list.
    func testAStoppedRunRefreshesTheList() async {
        let probes = Locked(0), installs = InstallStandIn(), java = [tool(.java, ready: false)]
        let ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil })) {
            probes.withLock { $0 += 1 }
            return []
        }
        let setup = SetupInstalls(installer: installs.installer) { _ in java }
        setup.start(ctx)
        await expectSettled { installs.startedIDs == [.java] }
        XCTAssertEqual(probes.withLock { $0 }, 0)
        setup.stop()
        await expectSettled(within: 30) { probes.withLock { $0 } == 1 }
        XCTAssertFalse(setup.log.snapshot().contains { $0.severity == .error })
    }

    /// Until the list has them, the tools screen would install them again.
    func testTheInstalledToolsAreKnownBeforeTheProbeEnds() async {
        let probed = DispatchSemaphore(value: 0), java = [tool(.java, ready: false)]
        let ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil })) {
            probed.wait()
            return []
        }
        let setup = SetupInstalls(installer: { _, _, _, _ in }) { _ in java }
        setup.start(ctx)
        await expectSettled(within: 30) { ctx.tools.changed == [.java] }
        probed.signal()
        await expectSettled(within: 30) { ctx.tools.changed.isEmpty }
    }

    func testControlCQuitsOnceNothingRuns() async {
        let ctx = ToolsFixture.context(with: [])
        let screen = SetupScreen(missing: [], installer: { _, _, _, _ in }, recheck: { _ in [] }) { _ in .pop }
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        await expectSettled(within: 30) { screen.installs.stage != .installing }
        if case .quit = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("\(screen.installs.stage)") }
        screen.installs.stop()
        if case .quit = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("after a stop") }
    }
}
