import XCTest

@testable import kmap

final class FetchDEMCommandTests: ReliefTestCase {
    /// With no network, and with no index.
    func testATileInTheCacheIsNotAskedFor() async throws {
        try plant("VIEW3", ["N44E034"])
        for (area, code) in [("N44E034", 0), ("N44E035", CLIExit.failed), ("N44", CLIExit.refused)] {
            let answer = await FetchDEMCommand(arguments: [area]).run()
            XCTAssertEqual(answer, code, area)
        }
    }

    func testItWaitsForAClearOfTheCache() async throws {
        try plant("VIEW3", ["N44E034"])
        try await CacheClearWait.check(elevation: true) {
            _ = await FetchDEMCommand(arguments: ["N44E034"]).run()
        }
    }
}
