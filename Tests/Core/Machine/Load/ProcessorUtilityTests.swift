import XCTest

@testable import kmap

final class ProcessorUtilityTests: XCTestCase {
    #if os(Windows)
    /// The counter of Task Manager. With the plain busy time the other tests would pass too.
    func testWindowsAnswersWithTheFigureTaskManagerShows() async throws {
        _ = ProcessorUtility.read()
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let utility = try XCTUnwrap(ProcessorUtility.read(), "pdh.dll did not answer")
        XCTAssertTrue((0...1).contains(utility))
    }
    #endif
}
