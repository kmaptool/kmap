import XCTest

@testable import kmap

@MainActor
final class ToolchainScreenTests: ScreenTestCase {
    func testUpdatingSomethingThatIsNotADataPackSaysSo() async {
        let screen = knownToolchain()
        guard let mkgmap = ctx.tools.list.firstIndex(where: { $0.id == .mkgmap }) else {
            return XCTFail("the toolchain list always names mkgmap")
        }
        moveDown(screen, by: mkgmap)
        press(.char("u"), on: screen)
        XCTAssertEqual(screen.installs.message, t("%@ is not something kmap updates", "mkgmap"))
    }

    func testUpdatingAPackWithNoNewsFetchesNothing() async throws {
        try installFakeSeaPack()
        let screen = knownToolchain()
        await expectSettled { self.ctx.packs.isDone }
        let row = try XCTUnwrap(ctx.tools.list.firstIndex { $0.id == .sea })
        moveDown(screen, by: row)
        press(.char("u"), on: screen)
        XCTAssertTrue(screen.installs.queue.running.isEmpty, "nothing to fetch")
        XCTAssertEqual(
            screen.installs.message,
            t(
                "%@ is already the published one",
                ctx.tools.list[row].name
            )
        )
    }

    func testUpdatingAPackWithNewsStartsTheFetch() async throws {
        try installFakeSeaPack()
        let news = DataPackNews(size: 343_858_019, lastModified: nil, published: Date())
        ctx = AppContext(packs: PackNewsCheck(ask: { $0.id == .sea ? news : nil }))
        _ = knownToolchain()
        await expectSettled { self.ctx.packs.isDone }
        let row = try XCTUnwrap(ctx.tools.list.firstIndex { $0.id == .sea })
        // The key would download 344 MB.
        XCTAssertEqual(ToolUpdateAction(for: ctx.tools.list[row], ctx), .fetch)
    }

    private func installFakeSeaPack() throws {
        Folders.ensure(Paths.tools)
        try FileTools.write(ZipFixture.whole(bytes: 2_000_000), to: Paths.seaData)
        addTeardownBlock { FileTools.removeIfPresent(Paths.seaData) }
    }

    private func knownToolchain() -> ToolchainScreen {
        let names = [(ToolID.java, "Java"), (.mkgmap, "mkgmap"), (.sea, "coastlines"), (.bounds, "boundaries")]
        let tools = names.map { ToolsFixture.tool($0, name: $1, isReady: true) }
        ctx = ToolsFixture.context(with: tools, packs: ctx.packs)
        let screen = ToolchainScreen()
        screen.tick(ctx)
        return screen
    }
}
