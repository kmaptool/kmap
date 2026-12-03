import XCTest

@testable import kmap

final class RunBatchTests: XCTestCase {
    private func run(_ ids: ClosedRange<Int64>, tag: String) -> PBFWriter.WayChunk {
        var run = PBFWriter.WayChunk()
        run.strings = ["unused", "name", tag]
        for id in ids {
            run.ids.append(id)
            run.refs += [id * 10, id * 10 + 1]
            run.refEnds.append(Int32(run.refs.count))
            run.tags += [1, 2]
            run.tagEnds.append(Int32(run.tags.count))
        }
        return run
    }

    func testBatchesAreCutAtTheLimitWhateverTheRuns() {
        var batch = RunBatch<PBFWriter.WayChunk>(limit: 100)
        var written: [[PBFWriter.Way]] = [], slices: [Int] = []
        func write(_ batch: [RunBatch<PBFWriter.WayChunk>.Slice]) {
            slices.append(batch.count)
            written.append(batch.flatMap { $0.chunk.ways($0.range) })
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
