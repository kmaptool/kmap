import XCTest

@testable import kmap

@MainActor
final class ToolchainScreenInstallTests: XCTestCase {
    private var ctx: AppContext!
    private var screen: ToolchainScreen!
    private var installs: InstallStandIn!
    private var cursor = 0

    private func tool(
        _ id: ToolID,
        name: String? = nil,
        ready: Bool = false,
        optional: Bool = false
    ) -> ToolStatus {
        ToolStatus(
            id: id,
            name: name ?? id.rawValue,
            detail: "",
            isReady: ready,
            installable: true,
            isOptional: optional
        )
    }

    override func setUp() async throws {
        Paths.bootstrap()
        ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil }))
        ctx.useForTesting(tools: [
            tool(.mkgmap), tool(.patch, name: "seam patch"),
            tool(.sea), tool(.bounds, ready: true),
            tool(.java, optional: true)
        ])
        installs = InstallStandIn()
        screen = ToolchainScreen(installer: installs.installer)
        cursor = 0
        _ = drawn()
        await expectSettled { self.ctx.packs.isDone }
    }

    override func tearDown() async throws {
        _ = screen.handle(.ctrl("c"), ctx: ctx)
        _ = await settles { self.running().isEmpty }
    }

    /// Packs installed for `ids`, and what their servers answer.
    private func useServers(of ids: [ToolID], _ ask: @escaping PackNewsCheck.Ask) async throws {
        var packs: [DataPack] = []
        for id in ids {
            let file = try scratchFolder().appendingPathComponent("\(id.rawValue).zip")
            try FileTools.write(ZipFixture.whole(bytes: Int(DataPack.smallestPack) + 1), to: file)
            packs.append(DataPack(id: id, url: file, file: file, what: id.rawValue, withoutIt: ""))
        }
        let tools = ctx.tools
        ctx = AppContext(packs: PackNewsCheck(packs: packs, ask: ask))
        ctx.useForTesting(tools: tools)
        ctx.packs.refresh()
        await expectSettled { self.ctx.packs.isDone }
    }

    private func drawn() -> String {
        let surface = Surface()
        surface.resize(110, 40)
        surface.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(into: surface, rect: Rect(x: 2, y: 2, w: 106, h: 36), ctx: ctx)
        return surface.compose()
    }

    private func select(_ id: ToolID) throws {
        let target = try XCTUnwrap(ctx.tools.firstIndex { $0.id == id })
        let count = ctx.tools.count
        for _ in 0..<((target - cursor + count) % count) { _ = screen.handle(.down, ctx: ctx) }
        cursor = target
    }

    private func press(_ key: KeyEvent, on id: ToolID) throws -> Route {
        try select(id)
        return screen.handle(key, ctx: ctx)
    }

    private func running() -> [ToolID] { screen.installs.queue.running.keys.sorted { $0.rawValue < $1.rawValue } }

    /// 48% in.
    private func halfway(_ id: ToolID) {
        let download = DownloadProgress()
        download.begin(total: 2000, partTotals: [2000], alreadyOnDisk: 0)
        download.advance(part: 0, by: 960)
        screen.installs.queue.running[id]?.progress.downloading("downloading \(id)", download)
    }

    func testEnterStartsAnInstallAndItsRowShowsTheBar() async throws {
        _ = try press(.enter, on: .sea)
        XCTAssertEqual(running(), [.sea])
        await expectSettled { self.installs.startedIDs == [.sea] }

        halfway(.sea)
        let shown = drawn()
        XCTAssertTrue(shown.contains("downloading sea"), "the stage is on the row")
        XCTAssertTrue(shown.contains("960 B / 2 kB"), "and the bytes")
        XCTAssertTrue(shown.contains("48%"), "and the bar's percentage")
        XCTAssertTrue(shown.contains(String(Glyph.drawable(Glyph.barFill))), "and the bar itself")
        XCTAssertTrue(screen.page.keys.contains { $0.key == "^C" }, "the footer offers stop")
    }

    func testAStepWithNoNumberDrawsAnIndeterminateBar() async throws {
        _ = try press(.enter, on: .sea)
        screen.installs.queue.running[.sea]?.progress.step("unpacking")
        let shown = drawn()
        XCTAssertTrue(shown.contains("unpacking"))
        XCTAssertFalse(shown.contains("%"), "no number, no percentage")
    }

    func testEnterOnARunningRowStartsNothingTwice() async throws {
        _ = try press(.enter, on: .sea)
        _ = try press(.enter, on: .sea)
        XCTAssertEqual(screen.installs.message, t("%@ is still installing", "sea"))
        await expectSettled { self.installs.startedIDs == [.sea] }
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(installs.timesStarted(.sea), 1)
    }

    func testAFinishedInstallGivesItsRowBack() async throws {
        _ = try press(.enter, on: .sea)
        installs.release(.sea)
        await expectSettled { self.running().isEmpty }
        XCTAssertFalse(screen.page.keys.contains { $0.key == "^C" })
        XCTAssertTrue(drawn().contains(t("%@ installed", "sea")), "the log says so")
    }

    func testTwoIndependentInstallsRunSideBySide() async throws {
        _ = try press(.enter, on: .sea)
        _ = try press(.enter, on: .mkgmap)
        XCTAssertEqual(running(), [.mkgmap, .sea])
        await expectSettled { Set(self.installs.startedIDs) == [.sea, .mkgmap] }
        halfway(.sea)
        screen.installs.queue.running[.mkgmap]?.progress.step("looking up the latest release")
        let shown = drawn()
        XCTAssertTrue(shown.contains("48%"), "each row draws its own")
        XCTAssertTrue(shown.contains("looking up the latest release"))
    }

    func testAnInstallWaitsForTheOneItOverlaps() async throws {
        _ = try press(.enter, on: .mkgmap)
        _ = try press(.enter, on: .patch)
        XCTAssertEqual(running(), [.mkgmap], "the patch would fetch mkgmap as well")
        XCTAssertEqual(screen.installs.queue.waiting, [.patch])
        XCTAssertEqual(screen.installs.message, t("waiting for %@", "mkgmap"))
        XCTAssertTrue(drawn().contains(t("waiting for %@", "mkgmap")), "said on its row")

        installs.release(.mkgmap)
        await expectSettled { self.running() == [.patch] }
        XCTAssertTrue(screen.installs.queue.waiting.isEmpty)
        XCTAssertEqual(installs.startedIDs, [.mkgmap, .patch])
    }

    func testTheOtherWayRoundWaitsToo() async throws {
        _ = try press(.enter, on: .patch)
        _ = try press(.enter, on: .mkgmap)
        XCTAssertEqual(running(), [.patch])
        XCTAssertEqual(screen.installs.queue.waiting, [.mkgmap])
        XCTAssertEqual(screen.installs.message, t("waiting for %@", "seam patch"))
    }

    func testEnterOnAWaitingRowLeavesItWaiting() async throws {
        _ = try press(.enter, on: .mkgmap)
        _ = try press(.enter, on: .patch)
        _ = try press(.enter, on: .patch)
        XCTAssertEqual(screen.installs.queue.waiting, [.patch], "queued once")
        XCTAssertEqual(screen.installs.message, t("waiting for %@", "mkgmap"))
    }

    func testAFailedInstallFreesItsRowAndTheQueueMovesOn() async throws {
        _ = try press(.enter, on: .mkgmap)
        _ = try press(.enter, on: .patch)
        installs.fail(.mkgmap)
        await expectSettled { self.running() == [.patch] }
        XCTAssertTrue(drawn().contains("did not work"), "the failure is in the log")
    }

    func testInstallAllStartsEverythingMissingAtOnce() async throws {
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertEqual(running(), [.mkgmap, .sea], "what a build needs, in parallel")
        XCTAssertEqual(screen.installs.queue.waiting, [.patch], "behind mkgmap")
        await expectSettled { Set(self.installs.startedIDs) == [.mkgmap, .sea] }
        XCTAssertEqual(installs.timesStarted(.bounds), 0, "already installed")
        XCTAssertEqual(installs.timesStarted(.java), 0, "optional")
    }

    func testInstallAllWithNothingMissingSaysSo() async throws {
        ctx.useForTesting(tools: [tool(.bounds, ready: true), tool(.java, optional: true)])
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertTrue(running().isEmpty)
        XCTAssertEqual(screen.installs.message, t("nothing left to install"))
    }

    func testControlCStopsEverythingRunningAndQueued() async throws {
        _ = try press(.enter, on: .sea)
        _ = try press(.enter, on: .mkgmap)
        _ = try press(.enter, on: .patch)
        await expectSettled { self.installs.startedIDs.count == 2 }

        let route = screen.handle(.ctrl("c"), ctx: ctx)
        if case .none = route {} else { XCTFail("stopping stays on the screen") }
        await expectSettled { self.running().isEmpty }
        XCTAssertEqual(
            Set(installs.cancelledIDs),
            [.sea, .mkgmap],
            "each install's task was cancelled, not only its process"
        )
        XCTAssertTrue(screen.installs.queue.waiting.isEmpty)
        XCTAssertEqual(installs.timesStarted(.patch), 0, "never started")
        XCTAssertTrue(drawn().contains(t("stopped")))

        _ = try press(.enter, on: .patch)
        XCTAssertEqual(running(), [.patch])
    }

    func testControlCWithNothingRunningQuits() async throws {
        let route = screen.handle(.ctrl("c"), ctx: ctx)
        if case .quit = route {} else { XCTFail("^C on an idle screen quits, as everywhere") }
    }

    func testEscapeIsRefusedWhileAnythingInstalls() async throws {
        _ = try press(.enter, on: .sea)
        let held = screen.handle(.esc, ctx: ctx)
        if case .none = held {} else { XCTFail("leaving would orphan the download") }
        XCTAssertEqual(screen.installs.message, t("still installing: ^C stops everything"))

        installs.release(.sea)
        await expectSettled { self.running().isEmpty }
        let left = screen.handle(.esc, ctx: ctx)
        if case .pop = left {} else { XCTFail("free to leave once it is done") }
    }

    func testRemovingOrUpdatingARunningToolIsRefused() async throws {
        _ = try press(.enter, on: .sea)
        _ = try press(.char("x"), on: .sea)
        XCTAssertEqual(screen.installs.message, t("%@ is still installing", "sea"))
        _ = try press(.char("u"), on: .sea)
        XCTAssertEqual(screen.installs.message, t("%@ is still installing", "sea"))
        XCTAssertEqual(running(), [.sea])
    }

    func testRemovingWhatAnotherInstallUsesNamesThatInstall() async throws {
        _ = try press(.enter, on: .patch)
        _ = try press(.char("x"), on: .mkgmap)
        XCTAssertEqual(screen.installs.message, t("%@ is still installing", "seam patch"))
    }

    func testUpdatingAQueuedToolSaysWhatItWaitsFor() async throws {
        _ = try press(.enter, on: .mkgmap)
        _ = try press(.enter, on: .patch)
        _ = try press(.char("u"), on: .patch)
        XCTAssertEqual(screen.installs.message, t("waiting for %@", "mkgmap"))
    }

    /// Or the next Enter starts a download on the row that has moved under it.
    func testTheCursorStaysWithItsTool() async throws {
        try select(.sea)
        ctx.useForTesting(tools: [tool(.unzip)] + ctx.tools)
        _ = drawn()
        XCTAssertEqual(ctx.tools[safe: screen.list.selected]?.id, .sea)
        ctx.useForTesting(tools: ctx.tools.filter { $0.id != .unzip })
        _ = drawn()
        XCTAssertEqual(ctx.tools[safe: screen.list.selected]?.id, .sea)
    }

    func testARemovalIsAskedYesOrNo() async throws {
        var patch = tool(.patch, name: "seam patch", ready: true)
        patch.removable = true
        ctx.useForTesting(tools: ctx.tools.map { $0.id == .patch ? patch : $0 })
        _ = try press(.char("x"), on: .patch)
        XCTAssertEqual(screen.installs.message, t("remove %@?  (y/n)", "seam patch"))
        XCTAssertEqual(screen.footerHints.map(\.key), ["y", "n"])
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertEqual(screen.installs.message, t("remove %@?  (y/n)", "seam patch"), "still asking")
        if case .none = screen.handle(.esc, ctx: ctx) {} else { XCTFail("Esc answers no, not back") }
        XCTAssertNil(screen.installs.message)
        _ = screen.handle(.char("y"), ctx: ctx)
        XCTAssertNil(screen.installs.message, "y answers nothing once the question is gone")
    }

    func testAStoppedInstallIsNoError() async throws {
        _ = try press(.enter, on: .sea)
        await expectSettled { self.installs.startedIDs == [.sea] }
        _ = screen.handle(.ctrl("c"), ctx: ctx)
        await expectSettled { self.running().isEmpty }
        XCTAssertFalse(screen.installs.log.snapshot().contains { $0.severity == .error })
    }

    func testAnUpdateIsFetchedOnceAndItsNewsIsGone() async throws {
        let news = DataPackNews(size: 5, lastModified: "a date no pack has", published: nil)
        let fetched = Locked(false)
        try await useServers(of: [.bounds]) { _ in fetched.withLock { $0 } ? nil : news }
        _ = try press(.char("u"), on: .bounds)
        await expectSettled { self.installs.startedIDs == [.bounds] }
        fetched.withLock { $0 = true }
        installs.release(.bounds)
        await expectSettled { self.running().isEmpty }
        _ = try press(.char("u"), on: .bounds)
        XCTAssertEqual(screen.installs.message, t("%@ is already the published one", "bounds"))
        XCTAssertEqual(installs.timesStarted(.bounds), 1)
    }

    /// Fetched by another kmap while the screen is open.
    func testNewsFoundInstalledIsOfferedNoMore() async throws {
        let news = DataPackNews(size: 5, lastModified: "a date", published: nil)
        try await useServers(of: [.bounds]) { _ in news }
        let real = try XCTUnwrap(DataPack.named(.bounds)).file
        CacheStamp(size: 5, lastModified: "a date", md5: nil).write(besides: real)
        addTeardownBlock { CacheStamp.remove(besides: real) }
        XCTAssertTrue(drawn().contains("press u"))
        _ = try press(.char("u"), on: .bounds)
        XCTAssertEqual(screen.installs.message, t("%@ is already the published one", "bounds"))
        XCTAssertFalse(drawn().contains("press u"))
    }

    func testAFailedUpdateIsStillOffered() async throws {
        let news = DataPackNews(size: 5, lastModified: nil, published: nil)
        try await useServers(of: [.bounds]) { _ in news }
        _ = try press(.char("u"), on: .bounds)
        installs.fail(.bounds)
        await expectSettled { self.running().isEmpty }
        XCTAssertNotNil(ctx.packs.news[.bounds])
    }

    func testAnUnreachedServerIsNotNoNews() async throws {
        try await useServers(of: [.bounds]) { _ in throw URLError(.notConnectedToInternet) }
        _ = try press(.char("u"), on: .bounds)
        XCTAssertEqual(screen.installs.message, t("server not reached"))
    }

    func testOnlyThePatchCanBeRemoved() async throws {
        var bounds = tool(.bounds, ready: true)
        bounds.removable = true
        ctx.useForTesting(tools: ctx.tools.map { $0.id == .bounds ? bounds : $0 })
        _ = try press(.char("x"), on: .bounds)
        XCTAssertEqual(screen.installs.message, t("%@ cannot be removed", "bounds"))
        XCTAssertNil(screen.installs.question)
    }
}
