import XCTest

@testable import kmap

final class RunBatchTests: XCTestCase {
    private func run(_ ids: ClosedRange<Int64>, tag: String) -> WayRun {
        var run = WayRun()
        run.strings = ["unused", "name", tag]
        for id in ids {
            run.tags += [1, 2]
            run.append(id, [id * 10, id * 10 + 1])
        }
        return run
    }

    func testBatchesAreCutAtTheLimitWhateverTheRuns() {
        var batch = RunBatch<WayRun>(limit: 100)
        var written: [[PBFWay]] = [], slices: [Int] = []
        func write(_ batch: [RunBatch<WayRun>.Slice]) {
            slices.append(batch.count)
            written.append(batch.flatMap { RunContents.ways($0.run, $0.range) })
        }
        // 2 small ones share a run, a large one is cut, and a small one is cut.
        let runs: [(ids: ClosedRange<Int64>, tag: String)] = [
            (1...20, "a"), (21...50, "b"), (51...160, "c"), (161...180, "d"), (181...210, "e")
        ]
        for (ids, tag) in runs { batch.add(run(ids, tag: tag), write: write) }
        XCTAssertFalse(batch.isEmpty)
        batch.flush(write: write)
        batch.flush(write: write)
        XCTAssertTrue(batch.isEmpty)
        XCTAssertEqual(written.map { $0.map(\.id) }, [Array(1...100), Array(101...200), Array(201...210)])
        XCTAssertEqual(slices, [2, 2, 1])
        for way in written.joined() {
            XCTAssertEqual(way.tags.map(\.0), ["name"])
            XCTAssertEqual(way.tags.first?.1, runs.first { $0.ids.contains(way.id) }?.tag)
            XCTAssertEqual(way.refs, [way.id * 10, way.id * 10 + 1])
        }
    }
}
