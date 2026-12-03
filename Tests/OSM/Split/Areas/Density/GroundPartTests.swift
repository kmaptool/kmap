import XCTest

@testable import kmap

final class GroundPartTests: XCTestCase {
    private let seam = MapUnits.halfCircle >> MapUnits.gridShift

    private func box(_ lats: Range<Int32>, _ lons: Range<Int32>) -> GridRect {
        GridRect(minLat: lats.lowerBound, minLon: lons.lowerBound, maxLat: lats.upperBound, maxLon: lons.upperBound)
    }

    func testBoxesAreApartFromSixteenCellsOnOnEitherAxis() {
        func parts(_ other: GridRect) -> Int { GroundPart.parts(of: [box(0..<10, 0..<10), other]).count }
        XCTAssertEqual(parts(box(0..<10, 25..<30)), 1)
        XCTAssertEqual(parts(box(0..<10, 26..<30)), 2)
        XCTAssertEqual(parts(box(25..<30, 0..<10)), 1)
        XCTAssertEqual(parts(box(26..<30, 0..<10)), 2)
        XCTAssertEqual(parts(box(5..<30, 5..<30)), 1, "they overlap")
    }

    func testABoxWithoutGroundIsNoPart() {
        let ground = box(0..<10, 0..<10)
        let inverted = GridRect(minLat: 500, minLon: 900, maxLat: 400, maxLon: 800)
        for nothing in [box(500..<500, 500..<600), box(500..<600, 500..<500), inverted, .nothing] {
            XCTAssertEqual(GroundPart.parts(of: [ground, nothing]).count, 1, "\(nothing)")
            XCTAssertEqual(GroundPart.parts(of: [nothing]).count, 0, "\(nothing)")
        }
    }

    func testABoxBetweenTwoPartsJoinsThemInAnyOrder() {
        let boxes = [box(0..<10, 0..<10), box(0..<10, 60..<70), box(0..<10, 20..<50)]
        for order in [[0, 1, 2], [2, 1, 0], [1, 2, 0], [0, 2, 1]] {
            let parts = GroundPart.parts(of: order.map { boxes[$0] })
            XCTAssertEqual(parts.count, 1)
            XCTAssertTrue(parts[0].contains(lat: 0, lon: 0) && parts[0].contains(lat: 9, lon: 69))
            XCTAssertFalse(parts[0].contains(lat: 0, lon: 70))
        }
    }

    func testGroundOnBothSidesOf180IsOnePartThatLeavesTheRestOfTheCircleOut() {
        let sides = [box(0..<10, seam - 40..<seam), box(5..<20, -seam..<(-seam + 30))]
        for boxes in [sides, sides.reversed()] {
            let parts = GroundPart.parts(of: boxes + [box(0..<10, 100..<200)])
            XCTAssertEqual(parts.count, 2)
            let across = parts.first { $0.contains(lat: 0, lon: seam - 1) }
            XCTAssertEqual(across?.contains(lat: 19, lon: -seam), true)
            XCTAssertEqual(across?.contains(lat: 0, lon: 150), false)
        }
    }

    func testABoxRoundTheWholeCircleHoldsEveryColumn() {
        let parts = GroundPart.parts(of: [box(0..<10, -seam..<seam), box(0..<10, 100..<200), box(50..<60, 0..<10)])
        XCTAssertEqual(parts.count, 2)
        XCTAssertTrue(parts.contains { $0.contains(lat: 0, lon: -seam) && $0.contains(lat: 0, lon: seam - 1) })
    }

    /// Against a plain walk over every pair of boxes.
    func testEveryCellOfABoxIsInExactlyOnePartAndPartsAreApart() {
        var random = SplitMix64(state: 180)
        for _ in 0..<300 {
            let boxes = (0..<Int.random(in: 1...7, using: &random)).map { _ -> GridRect in
                let lat = Int32.random(in: -200...200, using: &random)
                let lon = Int32.random(in: -seam..<seam, using: &random) / 8 * 8
                return box(
                    lat..<lat + .random(in: 1...60, using: &random),
                    lon..<min(seam, lon + .random(in: 1...900, using: &random))
                )
            }
            let parts = GroundPart.parts(of: boxes)
            let owners = boxes.map { box in
                parts.indices.filter { at in
                    [box.minLon, box.maxLon - 1].allSatisfy { lon in
                        [box.minLat, box.maxLat - 1].allSatisfy { parts[at].contains(lat: $0, lon: lon) }
                    }
                }
            }
            XCTAssertTrue(owners.allSatisfy { $0.count == 1 }, "\(boxes)")
            for (a, b) in zip(boxes.indices.dropLast(), boxes.indices.dropFirst()) where owners[a] != owners[b] {
                let lats = max(boxes[a].minLat - boxes[b].maxLat, boxes[b].minLat - boxes[a].maxLat)
                let direct = max(boxes[a].minLon - boxes[b].maxLon, boxes[b].minLon - boxes[a].maxLon)
                let back = seam * 2 - max(boxes[a].maxLon, boxes[b].maxLon) + min(boxes[a].minLon, boxes[b].minLon)
                XCTAssertTrue(lats >= 16 || min(direct, back) >= 16, "\(boxes[a]) \(boxes[b])")
            }
        }
    }
}
