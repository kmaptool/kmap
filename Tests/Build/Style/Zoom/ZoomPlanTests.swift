import XCTest

@testable import kmap

/// The ladders skip numbers: there is no rung at 20, so mkgmap draws 20 from 21.
final class ZoomPlanTests: XCTestCase {
    private let smooth = ZoomRungs(levels: LevelsProfile.smooth.levels)

    func testARuleLandsOnTheFinestRungThatCanHoldIt() {
        XCTAssertEqual(smooth.bits, [24, 23, 22, 21, 19, 18, 17])
        XCTAssertEqual(smooth.rung(forResolution: 24), 0)
        XCTAssertEqual(smooth.rung(forResolution: 22), 2)
        XCTAssertEqual(smooth.rung(forResolution: 20), 3)
    }

    func testARungOffTheEndIsTheEnd() {
        XCTAssertEqual(smooth.resolution(atRung: 4), 19)
        XCTAssertEqual(smooth.resolution(atRung: 9), 17)
        XCTAssertEqual(smooth.resolution(atRung: -1), 24)
        XCTAssertNil(ZoomRungs(levels: "none").resolution(atRung: 0))
    }

    func testTheStandardLadderHasItsOwnRungs() {
        let standard = ZoomRungs(levels: LevelsProfile.standard.levels)
        XCTAssertEqual(standard.bits, [24, 22, 20, 18])
    }

    private func family(_ id: String) -> ZoomFamily { ZoomFamily.all.first(where: { $0.id == id })! }

    func testAFamilyClaimsItsOwnTagsAndNothingNearThem() {
        let woodland = family("woodland")
        XCTAssertTrue(woodland.claims("landuse=forest | landuse=wood ", in: "polygons"))
        XCTAssertTrue(woodland.claims("natural=scrub ", in: "polygons"))
        XCTAssertFalse(woodland.claims("landuse=forestry ", in: "polygons"))
        XCTAssertFalse(woodland.claims("natural=wood_stack ", in: "polygons"))
        XCTAssertFalse(woodland.claims("highway=path ", in: "polygons"))
    }

    func testAKeyPatternClaimsAnyValue() {
        let railways = family("railways")
        XCTAssertTrue(railways.claims("railway=rail ", in: "lines"))
        XCTAssertTrue(railways.claims("aerialway=chair_lift & name!=* ", in: "lines"))
        XCTAssertFalse(railways.claims("highway=service & service=siding ", in: "lines"))
    }

    func testTheContoursClaimOnlyTheirOwnFile() {
        let contours = family("contours")
        // The file holds nothing else.
        XCTAssertTrue(contours.claims("", in: "inc/contour_lines"))
        XCTAssertFalse(contours.claims("landuse=forest ", in: "polygons"))
        XCTAssertFalse(contours.claims("highway=path ", in: "lines"))
    }

    func testTheNarrowFamilyWinsATie() {
        // Trails come first in the list.
        let claimed = ZoomFamily.all.first { $0.claims("highway=track ", in: "lines") }
        XCTAssertEqual(claimed?.id, "trails")
        XCTAssertEqual(ZoomFamily.all.first { $0.claims("landuse=forest ", in: "polygons") }?.id, "woodland")
    }

    func testTheBuiltInPlansSayNothing() {
        for plan in ZoomPlan.builtins {
            XCTAssertFalse(plan.movesAnything, "\(plan.name) should be the style as it comes")
            XCTAssertTrue(plan.isBuiltin)
        }
    }

    func testAWindowIsARunWhicheverWayItIsGiven() {
        // The editor builds 1 end at a time.
        XCTAssertEqual(ZoomWindow(finest: 1, coarsest: 4).rungs, 1...4)
        XCTAssertEqual(ZoomWindow(finest: 4, coarsest: 1).rungs, 1...4)
        XCTAssertEqual(ZoomWindow(finest: 2, coarsest: 2).count, 1)
        XCTAssertTrue(ZoomWindow(finest: 1, coarsest: 4).contains(3))
        XCTAssertFalse(ZoomWindow(finest: 1, coarsest: 4).contains(5))
    }

    func testAFamilyBackAtItsOwnRungsLeavesNoTrace() {
        var plan = ZoomPlan(id: "mine", name: "Mine", levelsID: LevelsProfile.smooth.id)
        plan.setWindow(.init(finest: 0, coarsest: 2), for: family("trails"))
        XCTAssertEqual(plan.window(family("trails"))?.rungs, 0...2)
        XCTAssertTrue(plan.movesAnything)
        plan.setWindow(nil, for: family("trails"))
        XCTAssertTrue(plan.windows.isEmpty, "an untouched family should leave no trace")
        XCTAssertFalse(plan.movesAnything)
    }
}
