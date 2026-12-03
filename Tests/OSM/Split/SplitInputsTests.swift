import XCTest

@testable import kmap

final class SplitInputsTests: SplitTestCase {
    private struct Sink: OSMSink {
        var ids: [Int64] = []
        mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
            ids.append(id)
        }
    }

    func testAReaderReadsItsOwnInputAndReportsItsShare() throws {
        let urls = [
            try nodeFile("a.osm.pbf", [[(1, 1, 1)]]), try nodeFile("b.osm.pbf", [[(2, 1, 1)]])
        ]
        let inputs = SplitInputs(urls)
        XCTAssertEqual(inputs.count, 2)
        XCTAssertEqual(inputs.indices, 0..<2)

        let told = Locked<[Double]>([])
        let report = ProgressReport { at in told.withLock { $0.append(at) } }
        var first = Sink(), second = Sink()
        try inputs.reader(0, reporting: report).read(into: &first)
        XCTAssertLessThan(told.withLock { $0.last } ?? 1, 0.9, "the other input is still to come")
        try inputs.reader(1, reporting: report).read(into: &second)
        XCTAssertEqual(told.withLock { $0.last } ?? 0, 1, accuracy: 1e-9)
        XCTAssertEqual(first.ids, [1])
        XCTAssertEqual(second.ids, [2])
    }

    func testAStopAskedForReachesTheReadersAndTheChecksBetween() throws {
        let url = try nodeFile("stop.osm.pbf", [[(1, 1, 1)]])
        let asked = Locked(false)
        let inputs = SplitInputs([url], shouldStop: { asked.withLock { $0 } })
        XCTAssertNoThrow(try inputs.stopIfAsked())
        asked.withLock { $0 = true }
        XCTAssertThrowsError(try inputs.stopIfAsked()) { XCTAssertTrue($0 is CancellationError) }
        var sink = Sink()
        XCTAssertThrowsError(try inputs.reader(0).read(into: &sink)) { XCTAssertTrue($0 is CancellationError) }
    }
}
