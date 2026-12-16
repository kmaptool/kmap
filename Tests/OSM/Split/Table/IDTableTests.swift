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
        table.seal()
        for id in Int64(1)...100 { XCTAssertEqual(table.value(for: id), UInt16(id % 3)) }
        XCTAssertNil(table.value(for: 101))
        XCTAssertNil(table.value(for: 0))
    }

    func testTheBatchedSearchFindsWhatTheSingleOneFinds() {
        // Sparse ids over many blocks, searched for in any order, with missing ones.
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
        asked.withUnsafeBufferPointer { ids in
            found.withUnsafeMutableBufferPointer { table.indices(of: ids, into: $0.baseAddress!) }
        }
        for (at, id) in asked.enumerated() {
            XCTAssertEqual(found[at] >= 0 ? Int(found[at]) : nil, table.index(of: id), "id \(id)")
        }
    }

    func testTheBatchedSearchFindsTheIDsOfEveryFile() {
        // 3 files over the same numbers, each of many blocks, with ids in 2 or 3 of them.
        var generator = SplitMix64(state: 12)
        let files = (0..<3).map { file in
            (Int64(1)...40_000).filter { _ in Int.random(in: 0..<3, using: &generator) == 0 }
                .map { $0 + Int64(file) * 5000 }
        }
        let table = table(files: files)
        table.seal()
        let held = Set(files.joined())
        let asked = (0..<20_000).map { _ in Int64.random(in: -10...60_000, using: &generator) } + files[0] + files[2]
        var found = [Int64](repeating: -7, count: asked.count)
        asked.withUnsafeBufferPointer { ids in
            found.withUnsafeMutableBufferPointer { table.indices(of: ids, into: $0.baseAddress!) }
        }
        for (at, id) in asked.enumerated() {
            XCTAssertEqual(found[at] >= 0, held.contains(id), "id \(id)")
            XCTAssertEqual(found[at] >= 0 ? Int(found[at]) : nil, table.index(of: id), "id \(id)")
        }
    }

    func testAnEmptyTableHoldsNothing() {
        let table = IDTable(expecting: 0)
        table.endFile()
        table.seal()
        XCTAssertNil(table.index(of: 1))
        var found: [Int64] = [5, 5]
        [Int64(1), 2].withUnsafeBufferPointer { ids in
            found.withUnsafeMutableBufferPointer { table.indices(of: ids, into: $0.baseAddress!) }
        }
        XCTAssertEqual(found, [-1, -1])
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
        for count in [asked.count, 1, 63, 64, 65, 129] {
            let part = Array(asked.prefix(count))
            var found = [Int64](repeating: -7, count: part.count)
            part.withUnsafeBufferPointer { ids in
                found.withUnsafeMutableBufferPointer { table.indices(of: ids, into: $0.baseAddress!) }
            }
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
        table.seal()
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

    func testTheTimeOfFilesWithAStepDownEachGrowsWithTheirNumber() {
        let growth = TimeGrowth.over4Times(70) { (files: Int) -> IDTable in
            let table = IDTable(expecting: files * 400)
            for file in 0..<files {
                for _ in 0..<2 { table.append(ids: (0..<200).map { Int64($0 * 7 + file) }, values: Array(0..<200)) }
                table.endFile()
            }
            return table
        } work: {
            $0.seal()
        }
        XCTAssertLessThan(growth, TimeGrowth.mostOfLinear, "each run against every other")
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
        let cursor = table.cursor()
        XCTAssertEqual(cursor.index(of: 3).map(table.value(at:)), 99)
        XCTAssertEqual(cursor.index(of: 59_999).map(table.value(at:)), UInt16(59_999 % 7))
    }

    func testALargeTableFindsEveryIDAndNoOther() {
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
        table.append(7, 2)  // a new run, and the last value
        table.seal()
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
        XCTAssertEqual(table.cursor().index(of: 7).map(table.value(at:)), 1)
    }

    func testNegativeAndVeryLargeIDsAreHeld() {
        let table = IDTable(expecting: 4)
        let ids: [Int64] = [Int64.min, -1, 0, 1, Int64.max]
        for (index, id) in ids.enumerated() { table.append(id, UInt16(index)) }
        table.seal()
        for (index, id) in ids.enumerated() {
            XCTAssertEqual(table.value(for: id), UInt16(index), "\(id)")
        }
    }

    func testAnUnsortedFileRaisesTheFallbackSignal() {
        let sorted = table(files: [[10, 20, 30], [15, 25, 35]])
        XCTAssertTrue(sorted.filesAscend)
        XCTAssertEqual(sorted.files, 2)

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
        table.seal()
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

    func testACursorBeforeAFileSeesTheEarlierOnesAlone() {
        // The 3rd goes on where the 2nd ended, and the 2nd is empty.
        let table = table(files: [[10, 20], [], [15, 25], [30, 40, 50]])
        table.seal()
        let asked: [Int64] = [10, 15, 20, 25, 30, 50, 60]
        let expected: [[Int?]] = [
            [nil, nil, nil, nil, nil, nil, nil], [0, nil, 1, nil, nil, nil, nil], [0, nil, 1, nil, nil, nil, nil],
            [0, 2, 1, 3, nil, nil, nil], [0, 2, 1, 3, 4, 6, nil]
        ]
        for file in 0...4 {
            XCTAssertEqual(asked.map(table.cursor(before: file).index(of:)), expected[file], "\(file)")
        }
        XCTAssertEqual(asked.map(table.cursor().index(of:)), expected[4])
        XCTAssertEqual(asked.map(table.index(of:)), expected[4])
    }

    func testAFileAscendsWhateverTheOnesBeforeItDo() {
        let table = IDTable(expecting: 6)
        var ascends: [Bool] = []
        for ids in [[1, 2], [5, 3], [4, 6], [6, 6], []] as [[Int64]] {
            table.append(ids: ids, values: ids.map { _ in 0 })
            ascends.append(table.endFile())
        }
        XCTAssertEqual(ascends, [true, false, true, false, true])
        XCTAssertFalse(table.filesAscend)
    }

    func testStepsDownInSeveralFilesKeepTheFirstCopy() {
        // Few steps in each file. In all the files, fewer and more than the limit of the merge.
        for (files, steps) in [(3, 5), (4, 40), (200, 1)] {
            let table = IDTable(expecting: 0)
            var first: [Int64: UInt16] = [:], differing: Set<Int64> = []
            for file in 0..<files {
                for run in 0...steps {
                    let ids = (0..<30).map { Int64($0 * 11 + (file + run) % 7) }
                    let value = UInt16((file * 31 + run) % 1000)
                    table.append(ids: ids, values: ids.map { _ in value })
                    for id in ids where first[id, default: value] != value { differing.insert(id) }
                    for id in ids where first[id] == nil { first[id] = value }
                }
                XCTAssertFalse(table.endFile())
            }
            XCTAssertEqual(Set(table.seal()), differing, "\(files) files")
            for id in Int64(-1)...340 { XCTAssertEqual(table.value(for: id), first[id], "id \(id), \(files) files") }
        }
    }

    func testManyStepsDownAreSettledAsAFewAre() {
        // Around the number of steps after which the ids are sorted.
        for steps in [1, 63, 64, 65, 200] {
            let table = IDTable(expecting: 0)
            var last: [Int64: UInt16] = [:]
            for run in 0...steps {
                let ids = (0..<20).map { Int64($0 * 7 + run % 5) }
                let values = ids.map { _ in UInt16(run) }
                if run % 2 == 0 {
                    table.append(ids: ids, values: values)
                } else {
                    for (id, value) in zip(ids, values) { table.append(id, value) }
                }
                for id in ids { last[id] = UInt16(run) }
            }
            XCTAssertFalse(table.endFile())
            table.seal()
            for id in Int64(-1)...150 { XCTAssertEqual(table.value(for: id), last[id], "id \(id), \(steps) steps") }
        }
    }
}
