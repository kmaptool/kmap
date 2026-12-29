import XCTest

@testable import kmap

final class RuleWitnessesTests: PortTestCase {
    func testTheObjectsOfTheRuleGoBeforeThoseOfItsNumber() throws {
        let folder = try folder(
            lines: "highway=track [0x0a road_class=0 road_speed=1 resolution 22]\n",
            polygons: """
                landuse=grass [0x55 resolution 20]
                natural=grassland [0x55 resolution 19]
                landuse=meadow [0x55 resolution 19 continue]

                """
        )
        let numbers = ObjectNumbers(directory: folder)
        let grassland = try XCTUnwrap(numbers.read(.polygon, ["natural": "grassland"]).rule)
        let grass = try XCTUnwrap(numbers.read(.polygon, ["landuse": "grass"]).rule)
        let track = try XCTUnwrap(numbers.read(.line, ["highway": "track"]).rule)
        var report = RecoveryReport()
        let meadow = ZoomTally(count: 15, zooms: [22: 15, 24: 9])
        report.byRule = [
            .polygon: [grassland: [0x46: meadow, 0x47: ZoomTally(count: 2)], grass: [0x10: ZoomTally(count: 2)]],
            .line: [track: [0x11: ZoomTally(count: 9)]]
        ]
        let passed = numbers.read(.polygon, ["landuse": "meadow"]).passed
        XCTAssertEqual(passed.count, 1)
        report.byPassedRule = [.polygon: [passed[0]: [0x10: ZoomTally(count: 4)]]]
        report.byNumbers = [
            "landuse=grass": [RuledNumbers(numbers: [0x55], own: 0x55, isCertain: true): ["A10": Sighting(count: 87)]],
            "highway=track": [RuledNumbers(numbers: [0x0a], own: 0x0a, isCertain: true): ["L12": Sighting(count: 5)]]
        ]
        let witnesses = RuleWitnesses(report, numbers), book = DefaultRuleBookReader.book(from: folder)
        for (tag, kind, drawn) in [
            ("natural=grassland", ElementKind.area, [0x46: meadow]),
            ("landuse=grass", .area, [0x10: ZoomTally(count: 87)]),
            ("landuse=meadow", .area, [0x10: ZoomTally(count: 4)]),
            ("highway=track", .line, [0x12: ZoomTally(count: 5)])
        ] {
            let line = try XCTUnwrap(book.lines(for: tag, kind: kind)?.first)
            XCTAssertEqual(witnesses.of(line, kind), drawn, tag)
        }
        XCTAssertEqual(witnesses.zooms(of: 0x10, .area), [:], "an object counts once")
    }

    /// By the rules that go on for 1 that does, and by the others for another.
    func testARuleOfTooFewObjectsIsForeignByThoseOfTheSameKeyAndNumber() throws {
        let folder = try folder(
            lines: "",
            polygons: """
                sport=chess [0x55 resolution 20]
                sport=golf [0x55 resolution 20]
                sport=polo [0x55 resolution 20 continue]
                sport=judo [0x55 resolution 20 continue]

                """
        )
        let numbers = ObjectNumbers(directory: folder), book = DefaultRuleBookReader.book(from: folder)
        let golf = try XCTUnwrap(numbers.read(.polygon, ["sport": "golf"]).rule)
        let judo = numbers.read(.polygon, ["sport": "judo"]).passed
        XCTAssertEqual(judo.count, 1)
        for (ofGolf, ofJudo) in [(0x10, 0x55), (0x55, 0x10)] {
            var report = RecoveryReport()
            report.byRule = [.polygon: [golf: [ofGolf: ZoomTally(count: 9)]]]
            report.byPassedRule = [.polygon: [judo[0]: [ofJudo: ZoomTally(count: 9)]]]
            let witnesses = RuleWitnesses(report, numbers)
            for (tag, number) in [("sport=chess", ofGolf), ("sport=polo", ofJudo)] {
                let line = try XCTUnwrap(book.lines(for: tag, kind: .area)?.first)
                XCTAssertEqual(witnesses.isForeign(line, .area), number != 0x55, tag)
            }
        }
    }

