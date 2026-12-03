import XCTest

@testable import kmap

final class NodeDensityTests: XCTestCase {
    private func add(_ lat: Int32, _ lon: Int32, to density: inout NodeDensity) {
        density.node(
            id: 1,
            lat: MapUnits.degrees(lat << 11) + 0.001,
            lon: MapUnits.degrees(lon << 11) + 0.001,
            tags: [],
            block: OSMBlock()
        )
    }

    private func cells(_ density: NodeDensity) -> [String: Int32] {
        var out: [String: Int32] = [:]
        density.forEachCell { out["\($0),\($1)"] = $2 }
        return out
    }

    func testNodesOutsideEveryClipAreNotCounted() {
        let clips = [
            GridRect(minLat: -3, minLon: -3, maxLat: 0, maxLon: 0), GridRect(minLat: 5, minLon: 5, maxLat: 7, maxLon: 7)
        ]
        var density = NodeDensity(clips: clips)
        for (lat, lon) in [(-3, -3), (-1, -1), (-1, -1), (0, 0), (3, 3), (6, 6), (7, 6)] as [(Int32, Int32)] {
            add(lat, lon, to: &density)
        }
        XCTAssertEqual(density.total, 4)
        XCTAssertEqual(cells(density), ["-3,-3": 1, "-1,-1": 2, "6,6": 1])
    }

    func testPartsMergeToTheWholeWithAGridAndWithout() {
        for clips in [[], [GridRect(minLat: -9, minLon: -9, maxLat: 9, maxLon: 9)]] {
            var whole = NodeDensity(clips: clips), first = whole, second = whole
            for at in Int32(-8)..<8 {
                add(at, at / 2, to: &whole)
                if at % 3 == 0 { add(at, at / 2, to: &first) } else { add(at, at / 2, to: &second) }
            }
            first.merge(second)
            XCTAssertEqual(cells(first), cells(whole))
            XCTAssertEqual(first.total, whole.total)
        }
    }
}
