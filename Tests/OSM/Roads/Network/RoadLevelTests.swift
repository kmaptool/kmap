import XCTest

@testable import kmap

final class RoadLevelTests: XCTestCase {
    func testLevelFoldsLayerBridgeAndTunnelIntoOneNumber() {
        // Only ends of the same level meet.
        let ground = RoadLevel.of(layer: "0", bridge: "no", tunnel: "no")
        XCTAssertEqual(ground, 0)
        XCTAssertNotEqual(RoadLevel.of(layer: "1", bridge: "no", tunnel: "no"), ground)
        XCTAssertNotEqual(RoadLevel.of(layer: "0", bridge: "yes", tunnel: "no"), ground)
        XCTAssertNotEqual(RoadLevel.of(layer: "0", bridge: "no", tunnel: "yes"), ground)
        XCTAssertNotEqual(RoadLevel.of(layer: "-1", bridge: "no", tunnel: "no"), ground)
        XCTAssertNotEqual(
            RoadLevel.of(layer: "1", bridge: "yes", tunnel: "no"),
            RoadLevel.of(layer: "1", bridge: "no", tunnel: "yes")
        )
    }

    func testAnAbsurdLayerValueIsClampedRatherThanOverflowing() {
        // `layer` is free text.
        let high = RoadLevel.of(layer: "999999999", bridge: "no", tunnel: "no")
        let low = RoadLevel.of(layer: "-999999999", bridge: "no", tunnel: "no")
        XCTAssertEqual(high, RoadLevel.of(layer: "1000", bridge: "no", tunnel: "no"))
        XCTAssertEqual(low, RoadLevel.of(layer: "-1000", bridge: "no", tunnel: "no"))
        XCTAssertNotEqual(high, low)
    }

    func testANonsenseLayerReadsAsTheGround() {
        XCTAssertEqual(
            RoadLevel.of(layer: "ground floor", bridge: "no", tunnel: "no"),
            RoadLevel.of(layer: "0", bridge: "no", tunnel: "no")
        )
        XCTAssertEqual(
            RoadLevel.of(layer: "", bridge: "no", tunnel: "no"),
            RoadLevel.of(layer: "0", bridge: "no", tunnel: "no")
        )
    }

    func testARailwayIsInTheWayOnTheSameLevelOnly() {
        let level = { (layer: String, bridge: String, tunnel: String) in
            RoadLevel.of(layer: layer, bridge: bridge, tunnel: tunnel)
        }
        let ground = level("0", "no", "no"), deck = level("1", "yes", "no")
        XCTAssertTrue(RoadLevel.meets(railway: ground, ground))
        XCTAssertTrue(RoadLevel.meets(railway: level("-1", "no", "no"), ground), "a cutting")
        XCTAssertTrue(RoadLevel.meets(railway: deck, deck))
        XCTAssertFalse(RoadLevel.meets(railway: level("0", "yes", "no"), ground), "a bridge without a layer")
        XCTAssertFalse(RoadLevel.meets(railway: level("0", "no", "yes"), ground))
        XCTAssertFalse(RoadLevel.meets(railway: ground, deck))
    }

    /// A fence on a bridge often has no tag of the bridge.
    func testAnObstacleIsInTheWayOnItsOwnLayer() {
        let ground = RoadLevel.of(layer: "0", bridge: "no", tunnel: "no")
        let bridge = RoadLevel.of(layer: "0", bridge: "yes", tunnel: "no")
        let tunnel = RoadLevel.of(layer: "0", bridge: "no", tunnel: "yes")
        let above = RoadLevel.of(layer: "1", bridge: "no", tunnel: "no")
        XCTAssertTrue(RoadLevel.meets(ground, bridge))
        XCTAssertTrue(RoadLevel.meets(bridge, ground))
        XCTAssertFalse(RoadLevel.meets(ground, tunnel))
        XCTAssertFalse(RoadLevel.meets(above, ground))
    }

    func testAWayThatIsNoBridgeAndNoTunnelIsOnTheGround() {
        for layer in ["-1", "0", "1"] {
            func level(bridge: String = "no", tunnel: String = "no") -> Int32 {
                RoadLevel.of(layer: layer, bridge: bridge, tunnel: tunnel)
            }
            let raised = RoadLevel.of(layer: "2", bridge: "yes", tunnel: "no")
            for (end, line, mayEnd) in [
                (level(), RoadLevel.ground, true), (RoadLevel.ground, level(), true), (raised, level(), true),
                (level(bridge: "yes"), RoadLevel.ground, true), (level(), raised, false),
                (level(tunnel: "yes"), RoadLevel.ground, false), (RoadLevel.ground, level(tunnel: "yes"), false)
            ] {
                XCTAssertEqual(RoadLevel.mayEnd(end, on: line), mayEnd, "\(layer): \(end) \(line)")
            }
        }
    }

    func testABuildingPassageIsAtStreetLevel() {
        let street = RoadLevel.of(layer: "0", bridge: "no", tunnel: "no")
        XCTAssertEqual(RoadLevel.of(layer: "0", bridge: "no", tunnel: "building_passage"), street)
        XCTAssertNotEqual(RoadLevel.of(layer: "0", bridge: "no", tunnel: "yes"), street)
    }
}
