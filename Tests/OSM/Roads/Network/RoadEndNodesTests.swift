import XCTest

@testable import kmap

final class RoadEndNodesTests: PBFTestCase {
    private func found(_ tags: [Int64], strings: [String]) throws -> RoadEndNodes {
        let url = path("\(UUID().uuidString).osm.pbf")
        try write(rawBlob(kind: PBFSchema.dataBlob, payload: blockWithDenseTags(tags, strings: strings)), to: url)
        var sink = RoadEndNodes()
        try PBFReader(url: url).read(into: &sink)
        return sink
    }

    func testDeadEndsAndGatesAreNotedOnceEach() throws {
        let strings = ["", "noexit", "yes", "barrier", "lift_gate", "no", "gate"]
        XCTAssertEqual(try found([1, 2, 0], strings: strings).noExit, [1])
        XCTAssertEqual(try found([1, 5, 0], strings: strings).noExit, [])
        XCTAssertEqual(try found([3, 2, 0], strings: strings).gates, [])
        XCTAssertEqual(try found([1, 6, 4, 2, 0], strings: strings).gates, [], "the words under another key")
        let both = try found([3, 4, 1, 2, 3, 6, 1, 2, 0], strings: strings)
        XCTAssertEqual(both.noExit, [1])
        XCTAssertEqual(both.gates, [1])
        XCTAssertEqual(both.nodes.ids, [1])
    }

    /// The format does not forbid a string twice in a table.
    func testEveryCopyOfAWordCounts() throws {
        let strings = ["", "noexit", "yes", "noexit", "yes", "barrier", "gate", "barrier", "gate"]
        for (key, value) in [(1, 2), (1, 4), (3, 2), (3, 4)] as [(Int64, Int64)] {
            XCTAssertEqual(try found([key, value, 0], strings: strings).noExit, [1])
            XCTAssertEqual(try found([key + 4, value + 4, 0], strings: strings).gates, [1])
        }
    }

    func testATagOutsideTheStringsIsNone() throws {
        let sink = try found([99, 2, 1, -1, 0], strings: ["", "noexit", "yes"])
        XCTAssertEqual(sink.noExit, [])
        XCTAssertEqual(sink.nodes.ids, [1])
    }
}
