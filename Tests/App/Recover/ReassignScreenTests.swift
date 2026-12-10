import XCTest

@testable import kmap

/// `async` throughout: Linux's test list cannot name a synchronous main-actor method.
@MainActor
final class ReassignScreenTests: XCTestCase {
    func testEscBackToTheRulesClearsTheRefusal() async {
        let style = MapStyle(
            id: "plain",
            name: "Plain",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6324,
            productID: 1
        )
        let ctx = AppContext()
        let screen = ReassignScreen(document: StyleDocument.load(style), kind: .polygon, code: 0x16) {}
        screen.stage = .target
        screen.typing = true
        screen.typed = "zz"
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNotNil(screen.notice.text)
        XCTAssertTrue(screen.notice.isError)

        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertEqual(screen.stage, .target, "the first Esc only stops the typing")
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertEqual(screen.stage, .rule)
        XCTAssertNil(screen.notice.text)
    }
}
