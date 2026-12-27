import XCTest

@testable import kmap

final class HGTDraftTests: XCTestCase {
    private let side = HGTGrid.threeArcSeconds.side

    private func draft(_ height: (_ row: Int, _ column: Int) -> Double) -> HGTDraft {
        var draft = HGTDraft(.threeArcSeconds, margin: HGTMargin(west: 0, east: 2, north: 0, south: 1))
        for row in 0..<side { draft.set(row: row, (0..<side).map { height(row, $0) }) }
        return draft
    }

    func testTheHeightsAreCounted() {
        XCTAssertEqual(draft { row, _ in row < 10 ? 5 : .nan }.known, 10 * side)
    }

    /// Those of the margin are of the neighbours.
    func testTheHeightsOfTheCellItselfAreToldFromTheMargin() {
        let last = side - 1
        for (row, column, isOwn) in [(5, last, false), (5, last - 1, false), (last, 5, false), (5, last - 2, true)] {
            XCTAssertEqual(draft { $0 == row && $1 == column ? 5 : .nan }.hasOwn, isOwn, "\(row) \(column)")
        }
    }

    func testTheMarginMayBeOnAnySide() {
        let margin = HGTMargin(west: 2, east: 0, north: 1, south: 0), last = side - 1
        for (row, column, isOwn) in [(5, 1, false), (0, 5, false), (5, 2, true), (last, last, true)] {
            var draft = HGTDraft(.threeArcSeconds, margin: margin)
            for at in 0..<side { draft.set(row: at, (0..<side).map { at == row && $0 == column ? 5 : .nan }) }
            XCTAssertEqual(draft.hasOwn, isOwn, "\(row) \(column)")
        }
    }

    /// 1 sample wide or high, and no node on it.
    func testARasterBetween2NodesHasNoHeightsOfItsOwn() {
        for margin in [
            HGTMargin(west: 7, east: side - 7, north: 0, south: 0),
            HGTMargin(west: 0, east: 0, north: 7, south: side - 7),
            HGTMargin(west: 7, east: side - 7, north: 7, south: side - 7)
        ] {
            var draft = HGTDraft(.threeArcSeconds, margin: margin)
            for row in 0..<side { draft.set(row: row, [Double](repeating: 5, count: side)) }
            XCTAssertFalse(draft.hasOwn)
        }
    }

    /// Of the edges, the margin and the line beside it.
    func testHolesAreNotedAlongTheEdges() {
        let holes = [(0, 7), (7, 0), (7, side - 3), (7, side - 1), (side - 2, 7), (side - 1, 7)]
        let inside = [(1, 7), (7, 1), (7, side - 4), (side - 3, 7)]
        let draft = draft { row, column in (holes + inside).contains { $0 == (row, column) } ? .nan : 0 }
        XCTAssertEqual(draft.holes, Set(holes.map { $0.0 * side + $0.1 }))
    }

    private let last = HGTGrid.threeArcSeconds.side - 1

    /// No height in the margin but where `known` has one.
    private func filled(
        _ margin: HGTMargin,
        known: [Int: Double] = [:],
        _ height: (_ row: Int, _ column: Int) -> Double
    ) -> (draft: HGTDraft, edges: [HGTEdge]) {
        var draft = HGTDraft(.threeArcSeconds, margin: margin)
        for row in 0..<side {
            let heights = (0..<side).map { column in
                row < margin.north || row > last - margin.south || column < margin.west || column > last - margin.east
                    ? known[row * side + column] ?? .nan : height(row, column)
            }
            draft.set(row: row, heights)
        }
        let edges = draft.fillMargin()
        return (draft, edges)
    }

    private func sample(_ draft: HGTDraft, _ row: Int, _ column: Int) -> UInt16 {
        UInt16(bigEndian: draft.tile.sample(row * side + column))
    }

    func testAMarginHasTheLastSamples() {
        let (draft, edges) = filled(HGTMargin(west: 1, east: 3, north: 1, south: 1)) { row, _ in Double(100 + row % 50)
        }
        XCTAssertEqual(edges, [.east, .west, .south, .north])
        XCTAssertEqual((0...3).map { sample(draft, 500, last - $0) }, [100, 100, 100, 100])
        XCTAssertEqual(sample(draft, 501, 0), 101)
        XCTAssertEqual(sample(draft, last, 500), UInt16(100 + (last - 1) % 50))
        XCTAssertEqual(sample(draft, 0, 500), 101)
        let corners = [sample(draft, last, last), sample(draft, last, 0), sample(draft, 0, 0)]
        XCTAssertEqual(corners, [149, 149, 101], "where 2 margins meet")
    }

    /// The raster of 1 neighbour was there at the conversion.
    func testAHeightOfAMarginStays() {
        let corner = side * side - 1, east = 9 * side + last
        let margin = HGTMargin(west: 0, east: 3, north: 0, south: 1)
        let (draft, edges) = filled(margin, known: [corner: 333, east: 800]) { _, _ in 500 }
        XCTAssertEqual(edges, [.east, .south])
        XCTAssertEqual(sample(draft, last, last), 333)
        XCTAssertEqual((0...3).map { sample(draft, 9, last - $0) }, [800, 700, 600, 500], "in line")
    }

    /// 0 m is a height.
    func testASeaWithSamplesStays() {
        let none = HGTMargin(west: 0, east: 0, north: 0, south: 0)
        let (draft, edges) = filled(none) { _, column in column == last ? 0 : 500 }
        XCTAssertEqual(edges, [])
        XCTAssertEqual(sample(draft, 5, last), 0)
    }

    /// The source has no height there.
    func testAHoleBesideTheMarginIsNotFilled() {
        let margin = HGTMargin(west: 0, east: 1, north: 0, south: 1)
        let (draft, _) = filled(margin) { row, column in row == 9 && column == last - 1 ? .nan : 500 }
        XCTAssertEqual([sample(draft, 9, last - 1), sample(draft, 9, last)], [0, 0])
        XCTAssertEqual(sample(draft, 10, last), 500)
    }
}
