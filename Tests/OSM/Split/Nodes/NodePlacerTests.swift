import XCTest

@testable import kmap

final class NodePlacerTests: SplitTestCase {
    private func placer(_ inputs: [URL], log: @escaping (String) -> Void = { _ in }) -> NodePlacer {
        NodePlacer(
            inputs: SplitInputs(inputs),
            lookup: AreaLookup(areas: sideBySide),
            log: log
        )
    }

    func testANodeIsInItsTileOnTheBorderInBothAndBeyondInNone() throws {
        let input = try extract("place.osm.pbf", nodes: [(1, 100), (2, 2048), (3, 4000), (4, 9000)])
        let nodes = try placer([input]).place(counted: nil)
        func areas(_ id: Int64) -> [UInt16]? { nodes.areas(ofNode: id) }
        XCTAssertEqual(areas(1), [0])
        XCTAssertEqual(areas(2), [0, 1])
        XCTAssertEqual(areas(3), [1])
        XCTAssertEqual(nodes.table.value(for: 4), AreaNames.outside(on: .east))
        XCTAssertNil(nodes.table.value(for: 5))
    }

    func testANodeInTheNeighboursBandKeepsItsTileAndGivesTheShapeToBoth() throws {
        let past = 2048 + TileOverlap.shape / Self.fixtureScale / 2
        let input = try extract("band.osm.pbf", nodes: [(1, past)])
        let nodes = try placer([input]).place(counted: nil)
        let value = try XCTUnwrap(nodes.table.value(for: 1))
        XCTAssertEqual(nodes.names.areas(value), [1])
        XCTAssertEqual(nodes.names.places(of: value, forShape: true).map(nodes.names.area), [0, 1])
    }

    func testTheCountGivenChangesNoAnswer() throws {
        let input = try extract("counted.osm.pbf", nodes: (1...3000).map { (Int64($0), Int32($0)) })
        let read = try placer([input]).place(counted: nil)
        let given = try placer([input]).place(counted: 1)
        XCTAssertEqual(given.table.count, 3000)
        for id: Int64 in 1...3000 {
            XCTAssertEqual(
                read.areas(ofNode: id),
                given.areas(ofNode: id),
                "node \(id)"
            )
        }
    }

    func testEveryFileEndIsMarked() throws {
        let first = try extract("a.osm.pbf", nodes: [(1, 100), (2, 200)])
        let second = try extract("b.osm.pbf", nodes: [(2, 200), (3, 300), (4, 400)])
        XCTAssertEqual(try placer([first, second]).place(counted: nil).table.files, 2)
    }

    func testAnInputOutOfOrderIsSaid() throws {
        let lines = Locked<[String]>([])
        let input = try nodeFile("shuffled.osm.pbf", [[(5, 0.01, 0.01)], [(2, 0.01, 0.01)]])
        _ = try placer([input]) { line in lines.withLock { $0.append(line) } }.place(counted: nil)
        XCTAssertTrue(lines.withLock { $0 }.contains { $0.contains("shuffled.osm.pbf") && $0.contains("out of order") })
    }
}
