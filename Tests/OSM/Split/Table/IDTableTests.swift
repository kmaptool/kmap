import XCTest

@testable import kmap

final class IDTableTests: XCTestCase {
    private func table(files: [[Int64]]) -> IDTable {
        let nodes = IDTable(expecting: files.reduce(0) { $0 + $1.count })
        for ids in files {
            nodes.append(ids: ids, values: ids.map { _ in 0 })
            nodes.endFile()
        }
        return nodes
    }

    func testTheNodeTableGivesBackWhatWasPutIn() {
        let table = IDTable(expecting: 100)
        for id in Int64(1)...100 { table.append(id, UInt16(id % 3)) }
        for id in Int64(1)...100 { XCTAssertEqual(table.value(for: id), UInt16(id % 3)) }
        XCTAssertNil(table.value(for: 101))
        XCTAssertNil(table.value(for: 0))
    }

    func testTheBatchedSearchFindsWhatTheSingleOneFinds() {
        // Sparse ids over many fences; asked in any order, absent ones included.
        let table = IDTable(expecting: 50000)
        var generator = SplitMix64(state: 11)
        var id: Int64 = 1000
        for _ in 0..<50001 {
            id += Int64.random(in: 1...9, using: &generator)
            table.append(id, UInt16(id % 7))
        }
        table.seal()
        let asked = (0..<20000).map { _ in Int64.random(in: -10...(id + 10), using: &generator) }
        var found = [Int64](repeating: 0, count: asked.count)
        let batched = asked.withUnsafeBufferPointer { ids in
            found.withUnsafeMutableBufferPointer { table.indices(of: ids, into: $0.baseAddress!) }
        }
        XCTAssertTrue(batched, "a sealed table of one run has fences")
        for (at, id) in asked.enumerated() {
            XCTAssertEqual(found[at] >= 0 ? Int(found[at]) : nil, table.index(of: id), "id \(id)")
        }
        let unsorted = IDTable(expecting: 10)
        for id in Int64(100)...110 { unsorted.append(id, 1) }
        for id in Int64(1)...10 { unsorted.append(id, 2) }
        unsorted.seal()
        var none = [Int64](repeating: 0, count: 1)
        XCTAssertFalse(
            [Int64(5)].withUnsafeBufferPointer { ids in
                none.withUnsafeMutableBufferPointer { unsorted.indices(of: ids, into: $0.baseAddress!) }
            }
        )
    }

    func testRunsOfConsecutiveIDsAreFoundAsTheSingleSearchFindsThem() {
        // Rows of ids whole, with a hole, or missing the first.
        let table = IDTable(expecting: 60000)
        var generator = SplitMix64(state: 11)
        var held: [Int64] = []
        var id: Int64 = 5000
        for _ in 0..<6000 {
            id += Int64.random(in: 2...40, using: &generator)
            for step in 0..<Int64.random(in: 1...12, using: &generator)
            where Int.random(in: 0..<9, using: &generator) != 0 {
                held.append(id + step)
            }
            id += 12
        }
        for id in held { table.append(id, UInt16(truncatingIfNeeded: id % 5)) }
        table.seal()
        var asked: [Int64] = []
        for _ in 0..<4000 {
            let start =
                held[Int.random(in: 0..<held.count, using: &generator)] + Int64.random(in: -3...3, using: &generator)
            for step in 0..<Int64.random(in: 1...20, using: &generator) { asked.append(start + step) }
            if Int.random(in: 0..<4, using: &generator) == 0 {
                asked.append(Int64.random(in: 0...(id + 50), using: &generator))
            }
        }
        asked += [Int64.max - 1, Int64.max, Int64.min, Int64.min + 1, -1, 0, 1]
        for count in [asked.count, 1, 15, 16, 17, 33] {
            let part = Array(asked.prefix(count))
            var found = [Int64](repeating: -7, count: part.count)
            XCTAssertTrue(
                part.withUnsafeBufferPointer { ids in
                    found.withUnsafeMutableBufferPointer { table.indices(of: ids, into: $0.baseAddress!) }
                }
            )
            for (at, id) in part.enumerated() {
                XCTAssertEqual(
                    found[at] >= 0 ? Int(found[at]) : nil,
                    table.index(of: id),
                    "id \(id) at \(at) of \(count)"
                )
            }
        }
    }

    func testTheNodeTableHandlesIDsThatStartOverPartWayThrough() {
        let table = IDTable(expecting: 10)
        for id in Int64(100)...110 { table.append(id, 1) }
        for id in Int64(1)...10 { table.append(id, 2) }
        for id in Int64(200)...210 { table.append(id, 3) }
        XCTAssertEqual(table.value(for: 105), 1)
        XCTAssertEqual(table.value(for: 5), 2)
        XCTAssertEqual(table.value(for: 205), 3)
        XCTAssertNil(table.value(for: 50))
    }

    func testTheTimeOfAFileInNoOrderGrowsWithItsSize() {
        let growth = TimeGrowth.over4Times(5_000) { (size: Int) -> IDTable in
            var random = SplitMix64(state: 1)
            let table = IDTable(expecting: size)
            for id in (1...Int64(size)).shuffled(using: &random) { table.append(id, 1) }
            table.endFile()
            return table
        } work: {
            $0.seal()
        }
        XCTAssertLessThan(growth, TimeGrowth.mostOfLinear)
    }

