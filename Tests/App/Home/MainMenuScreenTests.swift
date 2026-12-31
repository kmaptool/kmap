import XCTest

@testable import kmap

/// Esc goes back through the screens, but does not close kmap on the main menu, where it is easily
/// pressed once too often.
@MainActor
final class MainMenuScreenTests: XCTestCase {
    func testEscOnTheMainMenuDoesNotCloseKmap() async {
        let ctx = AppContext()
        let menu = MainMenuScreen()
        if case .none = menu.handle(.esc, ctx: ctx) {} else { XCTFail("Esc on the main menu") }
        if case .quit = menu.handle(.char("q"), ctx: ctx) {} else { XCTFail("q leaves") }
        if case .quit = menu.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("^C leaves") }
    }

    func testANumberOpensItsEntry() async {
        let ctx = AppContext(), menu = MainMenuScreen()
        for (at, item) in MainMenuItem.all.enumerated() {
            guard case .push = menu.handle(.char(Character(item.key)), ctx: ctx) else {
                return XCTFail("\(item.key) opens nothing")
            }
            XCTAssertEqual(menu.list.selected, at)
        }
    }
}
