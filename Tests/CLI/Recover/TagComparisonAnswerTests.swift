import XCTest

@testable import kmap

final class TagComparisonAnswerTests: XCTestCase {
    private func answer(_ rebuilt: [String: [String: Int]]) -> (code: Int32, out: [String]) {
        var original = RecoveryReport(), ours = RecoveryReport()
        original.codesByTag = ["a=1": ["L07": 9], "a=2": ["L08": 9]]
        ours.codesByTag = rebuilt
        ours.groundTags = ["a=1": 9, "a=2": 9]
        let compared = TagComparison(original: original, rebuilt: ours, theirTyp: nil, ourTyp: nil)
        var code: Int32 = -1
        let out = CLICapture.of { code = TagComparisonAnswer(compared: compared).give() }.out
        return (code, out.split(separator: "\n").map(String.init))
    }

    func testMapsThatDifferFail() {
        XCTAssertEqual(answer(["a=1": ["L07": 9], "a=2": ["L08": 9]]).code, 0)
        let made = answer(["a=1": ["L09": 9]])
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertEqual(made.out[0], "tags compared: 1, agreeing 0, differing 1, undrawn by the rebuilt map 1")
        XCTAssertTrue(made.out[1].hasPrefix("  DIFF  a=1 "), made.out[1])
        XCTAssertTrue(made.out[2].hasPrefix("  MISS  a=2 "), made.out[2])
        XCTAssertTrue(made.out[2].hasSuffix("×9, ours nothing"), made.out[2])
    }

    func testMapsWithNothingToCompareDoNotAgree() {
        let compared = TagComparison(
            original: RecoveryReport(),
            rebuilt: RecoveryReport(),
            theirTyp: nil,
            ourTyp: nil
        )
        _ = CLICapture.of { XCTAssertEqual(TagComparisonAnswer(compared: compared).give(), CLIExit.failed) }
    }
}
