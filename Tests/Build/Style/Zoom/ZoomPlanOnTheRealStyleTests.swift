import XCTest

@testable import kmap

final class ZoomPlanOnTheRealStyleTests: XCTestCase {
    func testMovingWoodlandOnTheStyleOnDisk() async throws {
        let source = try await RealBaseStyle.directory()

        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("zoom-real-\(UUID().uuidString.prefix(8))")
        try FileManager.default.copyItem(at: source, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }

        let before = ZoomSurvey(styleAt: copy, levels: .smooth)
        let woodland = ZoomFamily.all.first(where: { $0.id == "woodland" })!
        let was = try XCTUnwrap(before.spread(woodland), "the style should have woodland in it")
        try XCTSkipUnless(was.coarsest > 0, "woodland is already at the closest rung")

        var plan = ZoomPlan(id: "t", name: "Test", levelsID: LevelsProfile.smooth.id)
        plan.setWindow(
            .init(finest: max(0, was.finest - 1), coarsest: was.coarsest - 1),
            for: woodland
        )
        try ZoomPlanPass(plan: plan, levels: .smooth).apply(to: RuleFiles(directory: copy), log: Log())

        let after = ZoomSurvey(styleAt: copy, levels: .smooth)
        let now = try XCTUnwrap(after.spread(woodland))
        XCTAssertEqual(now.rules, was.rules, "no rule should have been lost")
        XCTAssertEqual(now.coarsest, was.coarsest - 1)

        for family in ZoomFamily.all where family.id != woodland.id {
            XCTAssertEqual(
                after.spread(family),
                before.spread(family),
                "\(family.id) should not have moved"
            )
        }
    }
}