    func testAFileInNoOrderAtAllIsSortedOnceRatherThanMergedRunByRun() {
        // Shuffled: a run at every step down.
        var random = SplitMix64(state: 20_261_001)
        let ids = (Int64(1)...60_000).shuffled(using: &random)
        let table = IDTable(expecting: ids.count)
        for id in ids { table.append(id, UInt16(id % 7)) }
        for id in stride(from: Int64(3), through: 60_000, by: 1000) { table.append(id, 99) }
        table.endFile()
        XCTAssertFalse(table.filesAscend)
        table.seal()
        XCTAssertEqual(table.count, 60_000, "one entry an id")
        for id in stride(from: Int64(1), through: 60_000, by: 97) {
            XCTAssertEqual(table.value(for: id), (id - 3) % 1000 == 0 ? 99 : UInt16(id % 7), "id \(id)")
        }
        XCTAssertNil(table.value(for: 60_001))
        let cursor = IDTableCursor(table)
        XCTAssertEqual(cursor.value(for: 3), 99)
        XCTAssertEqual(cursor.value(for: 59_999), UInt16(59_999 % 7))
    }

    func testALargeTableFindsEveryIDAndNoOther() {
        // Past 4096 entries the table is fenced.
        var random = SplitMix64(state: 20_261_002)
        var ids: [Int64] = []
        var id: Int64 = 100
        for _ in 0..<60_000 {
            id +=
                Int64.random(in: 0..<50, using: &random) == 0
                ? Int64.random(in: 1000...500_000, using: &random) : Int64.random(in: 1...3, using: &random)
            ids.append(id)
        }
        let table = IDTable(expecting: ids.count)
        for (index, id) in ids.enumerated() { table.append(id, UInt16(index % 4000)) }
        table.endFile()
        table.seal()
        for (index, id) in ids.enumerated() {
            XCTAssertEqual(table.value(for: id), UInt16(index % 4000), "id \(id)")
        }
        let present = Set(ids)
        for _ in 0..<60_000 {
            let probe = Int64.random(in: 0...(id + 1000), using: &random)
            if !present.contains(probe) { XCTAssertNil(table.value(for: probe), "id \(probe)") }
        }
        XCTAssertNil(table.value(for: 99))
        XCTAssertNil(table.value(for: id + 1))
    }

    func testAnIDStoredTwiceAnswersWithTheLaterOne() {
        let table = IDTable(expecting: 4)
        table.append(7, 1)
        table.append(9, 1)
        table.append(7, 2)  // a new run, and the newer answer
        XCTAssertEqual(table.value(for: 7), 2)
    }

    func testAnIDInTwoFilesAnswersWithTheFirstFilesValue() {
        let table = IDTable(expecting: 4)
        table.append(7, 1)
        table.append(9, 1)
        table.endFile()
        table.append(7, 2)
        table.endFile()
        table.seal()
        XCTAssertEqual(table.value(for: 7), 1)
        XCTAssertEqual(IDTableCursor(table).value(for: 7), 1)
    }

    func testNegativeAndVeryLargeIDsAreHeld() {
        let table = IDTable(expecting: 4)
        let ids: [Int64] = [Int64.min, -1, 0, 1, Int64.max]
        for (index, id) in ids.enumerated() { table.append(id, UInt16(index)) }
        for (index, id) in ids.enumerated() {
            XCTAssertEqual(table.value(for: id), UInt16(index), "\(id)")
        }
    }

    func testAnUnsortedFileRaisesTheFallbackSignal() {
        let sorted = table(files: [[10, 20, 30], [15, 25, 35]])
        XCTAssertTrue(sorted.filesAscend)
        XCTAssertEqual(sorted.fileEnds, [3, 6])

        let unsorted = table(files: [[10, 20, 30], [25, 15, 35]])
        XCTAssertFalse(unsorted.filesAscend)
    }

    /// The cursors look only at earlier files.
    func testARepeatedIdWithinOneFileRaisesItToo() {
        let nodes = table(files: [[10, 20, 20, 30]])
        XCTAssertFalse(nodes.filesAscend)
    }

    func testABlockOutOfOrderIsTakenInAllTheSame() {
        let table = IDTable(expecting: 4)
        table.append(ids: [10, 20], values: [1, 2])
        table.append(ids: [15, 5, 30], values: [3, 4, 5])
        table.append(ids: [], values: [])
        table.seal()
        XCTAssertEqual([5, 10, 15, 20, 30].map { table.value(for: $0) }, [4, 1, 3, 2, 5])
    }

    func testAValueIsReplacedInPlace() {
        let table = IDTable(expecting: 2)
        table.append(ids: [1, 2], values: [7, 8])
        table.replaceValue(at: 1, with: 9)
        XCTAssertEqual(table.value(at: 1), 9)
        XCTAssertEqual(table.value(for: 2), 9)
    }

    func testSealingTellsWhichIDsDisagreedHoweverTheyAreSettled() {
        // Ascending files are merged, a shuffled one is sorted.
        for shuffled in [false, true] {
            var random = SplitMix64(state: 8)
            let table = IDTable(expecting: 600)
            for file in UInt16(0)..<2 {
                var ids = Array(Int64(1)...300)
                if shuffled { ids.shuffle(using: &random) }
                table.append(ids: ids, values: ids.map { $0 % 50 == 0 ? file : 7 })
                table.endFile()
            }
            XCTAssertEqual(Set(table.seal()), [50, 100, 150, 200, 250, 300], "shuffled: \(shuffled)")
            XCTAssertEqual(table.value(for: 50), 0, "the first stands")
        }
    }
}
