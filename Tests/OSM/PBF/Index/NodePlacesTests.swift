import CVector
import XCTest

@testable import kmap

final class NodePlacesTests: XCTestCase {
    private func block(_ pairs: [(Int64, Double, Double)]) -> BlockNodes {
        var out = BlockNodes()
        for (id, lat, lon) in pairs {
            out.ids.append(id); out.lat.append(lat); out.lon.append(lon)
        }
        return out
    }

    private static func degrees(_ id: Int64) -> Double { Double(id) * 1e-5 }

    /// A road to it would be endless for the repair.
    func testANodeOffTheEarthIsNotInTheFile() {
        var places = NodePlaces(wanted: [1, 2, 3, 4])
        places.take(block([(1, 90.1, 0), (2, 0, -400), (3, -90, -180), (4, 0, 180.5)]))
        XCTAssertNil(places.place(of: 1))
        XCTAssertNil(places.place(of: 2))
        XCTAssertNotNil(places.place(of: 3))
        XCTAssertNotNil(places.place(of: 4), "a tile across 180 deg")
    }

    func testItPicksTheWantedNodesOutOfAFileHoldingManyMore() {
        var places = NodePlaces(wanted: [2, 5, 9])
        places.take(
            block([
                (1, 1, 1), (2, 20, 30), (3, 3, 3), (5, 50, 60),
                (7, 7, 7), (9, 90, 100)
            ])
        )
        XCTAssertEqual(places.place(of: 2)?.lat, 20)
        XCTAssertEqual(places.place(of: 5)?.lon, 60)
        XCTAssertEqual(places.place(of: 9)?.lat, 90)
        XCTAssertNil(places.place(of: 3))  // in the file, not wanted
        XCTAssertNil(places.place(of: 4))  // in neither
    }

    func testANodeTheFileDoesNotCarryStaysUnknownRatherThanBecomingZero() {
        var places = NodePlaces(wanted: [2, 5, 9])
        places.take(block([(2, 20, 30), (9, 90, 100)]))
        XCTAssertNil(places.place(of: 5))
        XCTAssertNotNil(places.place(of: 2))
        XCTAssertNotNil(places.place(of: 9))
    }

    /// As the map takes it.
    func testOfARepeatedNodeTheLastCopyCounts() {
        for blocks in [[[(5, 1, 1), (5, 50, 60), (9, 9, 9)]], [[(5, 1, 1)], [(5, 50, 60), (9, 9, 9)]]] {
            var places = NodePlaces(wanted: [2, 5, 9])
            for nodes in blocks { places.take(block(nodes.map { (Int64($0.0), Double($0.1), Double($0.2)) })) }
            XCTAssertEqual(places.place(of: 5)?.lat, 50)
            XCTAssertEqual(places.place(of: 9)?.lat, 9)
        }
    }

    func testTheWalkContinuesAcrossBlocks() {
        var places = NodePlaces(wanted: [2, 5, 9])
        places.take(block([(1, 1, 1), (2, 20, 30)]))
        places.take(block([(5, 50, 60)]))
        places.take(block([(8, 8, 8), (9, 90, 100)]))
        for id in [Int64(2), 5, 9] { XCTAssertNotNil(places.place(of: id), "\(id)") }
    }

    func testAFileWhoseIdsDoNotAscendIsStillReadCorrectly() {
        var places = NodePlaces(wanted: [2, 5, 9])
        places.take(block([(5, 50, 60), (9, 90, 100)]))
        places.take(block([(2, 20, 30)]))  // back down
        XCTAssertEqual(places.place(of: 2)?.lat, 20)
        XCTAssertEqual(places.place(of: 5)?.lat, 50)
        XCTAssertEqual(places.place(of: 9)?.lat, 90)
    }

    /// As -1, -2, -3.
    func testDescendingIdsAreFoundWithoutAWalkPerNode() {
        let count = 2_000
        var places = NodePlaces(wanted: (1...Int64(count)).map { $0 })
        places.take(block((1...Int64(count)).reversed().map { ($0, Self.degrees($0), 0) }))
        XCTAssertEqual(places.place(of: 1)?.lat, Self.degrees(1))
        XCTAssertEqual(places.place(of: Int64(count))?.lat, Self.degrees(Int64(count)))

        let growth = TimeGrowth.over4Times(10_000) { (size: Int) -> (NodePlaces, BlockNodes) in
            (NodePlaces(wanted: (1...Int64(size)).map { $0 }), block((1...Int64(size)).reversed().map { ($0, 1, 1) }))
        } work: { places, nodes in
            var places = places
            places.take(nodes)
        }
        XCTAssertLessThan(growth, TimeGrowth.mostOfLinear, "a walk per node")
    }

