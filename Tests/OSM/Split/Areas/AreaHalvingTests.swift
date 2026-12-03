import XCTest

@testable import kmap

final class AreaHalvingTests: SplitTestCase {
    private func assertSamePartition(
        _ before: [TileArea],
        _ after: [TileArea],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        func cells(_ areas: [TileArea]) -> Set<Int64> {
            var out = Set<Int64>()
            for a in areas {
                var lat = a.minLat
                while lat < a.maxLat {
                    var lon = a.minLon
                    while lon < a.maxLon {
                        out.insert(Int64(lat) << 32 | Int64(UInt32(bitPattern: lon)))
                        lon += MapUnits.grain
                    }
                    lat += MapUnits.grain
                }
            }
            return out
        }
        XCTAssertEqual(cells(before), cells(after), file: file, line: line)
    }

    func testOnlyTheNamedTileIsCutAndTheGroundStaysWhole() {
        let before = [
            area(0, 0, 8192, 8192), area(0, 8192, 8192, 16384),
            area(8192, 0, 16384, 16384)
        ]
        let after = AreaHalving.halve(before, at: [1])
        XCTAssertEqual(after.count, 4)
        XCTAssertEqual(after[0].minLat, before[0].minLat)
        XCTAssertEqual(after[0].maxLon, before[0].maxLon)
        XCTAssertEqual(after[3].minLat, before[2].minLat)
        assertSamePartition(before, after)
    }

    func testTheCutFallsOnTheAlignmentGridAlongTheLongerSide() {
        let tall = area(0, 0, 16384, 4096)
        let cut = AreaHalving.halve([tall], at: [0])
        XCTAssertEqual(cut.count, 2)
        XCTAssertEqual(cut[0].maxLat, cut[1].minLat)
        XCTAssertEqual(cut[0].maxLat % MapUnits.grain, 0)
        XCTAssertEqual(cut[0].minLon, cut[1].minLon, "the cut was across the wrong axis")
        assertSamePartition([tall], cut)
    }

    func testATileOneCellWideIsLeftAloneRatherThanCutToNothing() {
        let sliver = area(0, 0, 2048, 2048)
        let out = AreaHalving.halve([sliver], at: [0])
        XCTAssertEqual(out.count, 1)
        assertSamePartition([sliver], out)
    }

    func testSeveralOverflowsAreAllCutInOneRound() {
        let before = [
            area(0, 0, 8192, 8192), area(0, 8192, 8192, 16384),
            area(8192, 0, 16384, 16384)
        ]
        let after = AreaHalving.halve(before, at: [0, 2])
        XCTAssertEqual(after.count, 5)
        assertSamePartition(before, after)
    }

    func testNoOverflowsMeansNoChangeAtAll() {
        let before = [area(0, 0, 8192, 8192), area(0, 8192, 8192, 16384)]
        let after = AreaHalving.halve(before, at: [])
        XCTAssertEqual(after.count, 2)
        assertSamePartition(before, after)
    }
}
