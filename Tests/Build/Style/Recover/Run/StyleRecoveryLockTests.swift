import XCTest

@testable import kmap

final class StyleRecoveryLockTests: XCTestCase {
    /// The extracts would go while they are read.
    func testARecoveryAndAClearOfTheCacheWaitForEachOther() async throws {
        let missing = try scratchFolder().appendingPathComponent("no.img")
        try await CacheClearWait.check(elevation: false) {
            _ = try await StyleRecovery(img: missing, extracts: [], log: Log()).run()
        }
    }
}
