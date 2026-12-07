import XCTest

@testable import kmap

final class FlightTests: XCTestCase {
    func testItStartsAtNothing() {
        XCTAssertEqual(Flight().received, 0)
    }

    func testAFinishedLanesBytesAreCountedOnce() {
        let flight = Flight()
        let a = Downloader(log: Log())
        flight.joined(a)
        flight.left(a, carrying: 12_000_000)
        XCTAssertEqual(flight.received, 12_000_000)
        XCTAssertEqual(flight.received, 12_000_000)
    }

    func testALaneThatFoundNothingAddsNothing() {
        let flight = Flight()
        let a = Downloader(log: Log())
        flight.joined(a)
        flight.left(a, carrying: 0)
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
            flight.left(d, carrying: 1_000_000)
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
                flight.left(d, carrying: 1_000)
            }
        }
        XCTAssertEqual(flight.received, 8 * 200 * 1_000)
    }
}
