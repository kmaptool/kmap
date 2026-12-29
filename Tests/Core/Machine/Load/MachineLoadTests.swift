import XCTest

@testable import kmap

final class MachineLoadTests: XCTestCase {
    func testTheMachineReportsItsMemory() {
        let (load, _) = MachineLoad.read(since: nil)
        XCTAssertGreaterThan(
            load.totalMemory,
            1_000_000_000,
            "a machine running this has at least a gigabyte"
        )
        XCTAssertGreaterThan(load.usedMemory, 0)
        XCTAssertLessThanOrEqual(load.usedMemory, load.totalMemory)
        XCTAssertTrue((0...1).contains(load.memoryFraction))
    }

    /// The rate is between 2 readings. A 0 for the first would be an idle machine.
    func testTheFirstReadingHasNoRate() {
        XCTAssertNil(MachineLoad.read(since: nil).load.cpu)
    }

    func testASecondReadingAfterRealWorkHasARate() async throws {
        let (_, first) = MachineLoad.read(since: nil)
        try XCTSkipUnless(first != nil, "this machine has no CPU counters to read")
        var sink = 0.0
        for i in 0..<4_000_000 { sink += Double(i).squareRoot() }
        XCTAssertGreaterThan(sink, 0)
        // The counters may go back, so there are a few tries.
        var rate: Double?
        var since = first
        for _ in 0..<5 where rate == nil {
            try await Task.sleep(nanoseconds: 300_000_000)
            let reading = MachineLoad.read(since: since)
            rate = reading.load.cpu
            since = reading.ticks ?? since
        }
        let cpu = try XCTUnwrap(rate, "readings a third of a second apart and more should give a rate")
        XCTAssertTrue((0...1).contains(cpu), "\(cpu) is not a fraction")
    }
}
