import XCTest

@testable import kmap

final class MachineTests: XCTestCase {
    func testEveryCountIsAtLeastOne() {
        XCTAssertGreaterThanOrEqual(Machine.cores, 1)
        XCTAssertGreaterThanOrEqual(Machine.fastCores, 1)
    }

    func testTheFastCoresAreASubsetOfTheCores() {
        // A CPU quota may allow fewer cores than there are fast ones.
        XCTAssertLessThanOrEqual(Machine.fastCores, Machine.cores)
    }

    func testTheAnswerDoesNotChangeBetweenTwoAsks() {
        // Also the size of arrays by lane.
        XCTAssertEqual(Machine.fastCores, Machine.fastCores)
        XCTAssertEqual(Machine.cores, Machine.cores)
    }
}
