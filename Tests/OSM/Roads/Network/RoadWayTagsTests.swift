import XCTest

@testable import kmap

final class RoadWayTagsTests: XCTestCase {
    func testWaysToWalkOrDriveOnAreRoutable() {
        for kind in [
            "motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
            "residential", "service", "track", "path", "footway", "cycleway",
            "bridleway", "living_street", "road", "steps", "pedestrian"
        ] {
            XCTAssertTrue(RoadWayTags.routable.contains(kind), kind)
        }
        // Without link roads a junction would be a gap.
        for kind in [
            "motorway_link", "trunk_link", "primary_link", "secondary_link",
            "tertiary_link"
        ] {
            XCTAssertTrue(RoadWayTags.routable.contains(kind), kind)
        }
        for kind in ["proposed", "raceway", "bus_guideway", "elevator"] {
            XCTAssertFalse(RoadWayTags.routable.contains(kind), kind)
        }
    }

    /// Whether they lead round a gap. The base style has no route over a breakwater.
    func testTheStructuresWithARouteAreRouted() {
        for (kind, isRouted) in [("pier", true), ("piste:halfpipe", true), ("breakwater", false), ("jetty", false)] {
            let (way, block) = tags(["man_made", kind])
            XCTAssertEqual(way.isRouted(in: block), isRouted, kind)
        }
    }

    func testARailwayIsAnObstacleByItsWord() {
        let (rails, block) = tags(["railway", "narrow_gauge", "service", "siding"])
        XCTAssertEqual(rails.obstacle(in: block), .railway)
        XCTAssertEqual(rails.word(for: .railway, in: block), "railway")
    }

    func testAHeightIsReadHoweverItIsWritten() {
        XCTAssertEqual(RoadWayTags.metres("2,5"), 2.5)
        for text in ["3 m", "3m", "3"] { XCTAssertEqual(RoadWayTags.metres(text), 3, text) }
        for text in ["10ft", "10'", "10 feet"] { XCTAssertEqual(RoadWayTags.metres(text), 3.048, text) }
        XCTAssertTrue(RoadWayTags.metres("tall").isNaN)
        XCTAssertTrue(RoadWayTags.metres("").isNaN)
    }

    private func tags(_ pairs: [String]) -> (RoadWayTags, OSMBlock) {
        let block = block(pairs), numbers = pairs.indices.map { Int32($0) }
        let keys = numbers.filter { $0 % 2 == 0 }, values = numbers.filter { $0 % 2 == 1 }
        return (
            RoadWayTags(keys: keys[...], values: values[...], kinds: BlockWords(RoadWayTags.keys, in: block.strings)),
            block
        )
    }

    func testARoadHasItsLevel() {
        let (road, block) = tags(["highway", "path", "layer", "-1", "tunnel", "yes", "surface", "sand"])
        XCTAssertTrue(road.isRoutable(in: block))
        XCTAssertEqual(road.level(in: block), RoadLevel.of(layer: "-1", bridge: "no", tunnel: "yes"))
        XCTAssertFalse(road.isBuildingPassage(in: block))
        let (passage, other) = tags(["highway", "footway", "tunnel", "building_passage"])
        XCTAssertTrue(passage.isBuildingPassage(in: other))
    }

    func testARoadOfBothDirectionsOnTheGroundIsPlain() {
        for (key, value, isPlain) in [
            ("oneway", "no", true), ("oneway", "yes", false), ("oneway", "-1", false), ("oneway", "reversible", false),
            ("junction", "roundabout", false), ("level", "1", false), ("surface", "sand", true),
            ("bridge", "yes", false), ("tunnel", "yes", false), ("tunnel", "building_passage", false),
            ("layer", "-1", false), ("bridge", "no", true), ("layer", "0", true)
        ] {
            let (road, block) = tags(["highway", "service", key, value])
            XCTAssertEqual(road.isPlain(in: block), isPlain, "\(key)=\(value)")
        }
    }

    func testARoadHasItsClass() {
        func roadClass(_ pairs: [String]) -> RoadClass? {
            let (way, block) = tags(pairs)
            return way.roadClass(by: BlockWords(RoadWayTags.classes, in: block.strings))
        }
        for value in ["residential", "service", "track", "path", "footway", "steps"] {
            XCTAssertEqual(roadClass(["highway", value]), .small, value)
        }
        for value in ["motorway", "primary", "secondary", "tertiary", "tertiary_link", "construction"] {
            XCTAssertEqual(roadClass(["highway", value]), .large, value)
        }
        for pairs in [["highway", "platform"], ["barrier", "fence"], ["highway", "path1"]] {
            XCTAssertNil(roadClass(pairs), pairs[1])
        }
    }

    func testAnObstacleHasItsWordAndHeight() {
        let (wall, block) = tags(["barrier", "retaining_wall", "height", "2,5 m"])
        XCTAssertFalse(wall.isRoutable(in: block))
        XCTAssertEqual(wall.obstacle(in: block), .barrier)
        XCTAssertEqual(wall.word(for: .barrier, in: block), "retaining_wall")
        XCTAssertEqual(wall.height(in: block), 2.5)
    }

    func testAValueOfNoIsNoObstacle() {
        for pairs in [["barrier", "no"], ["building", "no"], ["surface", "sand"]] {
            let (way, block) = tags(pairs)
            XCTAssertNil(way.obstacle(in: block))
            XCTAssertTrue(way.height(in: block).isNaN)
        }
    }
}
