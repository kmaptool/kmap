import XCTest

@testable import kmap

final class IDRunTests: XCTestCase {
    func testPlacesCountFromTheStartAndBlocksUnpackWhole() {
        var random = SplitMix64(state: 22)
        for count in [1, 64, 130, 1000] {
            var ids: [Int64] = []
            for _ in 0..<count { ids.append((ids.last ?? -50) + Int64.random(in: 1...2000, using: &random)) }
            let packed = PackedIDs(expecting: 10)
            // Single ids and stretches, across the ends of blocks.
            var at = 0
            while at < count {
                let end = min(count, at + Int.random(in: 1...150, using: &random))
                if Bool.random(using: &random) {
                    ids[at..<end].withUnsafeBufferPointer { packed.append($0) }
                } else {
                    for id in ids[at..<end] { packed.append(id) }
                }
                at = end
            }
            let run = IDRun(start: 5000, ids: packed.close())
            XCTAssertEqual(run.count, count)
            XCTAssertEqual([run.firstID, run.lastID], [ids[0], ids[count - 1]])
            var unpacked: [Int64] = [], block = [Int64](repeating: 0, count: PackedIDs.blockSize)
            for number in 0..<run.blocks { unpacked += block[..<run.unpack(number, into: &block)] }
            XCTAssertEqual(unpacked, ids)
            XCTAssertEqual(ids.map(run.index(of:)), Array(5000..<5000 + count))
            withExtendedLifetime(packed) {}
        }
    }
}
