import XCTest

@testable import kmap

final class BlockingTests: XCTestCase {
    func testTheAnswerOfTheWorkIsReturned() async throws {
        let answer = try await Blocking.run {
            try Blocking.wait {
                try await Task.sleep(nanoseconds: 10_000_000)
                return 7
            }
        }
        XCTAssertEqual(answer, 7)
    }

    func testAFailureIsThrown() async {
        do {
            try await Blocking.run { try Blocking.wait { throw URLError(.badURL) } }
            XCTFail("did not throw")
        } catch { XCTAssertEqual((error as? URLError)?.code, .badURL) }
    }
}
