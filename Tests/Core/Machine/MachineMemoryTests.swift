import XCTest

@testable import kmap

final class MachineMemoryTests: XCTestCase {
    func testMemoryToldIsMemoryUsed() {
        let was = MachineMemory.gigabytes
        addTeardownBlock { MachineMemory.set(gigabytes: was) }
        MachineMemory.set(gigabytes: 6)
        XCTAssertEqual(MachineMemory.gigabytes, 6)
        XCTAssertEqual(Workers.fitting(10, holdingEach: 0.7), 4)
        XCTAssertEqual(MachineMemory.bytesForStage, 3 << 30)
        MachineMemory.set(gigabytes: .max)
        XCTAssertEqual(MachineMemory.bytesForStage, .max)
    }

    func testTheMemoryReadingIsARealNumberOfBytes() {
        XCTAssertGreaterThan(MachineMemory.peak, 1_000_000)
    }
}
