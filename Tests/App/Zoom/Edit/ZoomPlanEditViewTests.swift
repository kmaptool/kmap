import XCTest

@testable import kmap

/// There is a gap between the scales over the columns of the grid.
@MainActor
final class ZoomPlanEditViewTests: XCTestCase {
    func testNoScaleRunsIntoTheNext() async {
        let ctx = AppContext()
        let was = L10n.current
        defer { L10n.use(was) }
        for language in [Lang.en, .ru] {
            L10n.use(language)
            for plan in ZoomPlan.builtins {
                let screen = ZoomPlanEditScreen(plan: plan, settings: ctx.settings)
                for (width, height) in [(110, 40), (80, 30)] {
                    let surface = Surface()
                    surface.resize(width, height)
                    surface.clear(ctx.theme.base)
                    screen.render(into: surface, rect: Rect(x: 2, y: 2, w: width - 4, h: height - 4), ctx: ctx)
                    let rows = surface.asText().split(separator: "\n")
                    for row in rows {
                        // The last letter of a scale right before the sign of the next one.
                        XCTAssertNil(
                            row.range(of: "[a-zа-я]≈", options: .regularExpression),
                            "\(plan.name) at \(width)x\(height) in \(language): \(row)"
                        )
                    }
                }
            }
        }
    }
}
