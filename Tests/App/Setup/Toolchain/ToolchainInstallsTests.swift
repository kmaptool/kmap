import XCTest

@testable import kmap

@MainActor
final class ToolchainInstallsTests: XCTestCase {
    private var ctx: AppContext!
    private var screen: ToolchainScreen!
    private var installs: InstallStandIn!
    private var cursor = 0

    private func tool(_ id: ToolID, name: String? = nil, ready: Bool = false, optional: Bool = false) -> ToolStatus {
        ToolsFixture.tool(id, name: name, isReady: ready, isOptional: optional)
    }

    private func use(_ tools: [ToolStatus]) { ctx = ToolsFixture.context(with: tools, packs: ctx.packs) }

    override func setUp() async throws {
        Paths.bootstrap()
        ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil }))
        use([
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

    /// Packs installed for `ids`, with `ask` in place of their servers.
    private func useServers(of ids: [ToolID], _ ask: @escaping PackNewsCheck.Ask) async throws {
        var packs: [DataPack] = []
        for id in ids {
            let file = try scratchFolder().appendingPathComponent("\(id.rawValue).zip")
            try FileTools.write(ZipFixture.whole(bytes: Int(DataPack.smallestPack) + 1), to: file)
            packs.append(DataPack(id: id, url: file, file: file, what: id.rawValue, withoutIt: ""))
        }
        ctx = ToolsFixture.context(with: ctx.tools.list, packs: PackNewsCheck(packs: packs, ask: ask))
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
        let target = try XCTUnwrap(ctx.tools.list.firstIndex { $0.id == id })
        let count = ctx.tools.list.count
        for _ in 0..<((target - cursor + count) % count) { _ = screen.handle(.down, ctx: ctx) }
        cursor = target
    }

    private func press(_ key: KeyEvent, on id: ToolID) throws -> Route {
        try select(id)
        return screen.handle(key, ctx: ctx)
    }

    private func running() -> [ToolID] { screen.installs.queue.running.keys.sorted { $0.rawValue < $1.rawValue } }

    /// A download at 48%.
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
        use([tool(.bounds, ready: true), tool(.java, optional: true)])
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

    /// Otherwise the next Enter would start a download on another row.
    func testTheCursorStaysWithItsTool() async throws {
        try select(.sea)
        use([tool(.unzip)] + ctx.tools.list)
        _ = drawn()
        XCTAssertEqual(ctx.tools.list[safe: screen.list.selected]?.id, .sea)
        use(ctx.tools.list.filter { $0.id != .unzip })
        _ = drawn()
        XCTAssertEqual(ctx.tools.list[safe: screen.list.selected]?.id, .sea)
    }

    func testARemovalIsAskedYesOrNo() async throws {
        var patch = tool(.patch, name: "seam patch", ready: true)
        patch.removable = true
        use(ctx.tools.list.map { $0.id == .patch ? patch : $0 })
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
        await expectSettled { self.running().isEmpty && self.ctx.tools.changed.isEmpty }
        _ = try press(.char("u"), on: .bounds)
        XCTAssertEqual(screen.installs.message, t("%@ is already the published one", "bounds"))
        XCTAssertEqual(installs.timesStarted(.bounds), 1)
    }

    /// Another kmap fetched it while the screen was open.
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
        use(ctx.tools.list.map { $0.id == .bounds ? bounds : $0 })
        _ = try press(.char("x"), on: .bounds)
        XCTAssertEqual(screen.installs.message, t("%@ cannot be removed", "bounds"))
        XCTAssertNil(screen.installs.question)
    }

    /// A probe may end between a frame and a key.
    func testAKeyGoesToTheToolSeenOnTheScreen() async throws {
        try select(.sea)
        use([tool(.unzip)] + ctx.tools.list)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(running(), [.sea])
        _ = drawn()
        use(ctx.tools.list.filter { $0.id != .sea })
        screen.installs.say(nil)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNil(screen.installs.message, "nothing for a row that is gone")
        XCTAssertEqual(running(), [.sea])
    }

    func testAnArrowMovesFromTheToolSeenOnTheScreen() async throws {
        try select(.patch)
        use([tool(.unzip)] + ctx.tools.list)
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertEqual(ctx.tools.list[safe: screen.list.selected]?.id, .sea)
    }

    func testInstallAllWaitsForTheList() async throws {
        let ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil }), probe: { [] })
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertNil(screen.installs.message, "nothing is known to be missing or not")
    }

    /// kmap checks the patch by itself, and a rebuild uses the same files.
    func testThePatchIsLeftAloneWhileItIsChecked() async throws {
        var patch = tool(.patch, name: "seam patch", ready: true)
        patch.removable = true
        use(ctx.tools.list.map { $0.id == .patch ? patch : $0 })
        _ = try press(.char("x"), on: .patch)
        let check = DispatchSemaphore(value: 0)
        ctx = ToolsFixture.context(with: ctx.tools.list) {
            check.wait()
            return false
        }
        ctx.patch.renewIfStale()
        defer { check.signal() }
        let refusal = t("the patch is being checked — wait a moment")
        _ = screen.handle(.char("y"), ctx: ctx)
        XCTAssertEqual(screen.installs.message, refusal, "asked before the check, answered in it")
        screen.installs.say(nil)
        _ = screen.handle(.char("x"), ctx: ctx)
        XCTAssertEqual(screen.installs.message, refusal)
        XCTAssertNil(screen.installs.question)
        screen.installs.say(nil)
        _ = try press(.enter, on: .mkgmap)
        XCTAssertEqual(screen.installs.message, refusal)
        XCTAssertTrue(running().isEmpty)
    }

    /// The probe of the tools ends after `probed` is signalled.
    private func holdProbe(until probed: DispatchSemaphore, then tools: [ToolStatus]) {
        let was = ctx.tools.list
        ctx = AppContext(
            packs: ctx.packs,
            probe: {
                probed.wait()
                return tools
            },
            patchIsStale: { false }
        )
        ctx.tools.take(was)
    }

    func testAMessageAboutAStateGoesWithIt() async throws {
        let probed = DispatchSemaphore(value: 0)
        holdProbe(until: probed, then: ctx.tools.list)
        _ = screen.handle(.char("r"), ctx: ctx)
        XCTAssertTrue(drawn().contains(t("re-checking…")))
        probed.signal()
        await expectSettled { !self.ctx.tools.isOutOfDate && !self.ctx.packs.isRunning }
        XCTAssertFalse(drawn().contains(t("re-checking…")))

        _ = try press(.enter, on: .mkgmap)
        _ = try press(.enter, on: .patch)
        _ = drawn()
        XCTAssertEqual(screen.installs.message, t("waiting for %@", "mkgmap"))
        probed.signal()
        installs.release(.mkgmap)
        await expectSettled { self.running() == [.patch] }
        _ = drawn()
        XCTAssertNil(screen.installs.message)

        _ = screen.handle(.esc, ctx: ctx)
        _ = drawn()
        XCTAssertNotNil(screen.installs.message)
        probed.signal()
        installs.release(.patch)
        await expectSettled { self.running().isEmpty }
        _ = drawn()
        XCTAssertNil(screen.installs.message)
        for _ in 0..<4 { probed.signal() }
    }

    /// The list is still that from before the install.
    func testAToolJustInstalledIsNotInstalledAgain() async throws {
        let probed = DispatchSemaphore(value: 0)
        holdProbe(until: probed, then: ctx.tools.list.map { tool($0.id, name: $0.name, ready: true) })
        _ = try press(.enter, on: .sea)
        installs.release(.sea)
        await expectSettled { self.running().isEmpty }
        XCTAssertTrue(drawn().contains(t("still checking…")))
        _ = try press(.enter, on: .sea)
        XCTAssertEqual(screen.installs.message, t("still checking…"))
        XCTAssertTrue(running().isEmpty)
        for _ in 0..<4 { probed.signal() }
        await expectSettled { !self.ctx.tools.isOutOfDate }
        XCTAssertFalse(drawn().contains(t("still checking…")))
        XCTAssertEqual(installs.timesStarted(.sea), 1)

        // The state is of the tools, not of the screen.
        ctx.tools.refresh(after: [.bounds])
        screen = ToolchainScreen(installer: installs.installer)
        _ = drawn()
        cursor = 0
        _ = try press(.enter, on: .bounds)
        XCTAssertEqual(screen.installs.message, t("still checking…"))
        for _ in 0..<4 { probed.signal() }
    }

    /// mkgmap needs Java, so 1 key cannot install both.
    func testInstallAllNamesWhatIsLeft() async throws {
        var mkgmap = tool(.mkgmap)
        mkgmap.installable = false
        mkgmap.note = t("needs Java first")
        use([tool(.sea), mkgmap])
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertEqual(running(), [.sea])
        let left = "mkgmap: " + t("needs Java first")
        XCTAssertTrue(drawn().contains(left))
        ctx.tools.take([tool(.sea), tool(.mkgmap)])
        XCTAssertFalse(drawn().contains(left))
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertEqual(running(), [.mkgmap, .sea])
    }

    func testNothingLeftIsSaidOnlyWhileItIsTrue() async throws {
        use([tool(.sea)])
        _ = drawn()
        _ = try press(.enter, on: .sea)
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertEqual(screen.installs.message, t("nothing left to install"))
        installs.fail(.sea)
        await expectSettled { self.running().isEmpty }
        _ = drawn()
        XCTAssertNil(screen.installs.message)
    }
}
