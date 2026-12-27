import XCTest

@testable import kmap

final class FlightTests: XCTestCase {
    private func receive(_ bytes: Int64, _ downloader: Downloader) {
        downloader.progress.begin(total: 2 * bytes, partTotals: [2 * bytes], alreadyOnDisk: 0)
        downloader.progress.advance(part: 0, by: bytes)
    }

    func testItStartsAtNothing() {
        XCTAssertEqual(Flight().received, 0)
    }

    func testAFinishedLanesBytesAreCountedOnce() {
        let flight = Flight()
        let a = Downloader(log: Log())
        flight.joined(a)
        receive(12_000_000, a)
        flight.left(a)
        XCTAssertEqual(flight.received, 12_000_000)
        XCTAssertEqual(flight.received, 12_000_000)
    }

    func testALaneThatFoundNothingAddsNothing() {
        let flight = Flight()
        let a = Downloader(log: Log())
        flight.joined(a)
        flight.left(a)
        XCTAssertEqual(flight.received, 0)
    }

    func testEveryLaneCountsAndTheTotalNeverGoesBackwards() {
        let flight = Flight()
        var last: Int64 = 0
        var live: [Downloader] = []
        for _ in 0..<6 {
            let d = Downloader(log: Log())
            live.append(d)
            flight.joined(d)
            XCTAssertGreaterThanOrEqual(flight.received, last)
            last = flight.received
        }
        for (index, d) in live.enumerated() {
            receive(1_000_000, d)
            flight.left(d)
            XCTAssertEqual(flight.received, Int64(index + 1) * 1_000_000)
        }
    }

    func testLanesJoinAndLeaveFromEveryThreadAtOnce() {
        let flight = Flight()
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for _ in 0..<200 {
                let d = Downloader(log: Log())
                flight.joined(d)
                _ = flight.received
                receive(1_000, d)
                flight.left(d)
            }
        }
        XCTAssertEqual(flight.received, 8 * 200 * 1_000)
    }
}