    /// The build sets `mkgmap:fast_road` itself: no road of an extract has it.
    func testARuleThatNoObjectIsKnownToHaveIsToldByThoseOfTheSameThingAndNumber() throws {
        let folder = try folder(
            lines: """
                highway=trunk & mkgmap:fast_road=yes [0x02 road_class=4 road_speed=5 resolution 14]
                highway=trunk [0x02 road_class=3 road_speed=5 resolution 16]
                highway=trunk & bridge=yes [0x03 road_class=3 road_speed=5 resolution 16]
                highway=trunk | highway=primary [0x02 road_class=3 road_speed=4 resolution 16]
                junction=roundabout [0x02 road_class=3 road_speed=1 resolution 24]

                """
        )
        let numbers = ObjectNumbers(directory: folder), book = DefaultRuleBookReader.book(from: folder)
        let trunk = ZoomTally(count: 7, zooms: [24: 7])
        var report = RecoveryReport()
        report.byRule = [
            .line: [
                1: [0x11: trunk], 2: [0x12: ZoomTally(count: 9)], 3: [0x13: ZoomTally(count: 9)],
                4: [0x14: ZoomTally(count: 9)]
            ]
        ]
        let fast = try XCTUnwrap(book.lines(for: "highway=trunk", kind: .line)?.first)
        XCTAssertTrue(fast.text.contains("fast_road"))
        XCTAssertEqual(RuleWitnesses(report, numbers).own(fast, .line), [0x11: trunk])
        report.byRoad = [1: [0x03: 7], 2: [0x06: 90]]
        XCTAssertEqual(RuleWitnesses(report, numbers).roadNumber(of: fast), 0x03)
        XCTAssertEqual(RuleWitnesses(report, numbers).ownRoadNumber(of: fast), 0x03)
        report.byRule[.line]?[0] = [0x15: trunk]
        XCTAssertEqual(RuleWitnesses(report, numbers).own(fast, .line), [0x15: trunk], "it has objects of its own")
    }

    func testARoadIsToldByTheRoutableNumberOfMostOfItsObjects() throws {
        let folder = try folder(lines: "junction=roundabout [0x0c road_class=3 road_speed=1 resolution 24 continue]\n")
        let line = try XCTUnwrap(DefaultRuleBookReader.book(from: folder).unopened(.line).first)
        for (drawn, number) in [
            ([0x02: 7, 0x06: 6, 0x10e14: 90], 0x02), ([0x02: 5], nil), ([0x06: 6, 0x02: 6], 0x02), ([0x10e14: 90], nil),
            ([:], nil)
        ] as [([Int: Int], Int?)] {
            var report = RecoveryReport()
            report.byRoad = [0: drawn]
            XCTAssertEqual(RuleWitnesses(report, ObjectNumbers(directory: folder)).roadNumber(of: line), number)
        }
        var few = RecoveryReport()
        few.byRoad = [0: [0x02: 3, 0x06: 2]]
        let witnesses = RuleWitnesses(few, ObjectNumbers(directory: folder))
        XCTAssertEqual(witnesses.roadNumber(of: line, fewest: 3), 0x02)
        XCTAssertNil(witnesses.roadNumber(of: line, fewest: 4))
    }

    /// A few service roads are drawn with the number of the streets: it is none of theirs.
    func testANumberThatDrewMoreOfAnotherRoadIsNotTheRoadsOwn() throws {
        let folder = try folder(
            lines: """
                highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
                highway=service [0x07 road_class=0 road_speed=2 resolution 23]

                """
        )
        let numbers = ObjectNumbers(directory: folder)
        let line = try XCTUnwrap(
            DefaultRuleBookReader.book(from: folder).lines(for: "highway=service", kind: .line)?.first
        )
        let street = try XCTUnwrap(numbers.read(.line, ["highway": "residential"]).rule)
        let service = try XCTUnwrap(numbers.read(.line, ["highway": "service"]).rule)
        for (streets, number) in [([0x05: 9], nil), ([0x05: 8], 0x05), ([0x05: 7], 0x05), ([0x04: 90], 0x05)]
            as [([Int: Int], Int?)]
        {
            var report = RecoveryReport()
            report.byRoad = [service: [0x05: 8], street: streets]
            XCTAssertEqual(RuleWitnesses(report, numbers).ownRoadNumber(of: line), number, "\(streets)")
        }
        XCTAssertNil(RuleWitnesses(RecoveryReport(), numbers).ownRoadNumber(of: line))
    }
}