    /// Of 1 block and of many.
    func testLookingUpManyAtOnceAnswersAsOneAtATime() {
        var random = SplitMix64(state: 86)
        for size in [50, 100_003] {
            var wanted: [Int64] = []
            var id: Int64 = -500
            for _ in 0..<size {
                id += Int64.random(in: 1...9, using: &random)
                wanted.append(id)
            }
            var places = NodePlaces(wanted: wanted)
            let carried = wanted.enumerated().filter { $0.offset % 3 != 0 }.map(\.element)
            places.take(block(carried.map { ($0, Self.degrees($0), Self.degrees($0 * 3)) }))
            let asked = (0..<40_000).map { _ in Int64.random(in: -600...(id + 50), using: &random) }
            var slots = [Int64](repeating: 7, count: asked.count)
            asked.withUnsafeBufferPointer { ids in
                slots.withUnsafeMutableBufferPointer { places.slots(of: ids, into: $0.baseAddress!) }
            }
            for (i, one) in asked.enumerated() {
                let place = places.place(of: one)
                XCTAssertEqual(slots[i] >= 0, place != nil, "\(one)")
                if slots[i] >= 0 {
                    XCTAssertEqual(places.lat[Int(slots[i])], place?.lat)
                    XCTAssertEqual(places.lon[Int(slots[i])], place?.lon)
                }
            }
        }
    }

    func testNegativeIdsAreOrdinaryHere() {
        var places = NodePlaces(wanted: [-9, -2, 4])
        places.take(block([(-9, 1, 1), (-5, 0, 0), (-2, 2, 2), (4, 4, 4)]))
        XCTAssertEqual(places.place(of: -9)?.lat, 1)
        XCTAssertEqual(places.place(of: -2)?.lat, 2)
        XCTAssertEqual(places.place(of: 4)?.lat, 4)
    }

    func testAskingForNothingIsNotAnError() {
        var places = NodePlaces(wanted: [])
        places.take(block([(1, 1, 1), (2, 2, 2)]))
        XCTAssertNil(places.place(of: 1))
        XCTAssertNil(places.index(of: 1))
    }

    func testTheLookupIsRightWithAnyNumberOfIDs() {
        for count in [10, 4096, 4097, 20_000] {
            let wanted = (0..<count).map { Int64($0) * 3 }
            var places = NodePlaces(wanted: wanted)
            places.take(block(wanted.map { ($0, Self.degrees($0), Self.degrees($0) + 0.5) }))
            for probe in [0, 1, count / 2, count - 1] {
                XCTAssertEqual(places.index(of: wanted[probe]), probe, "\(count) at \(probe)")
                XCTAssertEqual(
                    places.place(of: wanted[probe])?.lat,
                    Self.degrees(wanted[probe]),
                    "\(count) at \(probe)"
                )
            }
            XCTAssertNil(places.index(of: wanted[count / 2] + 1), "\(count)")
            XCTAssertNil(places.index(of: -1), "\(count)")
            XCTAssertNil(places.index(of: wanted[count - 1] + 1), "\(count)")
        }
    }

    func testAnIdSittingExactlyOnAFenceIsFound() {
        // There is a fence at every 4096th id.
        let wanted = (0..<20_000).map { Int64($0) * 7 }
        var places = NodePlaces(wanted: wanted)
        places.take(block(wanted.map { ($0, Self.degrees($0), 0) }))
        for index in [4096, 8192, 12_288, 16_384, 4095, 4097] {
            XCTAssertEqual(places.index(of: wanted[index]), index, "\(index)")
        }
    }

    func testEveryWantedIdIsFoundAndNothingElseIs() {
        var random = SplitMix64(state: 12345)
        var ids = Set<Int64>()
        while ids.count < 9000 {
            ids.insert(Int64(random.next() % 500_000))
        }
        let wanted = ids.sorted()
        var places = NodePlaces(wanted: wanted)
        places.take(block(wanted.map { ($0, Self.degrees($0), Self.degrees(-$0)) }))
        for id in wanted {
            XCTAssertEqual(places.place(of: id)?.lat, Self.degrees(id))
            XCTAssertEqual(places.place(of: id)?.lon, Self.degrees(-id))
        }
        for candidate in Int64(0)..<500_000 where !ids.contains(candidate) {
            XCTAssertNil(places.index(of: candidate), "\(candidate) was never asked for")
        }
    }
}
