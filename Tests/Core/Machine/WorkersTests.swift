import XCTest

@testable import kmap

final class WorkersTests: XCTestCase {
    func testReadersAreCappedButWorkersOnlyStepBack() {
        // The file limits the readers. The workers leave room for the reader and the writer.
        XCTAssertGreaterThanOrEqual(Workers.forReading, 1)
        XCTAssertGreaterThanOrEqual(Workers.besideIO, 1)
        XCTAssertLessThanOrEqual(Workers.forReading, 16)
        XCTAssertLessThanOrEqual(Workers.forReading, Machine.cores)
        XCTAssertLessThanOrEqual(Workers.besideIO, Machine.cores)
        if Machine.cores > 3 { XCTAssertEqual(Workers.besideIO, Machine.cores - 2) }
    }

    func testTheCoresDecideWhenThereIsRoomForAllOfThem() {
        // Half of the memory: 24 GB by 0.7 GB is more than the 10 requested.
        XCTAssertEqual(Workers.fitting(10, holdingEach: 0.7, memoryGB: 48), 10)
    }

    func testTheMemoryDecidesWhenThereIsNot() {
        // Half of 8 GB by 0.7 GB is 5.
        XCTAssertEqual(Workers.fitting(10, holdingEach: 0.7, memoryGB: 8), 5)
    }

    func testOneLaneIsTheFloorHoweverTightItIs() {
        XCTAssertEqual(Workers.fitting(10, holdingEach: 40, memoryGB: 4), 1)
        XCTAssertEqual(Workers.fitting(3, holdingEach: 1000, memoryGB: 1), 1)
    }

    func testAskingForOneNeverGivesMore() {
        XCTAssertEqual(Workers.fitting(1, holdingEach: 0.1, memoryGB: 256), 1)
    }

    func testSomethingThatHoldsNothingIsBoundedOnlyByTheAsking() {
        XCTAssertEqual(Workers.fitting(12, holdingEach: 0, memoryGB: 4), 12)
    }

    func testNeverMoreJobsThanTiles() {
        XCTAssertEqual(Workers.compileJobs(tiles: 3, heapGB: 64, nodesPerTile: 1_200_000), 3)
        XCTAssertEqual(Workers.compileJobs(tiles: 1, heapGB: 64, nodesPerTile: 1_200_000), 1)
    }

    /// Many threads and a small heap.
    func testAHeapTooSmallForTheCoresBindsFirst() {
        let jobs = Workers.compileJobs(tiles: 64, heapGB: 4, nodesPerTile: 1_200_000)
        XCTAssertEqual(
            jobs,
            min(3, Machine.cores),
            "four gigabytes of heap feeds three jobs over the floor"
        )
    }

    /// Twice the nodes take twice the memory.
    func testABiggerTileCeilingMeansFewerAtOnce() {
        let small = Workers.compileJobs(tiles: 64, heapGB: 9, nodesPerTile: 1_200_000)
        let large = Workers.compileJobs(tiles: 64, heapGB: 9, nodesPerTile: 2_400_000)
        XCTAssertGreaterThan(small, large)
        XCTAssertEqual(large, min(4, Machine.cores))
    }

    /// Below the reference size the memory is that of the compiler itself, so smaller tiles give no
    /// more jobs.
    func testASmallerTileDoesNotBuyMoreThanAGigabyteEach() {
        XCTAssertEqual(
            Workers.compileJobs(tiles: 64, heapGB: 5, nodesPerTile: 100_000),
            min(4, Machine.cores)
        )
    }

    func testNeverZero() {
        XCTAssertEqual(Workers.compileJobs(tiles: 0, heapGB: 0, nodesPerTile: 0), 1)
        XCTAssertEqual(Workers.compileJobs(tiles: 14, heapGB: 1, nodesPerTile: 9_000_000), 1)
    }

    func testItFitsTheMachineItRunsOn() {
        let jobs = Workers.compileJobs(tiles: 14, heapGB: 24, nodesPerTile: 1_200_000)
        XCTAssertGreaterThanOrEqual(jobs, 1)
        XCTAssertLessThanOrEqual(jobs, Machine.cores)
    }

    func testAnyStatedMemoryIsTaken() {
        XCTAssertEqual(Workers.fitting(4, holdingEach: 0.5, memoryGB: .max), 4)
        XCTAssertEqual(Workers.fitting(4, holdingEach: 0.5, memoryGB: -3), 1)
        XCTAssertEqual(
            Workers.compileJobs(tiles: 1000, heapGB: .max, nodesPerTile: 1_200_000),
            min(1000, Machine.cores)
        )
    }
}
