import XCTest

@testable import kmap

/// Each count is the size of a parallel pass, so none may be below 1.
final class MachineTests: XCTestCase {
    func testEveryCountIsAtLeastOne() {
        XCTAssertGreaterThanOrEqual(Machine.cores, 1)
        XCTAssertGreaterThanOrEqual(Machine.fastCores, 1)
        XCTAssertGreaterThanOrEqual(Machine.readers, 1)
        XCTAssertGreaterThanOrEqual(Machine.workers, 1)
    }

    func testTheFastCoresAreASubsetOfTheCores() {
        // A CPU quota may allow fewer cores than the machine has fast ones.
        XCTAssertLessThanOrEqual(Machine.fastCores, Machine.cores)
    }

    func testReadersAreCappedButWorkersOnlyStepBack() {
        // Readers are limited by the speed of the file. Workers leave room for the reader and the
        // writer.
        XCTAssertLessThanOrEqual(Machine.readers, 16)
        XCTAssertLessThanOrEqual(Machine.readers, Machine.cores)
        XCTAssertLessThanOrEqual(Machine.workers, Machine.cores)
        if Machine.cores > 3 { XCTAssertEqual(Machine.workers, Machine.cores - 2) }
    }

    func testTheAnswerDoesNotChangeBetweenTwoAsks() {
        // The count is also the size of arrays indexed by lane.
        XCTAssertEqual(Machine.fastCores, Machine.fastCores)
        XCTAssertEqual(Machine.cores, Machine.cores)
    }

    func testMemoryToldIsMemoryUsed() {
        let was = Machine.memoryGB
        addTeardownBlock { Machine.told(was) }
        Machine.told(6)
        XCTAssertEqual(Machine.memoryGB, 6)
        XCTAssertEqual(Machine.lanes(10, holdingEach: 0.7), 4)
        XCTAssertEqual(Machine.bytesForLanes, 3 << 30)
        Machine.told(.max)
        XCTAssertEqual(Machine.bytesForLanes, .max)
    }
}
