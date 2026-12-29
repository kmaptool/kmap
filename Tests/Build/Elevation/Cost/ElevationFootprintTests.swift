import XCTest

@testable import kmap

final class ElevationFootprintTests: XCTestCase {
    private func region(_ id: String, _ boxes: [BBox]) -> Region {
        Region(
            id: id,
            name: id,
            parentID: nil,
            pbfURL: nil,
            bbox: boxes[0],
            boxes: boxes
        )
    }

    func testCellsAreTheDegreesTheRegionsActuallyCover() {
        let one = region("a", [BBox(minLon: 33.2, minLat: 44.3, maxLon: 34.8, maxLat: 45.4)])
        let cells = ElevationFootprint.boxCells(of: [one])
        XCTAssertEqual(cells, [cell(44, 33), cell(44, 34), cell(45, 33), cell(45, 34)])
    }

    func testARegionWithoutBoxesHasTheCellsOfTheExtract() {
        let bare = Region(id: "a", name: "a", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        let extract = BBox(minLon: 33.2, minLat: 44.3, maxLon: 34.8, maxLat: 44.9)
        XCTAssertEqual(ElevationFootprint.boxCells(of: [bare], fallback: extract), [cell(44, 33), cell(44, 34)])
        XCTAssertEqual(ElevationFootprint.boxCells(of: [bare]), [])
        let boxed = region("b", [BBox(minLon: 10.2, minLat: 44.3, maxLon: 10.8, maxLat: 44.9)])
        XCTAssertEqual(ElevationFootprint.boxCells(of: [boxed], fallback: extract), [cell(44, 10)])
    }

    /// A degree cell covered by 2 regions is fetched and counted once.
    func testACellSharedByTwoRegionsIsCountedOnce() {
        let west = region("w", [BBox(minLon: 33.2, minLat: 44.3, maxLon: 34.5, maxLat: 44.8)])
        let east = region("e", [BBox(minLon: 34.2, minLat: 44.3, maxLon: 35.5, maxLat: 44.8)])
        let together = ElevationFootprint.boxCells(of: [west, east])
        XCTAssertEqual(together.count, 3, "33, 34 and 35, the 34 once")
    }

    func testTheCountIsThatOfTheCells() {
        var noise = SplitMix64(state: 7)
        for round in 0..<50 {
            let boxes = (0..<round % 6).map { _ -> BBox in
                let west = Double.random(in: -30...20, using: &noise)
                let south = Double.random(in: -30...20, using: &noise)
                let wide = Double.random(in: 0...9, using: &noise), high = Double.random(in: 0...9, using: &noise)
                return BBox(minLon: west, minLat: south, maxLon: west + wide, maxLat: south + high)
            }
            let cells = Set(boxes.flatMap(ElevationFootprint.cells))
            let count = ElevationFootprint.cellCount(of: boxes + [.empty, .empty])
            XCTAssertEqual(count, cells.count, "\(boxes)")
        }
    }

    /// The box around them all may have ground that the region does not.
    func testTheBoxesAreUsedRatherThanTheBoxAroundThem() {
        let split = region(
            "s",
            [
                BBox(minLon: 30.0, minLat: 44.0, maxLon: 31.0, maxLat: 45.0),
                BBox(minLon: 40.0, minLat: 44.0, maxLon: 41.0, maxLat: 45.0)
            ]
        )
        XCTAssertEqual(ElevationFootprint.boxCells(of: [split]).count, 2)
        // The box around both would be 11 deg wide.
        XCTAssertEqual(split.bbox.demTileCount, 1)
    }

    func testTheOutlineCutsTheCellsTheRegionNeverTouches() {
        // 3 by 3 cells, with an outline only in the south-west corner.
        let box = BBox(minLon: 30, minLat: 40, maxLon: 33, maxLat: 43)
        let all = ElevationFootprint.cells(of: box)
        XCTAssertEqual(all.count, 9)
        let corner = OutlineRing(points: [(30.2, 40.2), (30.8, 40.2), (30.8, 40.8), (30.2, 40.8), (30.2, 40.2)])
        let kept = ElevationFootprint.trim(
            all,
            to: [(region("r", [box]), RegionOutline(rings: [corner]))]
        )
        XCTAssertEqual(kept, [cell(40, 30)])
    }

    func testARegionWithoutAnOutlineKeepsEveryCellOfItsBoxes() {
        let box = BBox(minLon: 30, minLat: 40, maxLon: 32, maxLat: 42)
        let all = ElevationFootprint.cells(of: box)
        let kept = ElevationFootprint.trim(
            all,
            to: [(region("r", [box]), nil)]
        )
        XCTAssertEqual(kept.count, all.count, "no outline, no trim")
    }

    func testAMissingOutlineDoesNotLetAnotherRegionsOutlineCutItsCells() {
        // The outline of the western region does not touch the cells of the eastern one.
        let west = region("w", [BBox(minLon: 30, minLat: 40, maxLon: 31, maxLat: 41)])
        let east = region("e", [BBox(minLon: 50, minLat: 40, maxLon: 51, maxLat: 41)])
        let all = ElevationFootprint.boxCells(of: [west, east])
        let ring = OutlineRing(points: [(30.2, 40.2), (30.8, 40.2), (30.8, 40.8), (30.2, 40.8), (30.2, 40.2)])
        let kept = ElevationFootprint.trim(
            all,
            to: [
                (west, RegionOutline(rings: [ring])),
                (east, nil)
            ]
        )
        XCTAssertEqual(kept.count, 2)
    }

    /// With the cells beside its own. A country has thousands of cells.
    func testARegionWithoutAnOutlineKeepsItsBoxAndItsEdgeQuickly() {
        let wide = ElevationFootprint.cells(of: BBox(minLon: 8, minLat: 8, maxLon: 15, maxLat: 15))
        let kept = ElevationFootprint.trim(
            wide,
            to: [(region("small", [BBox(minLon: 10, minLat: 10, maxLon: 13, maxLat: 13)]), nil)]
        )
        XCTAssertEqual(
            Set(kept),
            Set((9...13).flatMap { lat in (9...13).map { cell(lat, $0) } })
        )

        let country = ElevationFootprint.cells(of: BBox(minLon: 20, minLat: 41, maxLon: 180, maxLat: 82))
        let started = Date()
        let all = ElevationFootprint.trim(
            country,
            to: [(region("russia", [BBox(minLon: 20, minLat: 41, maxLon: 180, maxLat: 82)]), nil)]
        )
        XCTAssertEqual(all.count, country.count)
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testTheCellBesideMayBeAcross180() {
        let east = region("e", [BBox(minLon: 179, minLat: 40, maxLon: 180, maxLat: 41)])
        let kept = ElevationFootprint.trim([cell(40, 179), cell(40, -180), cell(40, -179)], to: [(east, nil)])
        XCTAssertEqual(kept, [cell(40, 179), cell(40, -180)])
    }

    /// Heights are read a little past the outline.
    func testAnOutlineNearACellKeepsIt() {
        let ring = OutlineRing(points: [(30.05, 40.5), (30.5, 40.5), (30.5, 40.6), (30.05, 40.5)])
        let kept = ElevationFootprint.trim(
            [cell(40, 28), cell(40, 29), cell(40, 30), cell(40, 31)],
            to: [(region("r", [BBox(minLon: 28, minLat: 40, maxLon: 32, maxLat: 41)]), RegionOutline(rings: [ring]))]
        )
        XCTAssertEqual(kept, [cell(40, 29), cell(40, 30)])
    }

    func testAnOutlinePast180KeepsTheCellsBeyondIt() throws {
        let boxes = [
            BBox(minLon: 170, minLat: 60, maxLon: 180, maxLat: 62),
            BBox(minLon: -180, minLat: 60, maxLon: -170, maxLat: 62)
        ]
        let all = boxes.flatMap(ElevationFootprint.cells(of:))
        let ring = OutlineRing(points: [(170, 60), (190, 60), (190, 62), (170, 62)])
        XCTAssertEqual(ElevationFootprint.trim(all, to: [(region("x", boxes), RegionOutline(rings: [ring]))]), all)
    }
}
