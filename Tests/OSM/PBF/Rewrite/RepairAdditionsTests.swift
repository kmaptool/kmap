import XCTest

@testable import kmap

final class RepairAdditionsTests: XCTestCase {
    private let bridge = RepairPlan.Bridge(
        node: 102,
        lat: 1,
        lon: 2,
        end: 7,
        word: "fence",
        height: 1.5,
        length: 3,
        middle: (lat: 1.5, lon: 2.5),
        way: 0,
        segment: 0,
        along: 0.5
    )

    private func additions(_ bridges: [RepairPlan.Bridge], extensions: [Int64] = []) -> RepairAdditions {
        var plan = RepairPlan()
        plan.bridges = bridges
        plan.extensions = extensions.map { (node: $0, lat: 5, lon: 6) }
        return RepairAdditions(plan: plan, language: "en")
    }

    func testALinkHasItsEndAndASignInItsMiddle() {
        let made = additions([bridge])
        XCTAssertEqual(made.nodes.map(\.id), [102, 103])
        XCTAssertEqual(made.nodes.map(\.lat), [1, 1.5])
        XCTAssertEqual(made.nodes.map(\.lon), [2, 2.5])
        XCTAssertTrue(made.nodes[0].tags.isEmpty)
        XCTAssertEqual(made.nodes[1].tags.map(\.0), [KmapTag.repair, "name"])
        XCTAssertEqual(made.nodes[1].tags[1].1, RepairLabel.sign("fence", 3, 1.5, "en"))
        XCTAssertEqual(made.ways.map(\.id), [102])
        XCTAssertEqual(made.ways[0].refs, [7, 102])
        XCTAssertEqual(made.ways[0].tags.map(\.0), ["highway", KmapTag.repair, "name"])
        XCTAssertEqual(made.ways[0].tags.prefix(2).map(\.1), ["path", "fence"])
        XCTAssertEqual(made.ways[0].tags[2].1, RepairLabel.link("fence", 3, 1.5, "en"))
    }

    func testAnEndAloneIsAnAdditionToo() {
        XCTAssertTrue(additions([]).isEmpty)
        let made = additions([], extensions: [100])
        XCTAssertFalse(made.isEmpty)
        XCTAssertEqual(made.nodes.map(\.id), [100])
        XCTAssertEqual(made.nodes[0].lat, 5)
        XCTAssertTrue(made.ways.isEmpty)
        XCTAssertFalse(additions([bridge]).isEmpty)
    }

    func testTheIdsAscend() {
        XCTAssertEqual(additions([bridge], extensions: [100, 104]).nodes.map(\.id), [100, 102, 103, 104])
    }
}
