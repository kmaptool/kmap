import XCTest

@testable import kmap

final class CrossedTilesTests: XCTestCase {
    private static let side = MapUnits.grain * 4

    /// 9 tiles in 3 rows, numbered from the south-west.
    private let areas = (0..<9).map { at -> TileArea in
        let row = Int32(at / 3) * side, column = Int32(at % 3) * side
        return TileArea(minLat: row, minLon: column, maxLat: row + side, maxLon: column + side)
    }

    /// Places are in tiles: (0.5, 1.5) is the middle of tile 1. A segment jumps unless `jumps` are given.
    private func crossed(
        _ places: [(Double, Double)],
        in tiles: Set<UInt16>,
        jumps: [(from: Int64, to: Int64)]? = nil,
        isShape: Bool = false,
        isWideRing: Bool = false,
        leavesTheMap: Bool = false,
        overlap: Int32 = 0,
        areas: [TileArea]? = nil
    ) -> (found: Set<UInt16>, nodes: [Int64]) {
        var refs = places.indices.map { Int64($0 + 1) }
        let coords = RingCoords(ids: refs)
        for (at, place) in places.enumerated() {
            let point = MapPoint(lat: Int32(place.0 * Double(Self.side)), lon: Int32(place.1 * Double(Self.side)))
            coords.put(point, at: at, file: 0)
        }
        if isWideRing { refs.append(1) }
        let span = WaySpan(
            tiles: tiles,
            jumps: jumps ?? zip(refs, refs.dropFirst()).map { (from: $0, to: $1) },
            isShape: isShape,
            isWideRing: isWideRing,
            sides: [],
            leavesTheMap: leavesTheMap
        )
        var sets = TileSets()
        let set = sets.intern(tiles)
        let crossed = CrossedTiles(areas: areas ?? self.areas, shapeOverlap: overlap, sets: sets)
        return (
            crossed.tiles(of: span, in: set, refs: refs, coords: coords), crossed.nodes(of: span, in: set, refs: refs)
        )
    }

    func testASegmentIsInEveryTileBetweenItsEnds() {
        XCTAssertEqual(crossed([(0.5, 0.5), (0.5, 2.5)], in: [0, 2]).found, [1])
        XCTAssertEqual(crossed([(0.2, 0.5), (2.5, 2.2)], in: [0, 8]).found, [1, 4, 7])
    }

    func testNeighboursHaveNothingBetweenThem() {
        let (found, nodes) = crossed([(0.5, 0.5), (0.5, 1.5)], in: [0, 1])
        XCTAssertEqual(found, [])
        XCTAssertEqual(nodes, [], "no place is read for it")
    }

    func testOnlyTheEndsOfTheJumpsAreRead() {
        let places = [(0.5, 0.4), (0.5, 0.5), (0.5, 2.5), (0.5, 2.6)]
        let (found, nodes) = crossed(places, in: [0, 2], jumps: [(from: 2, to: 3)])
        XCTAssertEqual(found, [1])
        XCTAssertEqual(nodes, [2, 3])
    }

    func testAWayBeyondTheMapIsInWhatItCrosses() {
        let (found, nodes) = crossed([(1.5, -0.5), (1.5, 3.5)], in: [], leavesTheMap: true)
        XCTAssertEqual(found, [3, 4, 5])
        XCTAssertEqual(nodes, [1, 2])
        XCTAssertEqual(crossed([(3.5, -0.5), (3.5, 3.5)], in: [], leavesTheMap: true).found, [])
    }

    func testARingEnclosesATileWithNoSegmentInIt() {
        let ring = [(0.5, 0.5), (0.5, 1.5), (0.5, 2.5), (1.5, 2.5), (2.5, 2.5), (2.5, 1.5), (2.5, 0.5), (1.5, 0.5)]
        let round: Set<UInt16> = [0, 1, 2, 3, 5, 6, 7, 8]
        let (found, nodes) = crossed(ring, in: round, jumps: [], isShape: true, isWideRing: true)
        XCTAssertEqual(found, [4])
        XCTAssertEqual(nodes, [1, 2, 3, 4, 5, 6, 7, 8, 1])
        XCTAssertEqual(crossed(ring, in: round, jumps: [], isShape: true).found, [], "a contour fills nothing")
        let beyond = crossed(
            [(-1, -1), (-1, 4), (4, 4), (4, -1)],
            in: [],
            jumps: [],
            isWideRing: true,
            leavesTheMap: true
        )
        XCTAssertEqual(beyond.found, Set(0..<9), "round the whole map")
    }

    func testAShapeReachesTheBandOfATileAndALineDoesNot() {
        let places = [(0.9, 0.5), (0.9, 2.5)]
        XCTAssertEqual(crossed(places, in: [0, 2], isShape: true, overlap: 2048).found, [1, 3, 4, 5])
        XCTAssertEqual(crossed(places, in: [0, 2], overlap: 2048).found, [1])
    }

    func testASegmentAcrossTheSeamIsInTheTilesOnBothSides() {
        let half = Double(MapUnits.halfCircle / Self.side)
        let areas = [half - 2, half - 1, -half, 1 - half].map { west in
            let west = Int32(west * Double(Self.side))
            return TileArea(minLat: 0, minLon: west, maxLat: Self.side, maxLon: west + Self.side)
        }
        let places = [(0.5, half - 1.5), (0.5, 1.5 - half)]
        XCTAssertEqual(crossed(places, in: [0, 3], areas: areas).found, [1, 2])
        XCTAssertEqual(crossed(places.reversed(), in: [0, 3], areas: areas).found, [1, 2])
        let ring = [(0.5, half - 1.5), (0.5, 1.5 - half), (0.6, 1.5 - half), (0.6, half - 1.5)]
        let (found, nodes) = crossed(ring, in: [0, 3], isShape: true, isWideRing: true, areas: areas)
        XCTAssertEqual(found, [1, 2])
        XCTAssertEqual(nodes, [1, 2, 3, 4, 1])
        let outside = crossed(places, in: [], leavesTheMap: true, areas: Array(areas[1...2]))
        XCTAssertEqual(outside.found, [0, 1])
    }

    func testARingEnclosesATileAcrossTheSeam() {
        let half = MapUnits.halfCircle, side = Self.side
        let areas = (0..<9).map { at -> TileArea in
            let column = Int32(at % 3), row = Int32(at / 3) * side
            let west = [half - side, -half, side - half][Int(column)]
            return TileArea(minLat: row, minLon: west, maxLat: row + side, maxLon: west + side)
        }
        let west = Double(half / side) - 0.5, middle = 0.5 - Double(half / side), east = middle + 1
        let ring = [
            (0.5, west), (0.5, middle), (0.5, east), (1.5, east), (2.5, east), (2.5, middle), (2.5, west), (1.5, west)
        ]
        let round: Set<UInt16> = [0, 1, 2, 3, 5, 6, 7, 8]
        XCTAssertEqual(crossed(ring, in: round, jumps: [], isShape: true, isWideRing: true, areas: areas).found, [4])
    }

    func testANodeWithNoPlaceHoldsNothingUp() {
        let span = WaySpan(
            tiles: [0, 2],
            jumps: [(from: 1, to: 2)],
            isShape: false,
            isWideRing: false,
            sides: [],
            leavesTheMap: false
        )
        var sets = TileSets()
        let set = sets.intern([0, 2])
        let crossed = CrossedTiles(areas: areas, shapeOverlap: 0, sets: sets)
        XCTAssertEqual(crossed.tiles(of: span, in: set, refs: [1, 2], coords: RingCoords(ids: [1, 2])), [])
    }
}
