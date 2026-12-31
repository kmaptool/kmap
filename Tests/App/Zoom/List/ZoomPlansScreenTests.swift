import XCTest

@testable import kmap

@MainActor
final class ZoomPlansScreenTests: ScreenTestCase {
    /// Another kmap has deleted the plan.
    func testARenameAndADeletionOfAGonePlanAreRefused() async throws {
        let store = ZoomPlanStore(ctx.settings)
        for keys: [KeyEvent] in [[.char("r"), .char("2"), .enter], [.char("d"), .char("y")]] {
            let screen = ZoomPlansScreen()
            drawn(screen)
            let plan = store.copy(try XCTUnwrap(screen.plans.first), named: "zz gone")
            drawn(screen)
            screen.list.selected = try XCTUnwrap(screen.plans.firstIndex { $0.id == plan.id })
            press(keys[0], on: screen)
            XCTAssertTrue(ZoomPlanStore(SettingsStore()).delete(plan.id))
            for key in keys.dropFirst() { press(key, on: screen) }
            XCTAssertTrue(screen.notice.isError)
            XCTAssertEqual(screen.notice.text, t("%@ is already gone — another kmap deleted it", "zz gone"))
            XCTAssertNil(screen.plans.first { $0.id == plan.id })
        }
    }
}
