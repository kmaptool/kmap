import XCTest

@testable import kmap

final class PatchRenewalAnswerTests: XCTestCase {
    func testTheFirstAnswerIsTheOneAndALaterOneIsDropped() async {
        let answer = PatchRenewalAnswer()
        XCTAssertTrue(answer.give((false, nil)), "a stop came first")
        XCTAssertFalse(answer.give((true, nil)))
        let got = await withCheckedContinuation { answer.wait($0) }
        XCTAssertFalse(got.renewed, "given before the wait, answered at once")
    }

    func testAWaitIsAnsweredWhenTheAnswerComes() async {
        let answer = PatchRenewalAnswer()
        let got = await withCheckedContinuation { continuation in
            answer.wait(continuation)
            answer.give((true, nil))
        }
        XCTAssertTrue(got.renewed)
    }
}
