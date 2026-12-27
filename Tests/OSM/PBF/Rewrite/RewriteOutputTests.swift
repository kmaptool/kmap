import XCTest

@testable import kmap

final class RewriteOutputTests: PBFTestCase {
    #if !os(Windows)
    /// Not at the end of a rewrite of many gigabytes.
    func testAFailedWriteEndsTheRewriteUnderWay() throws {
        let writer = try PBFWriter(to: path())
        let output = RewriteOutput(
            writer: writer,
            additions: RepairAdditions(plan: RepairPlan(), language: ""),
            contours: []
        )
        XCTAssertNoThrow(try output.check())
        let end = try withoutRoom {
            writer.header()
            return Result { try writer.finish() }
        }
        XCTAssertThrowsError(try end.get())
        XCTAssertThrowsError(try output.check())
    }
    #endif
}
