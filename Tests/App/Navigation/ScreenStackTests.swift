import XCTest

@testable import kmap

@MainActor
final class ScreenStackTests: XCTestCase {
    private let ctx = AppContext()

    func testARouteChangesTheTopScreen() async {
        let root = MainMenuScreen(), next = ZoomPlansScreen(), other = ZoomPlansScreen()
        var stack = ScreenStack(root: root)
        stack.apply(.push(next), ctx)
        XCTAssertTrue(stack.active === next)
        stack.apply(.replace(other), ctx)
        XCTAssertTrue(stack.active === other)
        stack.apply(.pop, ctx)
        XCTAssertTrue(stack.active === root)
        XCTAssertFalse(stack.hasQuit)
    }

    func testTheFirstScreenStays() async {
        let root = MainMenuScreen()
        var stack = ScreenStack(root: root)
        stack.apply(.pop, ctx)
        XCTAssertTrue(stack.active === root)
        stack.apply(.push(ZoomPlansScreen()), ctx)
        stack.apply(.push(ZoomPlansScreen()), ctx)
        stack.apply(.popToRoot, ctx)
        XCTAssertTrue(stack.active === root)
        XCTAssertFalse(stack.hasQuit)
    }

    func testAQuitStays() async {
        var stack = ScreenStack(root: MainMenuScreen())
        stack.apply(.quit, ctx)
        stack.apply(.push(ZoomPlansScreen()), ctx)
        XCTAssertTrue(stack.hasQuit)
    }

    /// Only the screens under the active one are asked.
    func testAScreenWithUnsavedWorkStopsAQuit() async {
        let root = MainMenuScreen(), busy = BusyScreen()
        var stack = ScreenStack(root: root)
        for screen in [busy, ZoomPlansScreen(), ZoomPlansScreen()] as [Screen] { stack.apply(.push(screen), ctx) }
        stack.apply(.quit, ctx)
        XCTAssertFalse(stack.hasQuit)
        XCTAssertTrue(stack.active === busy)
        stack.apply(.quit, ctx)
        XCTAssertTrue(stack.hasQuit)
    }
}

private final class BusyScreen: Screen {
    var page: Page { Page("", keys: []) }
    func render(into surface: Surface, rect: Rect, ctx: AppContext) {}
    func handle(_ key: KeyEvent, ctx: AppContext) -> Route { .none }
    func mayQuit(_ ctx: AppContext) -> Bool { false }
}
