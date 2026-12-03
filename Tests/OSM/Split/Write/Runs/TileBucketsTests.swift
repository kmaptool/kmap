import XCTest

@testable import kmap

final class TileBucketsTests: XCTestCase {
    private func add(_ id: Int64, to tile: UInt16, in buckets: inout TileBuckets<PBFWriter.NodeChunk>) {
        buckets.add(to: tile, from: OSMBlock()) { run, _ in
            run.ids.append(id)
            run.lats.append(1)
            run.lons.append(1)
        }
    }

    private func runs(_ buckets: TileBuckets<PBFWriter.NodeChunk>) -> [(tile: Int, run: PBFWriter.NodeChunk)] {
        var out: [(Int, PBFWriter.NodeChunk)] = []
        buckets.forEachRun { out.append(($0, $1)) }
        return out
    }

    func testEachTileHasItsElementsInTheBlocksOrder() {
        var buckets = TileBuckets<PBFWriter.NodeChunk>(tiles: 4)
        for (id, tile) in [(1, 2), (2, 0), (3, 2), (4, 3)] as [(Int64, UInt16)] { add(id, to: tile, in: &buckets) }
        let made = runs(buckets)
        XCTAssertEqual(made.map(\.tile), [2, 0, 3], "in the order first met")
        XCTAssertEqual(made.map(\.run.ids), [[1, 3], [2], [4]])
        XCTAssertEqual(made[0].run.tagEnds, [0, 0])
    }

    func testARunHandedOnCarriesNoRoomSizedForAnotherTile() {
        var buckets = TileBuckets<PBFWriter.NodeChunk>(tiles: 4)
        for id in Int64(1)...5000 { add(id, to: 0, in: &buckets) }
        buckets.clear()
        XCTAssertTrue(runs(buckets).isEmpty)
        add(9001, to: 3, in: &buckets)
        let made = runs(buckets)
        XCTAssertEqual(made.map(\.tile), [3])
        XCTAssertEqual(made[0].run.count, 1)
        XCTAssertLessThan(made[0].run.ids.capacity, 100)
    }

    func testEveryRunOfEveryBlockNumbersItsOwnStrings() {
        var buckets = TileBuckets<PBFWriter.NodeChunk>(tiles: 2)
        for words in [["", "a", "b", "c"], ["", "c", "a", "b"]] {
            let made = block(words)
            buckets.clear()
            for (tile, tag) in [(0, 1), (1, 2), (0, 3), (1, 1)] as [(UInt16, Int32)] {
                buckets.add(to: tile, from: made) { run, strings in
                    run.ids.append(1)
                    run.tags.append(strings.number(of: tag, in: made, among: &run.strings))
                }
            }
            let found = runs(buckets).map { made in made.run.tags.map { made.run.strings[Int($0)] } }
            XCTAssertEqual(found, [[words[1], words[3]], [words[2], words[1]]])
        }
    }
}
