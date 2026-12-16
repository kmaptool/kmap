import XCTest

@testable import kmap

final class LanesTests: XCTestCase {
    /// With the counts where the last lanes would start past the end.
    func testEveryItemComesBackInOrderWhateverTheCountAndLanes() {
        for count in 0...300 {
            for lanes in 1...64 {
                let plain = Lanes.map(count, lanes: lanes) { $0 * 2 }
                XCTAssertEqual(plain, (0..<count).map { $0 * 2 }, "count \(count), lanes \(lanes)")
            }
        }
    }

    func testEachLaneHandsItsScratchToEveryItemItReads() {
        for (count, lanes) in [(0, 4), (1, 4), (13, 12), (17, 16), (300, 7)] {
            let read = Lanes.map(count, lanes: lanes, scratch: { [Int]() }) { seen, at in
                seen.append(at)
                return (at, seen.count)
            }
            XCTAssertEqual(read.map(\.0), Array(0..<count))
            // The scratch grows by 1 per item, so only the first item of a lane has a fresh one.
            XCTAssertEqual(
                read.filter { $0.1 == 1 }.count,
                count == 0 ? 0 : (count + (count + lanes - 1) / lanes - 1) / ((count + lanes - 1) / lanes)
            )
        }
    }

    func testTheFailureOfTheLowestIndexIsThrownAndNoneIsLeft() {
        var failures = [Error?](repeating: nil, count: 20)
        for count in [0, 1, 12] {
            let done = Locked(Set<Int>())
            let thrown = Result {
                try Lanes.each(count, failures: &failures) { at in
                    done.withLock { _ = $0.insert(at) }
                    // The lowest comes last.
                    if at == 3 { Thread.sleep(forTimeInterval: 0.05) }
                    if at >= 3 { throw NSError(domain: "lane", code: at) }
                }
            }
            XCTAssertEqual(done.withLock { $0 }, Set(0..<count))
            XCTAssertTrue(failures.allSatisfy { $0 == nil })
            if case .failure(let error) = thrown {
                XCTAssertEqual((error as NSError).code, 3)
            } else {
                XCTAssertLessThan(count, 4)
            }
        }
    }
}
