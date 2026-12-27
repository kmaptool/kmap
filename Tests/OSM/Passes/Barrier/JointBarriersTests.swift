import XCTest

@testable import kmap

final class JointBarriersTests: XCTestCase {
    /// 1 extract lacks the road of a gate on the border.
    func testABarrierHasTheStrongestKindOfAllTheExtracts() {
        let parts = [
            [1: .none, 2: .path, 3: .fence, 5: .none], [1: .minor, 2: .path, 4: .major, 5: .path], [1: .fence]
        ]
        .map { (kinds: [Int64: BarrierWayKind]) in BarrierTags(kinds: kinds) }
        for order in [parts, parts.reversed()] {
            let joint = JointBarriers(order), shares = order.indices.map { joint.share(of: $0).kinds }
            let found = order.count == 3 && order[0].kinds.count == 1 ? shares.reversed() : shares
            XCTAssertEqual(
                found,
                [
                    [1: .minor, 2: .path, 3: .fence, 5: .path], [1: .minor, 2: .path, 4: .major, 5: .path], [1: .minor]
                ]
            )
        }
    }

    /// Of the ways 1-2-3 and 3-4, the first extract lacks the second. Both have the first.
    func testAnEndOfAViaFerrataInOneExtractMayNotBeOneOfTheRoute() {
        func tally(_ ways: [Int64: [Int64]]) -> BarrierTags {
            var tally = FerrataEndsTally()
            for (id, refs) in ways { tally.note(way: id, highway: "via_ferrata", refs: refs[...]) }
            return BarrierTags(ferratas: tally)
        }
        // The branch 2-5 is in the second extract only, and 2 ends a way in the first.
        let branch = JointBarriers([tally([1: [1, 2]]), tally([2: [4, 2, 5]])])
        for region in 0...1 { XCTAssertEqual(branch.share(of: region).ferratas.routeEnds(after: [:]), [1, 4, 5]) }
        let joint = JointBarriers([tally([1: [1, 2, 3]]), tally([1: [1, 2, 3], 2: [3, 4]])])
        for region in 0...1 { XCTAssertEqual(joint.share(of: region).ferratas.routeEnds(after: [:]), [1, 4]) }
    }
}
